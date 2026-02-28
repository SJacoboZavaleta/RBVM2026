%% analyze_thermal_endurance.m
%==========================================================================
% Thermal Endurance Analysis with Automatic Batch Detection
%
% Inputs (.mat):
%   - ref_pos        : reference angle timeseries (deg)
%   - real_pos       : measured angle timeseries (deg)
%   - pwm_flexor1    : flexor PWM duty cycle timeseries (%)
%   - pwm_extensor1  : extensor PWM duty cycle timeseries (%)
%
% Method:
%   1) Interpolate ref and PWM on measurement time base
%   2) Batch detection via k-means over features:
%        - moving peak-to-peak of reference (r_pp)
%        - moving mean PWM magnitude (optional support)
%   3) Compute batch metrics (active-only):
%        RMSE, MAE, MaxE, Bias, Tail
%   4) Compute global active-only metrics + trend (per hour)
%
% Export:
%   - Main figure (tracking + PWM)
%   - Metrics figure (batch RMSE & Bias)
%   - Debug figure (optional)
%   - LaTeX table printout (optional; disabled by default)
%
% Requirements:
%   Statistics and Machine Learning Toolbox (kmeans)
%   MATLAB R2020b+ (tested for R2024+)
%==========================================================================
clear; clc; close all;

%% -------------------------- 1) CONFIG -----------------------------------
cfg = struct();

cfg.io.mat_file   = "data/ankle_thermalEndurance_40min.mat";
cfg.io.base_name  = "Fig_Thermal_Endurance";

cfg.window.t_start = 220;
cfg.window.t_end   = 2500;

% Downsampling for plotting only (metrics always computed on full data)
cfg.plot.ds_factor = 20;

% Batch detection settings
cfg.batch.min_active_s  = 90;   % minimum active batch duration [s]
cfg.batch.min_gap_s     = 30;   % minimum gap to separate batches [s]
cfg.batch.smooth_s      = 10;   % smoothing window for boolean activity [s]

cfg.features.pp_win_s   = 30;   % moving window for reference peak-to-peak [s]
cfg.features.pwm_win_s  = 2;    % moving window for mean PWM [s]

% Tail window for per-batch terminal offset
cfg.metrics.tail_window_s = 20;

% Debug + Export
cfg.debug.show = true;

cfg.export.enable     = false;
cfg.export.vector_pdf = true;

% Optional: print LaTeX table to console (default OFF)
cfg.export.latex_table = false;

%% --------------------- 2) LOAD + VALIDATE --------------------------------
S = load(cfg.io.mat_file);
required = {'ref_pos','real_pos','pwm_flexor1','pwm_extensor1'};
assert_all_fields(S, required, cfg.io.mat_file);

[t_y, y] = unpack_timeseries(S.real_pos, "real_pos");
[t_r, r] = unpack_timeseries(S.ref_pos,  "ref_pos");

[t_u1, u1] = unpack_timeseries(S.pwm_flexor1,   "pwm_flexor1");
[t_u2, u2] = unpack_timeseries(S.pwm_extensor1, "pwm_extensor1");

[t_y, y]   = sort_by_time(t_y, y);
[t_r, r]   = sort_by_time(t_r, r);
[t_u1, u1] = sort_by_time(t_u1, u1);
[t_u2, u2] = sort_by_time(t_u2, u2);

%% ------------------------ 3) WINDOW --------------------------------------
id = (t_y >= cfg.window.t_start) & (t_y <= cfg.window.t_end);
assert(any(id), 'Selected window has no samples in real_pos.');

t = t_y(id);
y = y(id);

Ts = median(diff(t));
Fs = 1/Ts;

% Interpolate ref and PWM on measurement time base
r_t  = interp1(t_r,  r,  t, "linear", "extrap");
u1_t = interp1(t_u1, u1, t, "previous", 0);
u2_t = interp1(t_u2, u2, t, "previous", 0);

u_sum = abs(u1_t) + abs(u2_t);
e = r_t - y;

fprintf('Fs = %.2f Hz | Window = [%.1f, %.1f] s\n', Fs, t(1), t(end));

%% ------------------- 4) FEATURE COMPUTATION ------------------------------
pp_win_n = max(5, round(cfg.features.pp_win_s * Fs));
r_max = movmax(r_t, pp_win_n);
r_min = movmin(r_t, pp_win_n);
r_pp  = r_max - r_min;  % reference peak-to-peak [deg]

pwm_win_n = max(5, round(cfg.features.pwm_win_s * Fs));
u_mean = movmean(u_sum, pwm_win_n);

% Robust normalization (MAD)
f1 = (r_pp   - median(r_pp))   / (mad(r_pp,1)   + 1e-9);
f2 = (u_mean - median(u_mean)) / (mad(u_mean,1) + 1e-9);
F  = [f1(:), f2(:)];

%% ------------------- 5) BATCH DETECTION (k-means) ------------------------
[idxC, ~] = kmeans(F, 2, 'Replicates', 8, 'MaxIter', 500);

% Active cluster = higher mean r_pp
m1 = mean(r_pp(idxC==1));
m2 = mean(r_pp(idxC==2));
active_cluster = 1;
if m2 > m1, active_cluster = 2; end

is_active_raw = (idxC == active_cluster);

% Smooth boolean to reduce fragmentation
smooth_n = max(5, round(cfg.batch.smooth_s * Fs));
is_active = movmean(double(is_active_raw), smooth_n) > 0.5;

% Extract contiguous segments
d = diff([false; is_active; false]);
starts = find(d == 1);
ends   = find(d == -1) - 1;

% Filter by duration
min_active_n = round(cfg.batch.min_active_s * Fs);
dur_n = ends - starts + 1;
keep = dur_n >= min_active_n;
starts = starts(keep);
ends   = ends(keep);

% Merge short gaps
min_gap_n = round(cfg.batch.min_gap_s * Fs);
if ~isempty(starts)
    new_s = starts(1);
    new_e = ends(1);
    for i = 2:numel(starts)
        gap = starts(i) - new_e(end) - 1;
        if gap < min_gap_n
            new_e(end) = ends(i);
        else
            new_s(end+1,1) = starts(i); %#ok<AGROW>
            new_e(end+1,1) = ends(i);   %#ok<AGROW>
        end
    end
    starts = new_s;
    ends   = new_e;
end

N = numel(starts);
assert(N >= 1, 'No active batches detected. Adjust pp_win_s, min_active_s, or smooth_s.');

fprintf('\nBatch detection (k-means + r_pp): N=%d | mean r_pp(active) ~ %.2f deg\n', ...
    N, mean(r_pp(is_active)));

for i = 1:N
    fprintf('  Batch %d: %.1f -> %.1f s (dur=%.1f s)\n', ...
        i, t(starts(i)), t(ends(i)), t(ends(i)) - t(starts(i)));
end

%% ------------------- 6) METRICS PER BATCH --------------------------------
RMSE = zeros(N,1);
MAE  = zeros(N,1);
MaxE = zeros(N,1);
Bias = zeros(N,1);
Tail = zeros(N,1);
t_center = zeros(N,1);

tail_n = max(5, round(cfg.metrics.tail_window_s * Fs));

for i = 1:N
    idb = starts(i):ends(i);
    ei = e(idb);

    RMSE(i) = sqrt(mean(ei.^2));
    MAE(i)  = mean(abs(ei));
    MaxE(i) = max(abs(ei));
    Bias(i) = mean(ei);

    id_tail = idb(max(1, numel(idb)-tail_n+1):end);
    Tail(i) = mean(e(id_tail));

    t_center(i) = 0.5*(t(idb(1)) + t(idb(end)));
end

% Global active-only
active_mask = false(size(t));
for i = 1:N
    active_mask(starts(i):ends(i)) = true;
end
e_active = e(active_mask);

RMSE_global = sqrt(mean(e_active.^2));
MAE_global  = mean(abs(e_active));
MaxE_global = max(abs(e_active));

% Trend (per hour) from regression vs batch midpoint time
p_rmse = polyfit(t_center, RMSE, 1);
trend_rmse_per_h = p_rmse(1) * 3600;

p_bias = polyfit(t_center, Bias, 1);
trend_bias_per_h = p_bias(1) * 3600;

fprintf('\n--- ENDURANCE METRICS (ACTIVE-ONLY) ---\n');
fprintf('Global (active-only): RMSE=%.3f deg | MAE=%.3f deg | MaxE=%.3f deg\n', ...
    RMSE_global, MAE_global, MaxE_global);
fprintf('RMSE trend: %.3f deg/h | Bias trend: %.3f deg/h\n', trend_rmse_per_h, trend_bias_per_h);

%% --------------------- 7) DEBUG FIGURE (optional) ------------------------
if cfg.debug.show
    fig_dbg = figure('Units','centimeters','Position',[5 5 18 7],'Color','w');
    tlo = tiledlayout(3,1,'TileSpacing','tight','Padding','compact');

    axd1 = nexttile; hold on; grid on; box on;
    plot(t, r_t, 'b--', 'LineWidth',1.0);
    plot(t, y,   'k-',  'LineWidth',1.0);
    yl = ylim;
    for i=1:N
        x0=t(starts(i)); x1=t(ends(i));
        patch([x0 x1 x1 x0],[yl(1) yl(1) yl(2) yl(2)], [0.85 0.95 0.85], ...
            'EdgeColor','none','FaceAlpha',0.25);
    end
    plot(t, r_t, 'b--', 'LineWidth',1.0);
    plot(t, y,   'k-',  'LineWidth',1.0);
    title('Debug: detected ACTIVE batches (green)');
    ylabel('Angle [deg]');
    set(gca,'XTickLabel',[]);

    axd2 = nexttile; hold on; grid on; box on;
    plot(t, r_pp, 'Color',[0.1 0.6 0.1], 'LineWidth',1.0);
    ylabel('r_{pp} [deg]');
    title('Feature: moving peak-to-peak of reference');
    set(gca,'XTickLabel',[]);

    axd3 = nexttile; hold on; grid on; box on;
    plot(t, u_mean, 'm-', 'LineWidth',1.0);
    ylabel('\mu(u) [\%]');
    xlabel('Time [s]');
    title('Feature: moving mean PWM magnitude');
end

%% ---------------------- 8) MAIN PAPER FIGURE -----------------------------
ds = cfg.plot.ds_factor;
get_ds = @(x) x(1:ds:end);

t_plot = get_ds(t);
r_plot = get_ds(r_t);
y_plot = get_ds(y);

% PWM plot from original PWM time vectors (cropped + ds)
id_u1 = (t_u1 >= cfg.window.t_start) & (t_u1 <= cfg.window.t_end);
id_u2 = (t_u2 >= cfg.window.t_start) & (t_u2 <= cfg.window.t_end);

t_u1p = get_ds(t_u1(id_u1)); u1p = get_ds(u1(id_u1));
t_u2p = get_ds(t_u2(id_u2)); u2p = get_ds(u2(id_u2));

fig = figure('Units','centimeters','Position',[5 5 18 6],'Color','w');
tlo = tiledlayout(2,1,'TileSpacing','tight','Padding','compact');

% (a) tracking
ax1 = nexttile; hold on; grid on; box on;
plot(t_plot, r_plot, 'b--', 'LineWidth',1.2);
plot(t_plot, y_plot, 'k-',  'LineWidth',1.2);

% Shade cooling intervals (gaps between active batches)
yl = [min(y)-5, max(y)+5];
for i = 1:N
    if i == 1
        c0 = 1;
    else
        c0 = ends(i-1)+1;
    end
    c1 = starts(i)-1;
    if c1 > c0
        x0 = t(c0); x1 = t(c1);
        patch([x0 x1 x1 x0],[yl(1) yl(1) yl(2) yl(2)], [0.95 0.95 0.95], ...
            'EdgeColor','none','FaceAlpha',0.25);
    end
end

plot(t_plot, r_plot, 'b--', 'LineWidth',1.2);
plot(t_plot, y_plot, 'k-',  'LineWidth',1.2);

ylabel('Angle [deg]','Interpreter','latex','FontSize',10);
title('\textbf{(a) Long-duration trajectory tracking}','Interpreter','latex','FontSize',11);
legend({'Reference','Measured','Recovery'}, 'Location','northeast', ...
    'Orientation','horizontal','Interpreter','latex','FontSize',9);

xlim([cfg.window.t_start cfg.window.t_end]);
ylim([min(y)-2, max(y)+3]);
set(gca,'XTickLabel',[],'FontSize',9,'FontName','Times New Roman');

% (b) PWM
ax2 = nexttile; hold on; grid on; box on;
h1 = area(t_u1p, u1p, 'FaceColor',[0 1 1], 'EdgeColor','none', 'FaceAlpha',0.8);
h2 = area(t_u2p, u2p, 'FaceColor',[1 0 1], 'EdgeColor','none', 'FaceAlpha',0.8);
plot(t_u1p, u1p, 'c', 'LineWidth',0.1);
plot(t_u2p, u2p, 'm', 'LineWidth',0.1);

ylabel('PWM duty [\%]','Interpreter','latex','FontSize',10);
xlabel('Time [s]','Interpreter','latex','FontSize',10);
title('\textbf{(b) Control effort stability}','Interpreter','latex','FontSize',11);
legend([h1 h2], {'Flexor (agonist)','Extensor (antagonist)'}, ...
    'Location','northeast','Orientation','horizontal','Interpreter','latex','FontSize',9);

xlim([cfg.window.t_start cfg.window.t_end]);
ylim([0 100]);
set(gca,'FontSize',9,'FontName','Times New Roman');
linkaxes([ax1 ax2],'x');

%% ---------------------- 9) METRICS FIGURE --------------------------------
figm = figure('Units','centimeters','Position',[5 5 18 7],'Color','w');
tlo2 = tiledlayout(2,1,'TileSpacing','tight','Padding','compact');

axm1 = nexttile; hold on; grid on; box on;
bar(1:N, RMSE, 0.7);
plot(1:N, polyval(polyfit(1:N, RMSE', 1), 1:N), 'k--', 'LineWidth',1.2);
ylabel('RMSE [deg]','Interpreter','latex');
title(['\textbf{Batch RMSE (active-only)}  $\mathrm{RMSE}_{global}=' sprintf('%.3f', RMSE_global) '^{\circ}$'], ...
    'Interpreter','latex');
set(gca,'FontSize',9,'FontName','Times New Roman');

axm2 = nexttile; hold on; grid on; box on;
bar(1:N, Bias, 0.7);
yline(0,'k-','LineWidth',1.0);
plot(1:N, polyval(polyfit(1:N, Bias', 1), 1:N), 'k--', 'LineWidth',1.2);
ylabel('Mean error (bias) [deg]','Interpreter','latex');
xlabel('Active batch index','Interpreter','latex');
title(['\textbf{Bias trend}  $\beta_b=' sprintf('%.3f', trend_bias_per_h) '^{\circ}/h$'], ...
    'Interpreter','latex');
set(gca,'FontSize',9,'FontName','Times New Roman');

%% --------------------------- 10) EXPORT ----------------------------------
if cfg.export.enable
    exportgraphics(fig,  cfg.io.base_name + ".pdf", 'ContentType','vector');
    exportgraphics(figm, cfg.io.base_name + "_Metrics.pdf", 'ContentType','vector');
    if cfg.debug.show
        exportgraphics(fig_dbg, cfg.io.base_name + "_Debug.pdf", 'ContentType','vector');
    end
    fprintf('Exported: %s.pdf (+Metrics/Debug)\n', cfg.io.base_name);
end

%% --------------------- 11) OPTIONAL: LATEX TABLE --------------------------
if cfg.export.latex_table
    print_latex_table(starts, ends, t, RMSE, MAE, MaxE, Bias, Tail, ...
        RMSE_global, MAE_global, MaxE_global);
end

%% ---------------------- LOCAL HELPER FUNCTIONS ---------------------------
function assert_all_fields(S, names, file)
for i = 1:numel(names)
    assert(isfield(S, names{i}), 'Missing variable "%s" in MAT file: %s', names{i}, file);
end
end

function [t, x] = unpack_timeseries(ts, name)
assert(isfield(ts,'time') && isfield(ts,'signals') && isfield(ts.signals,'values'), ...
    'Variable "%s" must contain fields .time and .signals.values.', name);
t = ts.time(:);
x = ts.signals.values(:);
assert(numel(t)==numel(x), 'Size mismatch in "%s": time and values must match.', name);
end

function [t, x] = sort_by_time(t, x)
if any(diff(t) <= 0)
    [t, idx] = sort(t);
    x = x(idx);
end
end

function print_latex_table(starts, ends, t, RMSE, MAE, MaxE, Bias, Tail, RMSEg, MAEg, MaxEg)
N = numel(starts);

fprintf('\n====================================================\n');
fprintf('LATEX TABLE: THERMAL ENDURANCE (ACTIVE-ONLY)\n');
fprintf('====================================================\n\n');

fprintf('\\begin{table}[H]\n');
fprintf('\\centering\n');
fprintf('\\caption{Thermal endurance performance (active batches only). ');
fprintf('\\footnotesize RMSE: root mean square error; MAE: mean absolute error; ');
fprintf('MaxE: maximum absolute tracking error within the batch; ');
fprintf('Bias: mean signed tracking error over the batch; ');
fprintf('Tail: mean error over the last 20 s of the batch.}\n');
fprintf('\\label{tab:endurance_stats}\n');

fprintf('\\begin{tabular*}{\\hsize}{@{\\extracolsep{\\fill}}c c c S S S S S@{}}\n');
fprintf('\\hline\n');
fprintf('\\textbf{Batch} & \\textbf{Time Window [s]} & \\textbf{Dur. [s]} & ');
fprintf('\\textbf{RMSE [$^\\circ$]} & \\textbf{MAE [$^\\circ$]} & ');
fprintf('\\textbf{MaxE [$^\\circ$]} & \\textbf{Bias [$^\\circ$]} & ');
fprintf('\\textbf{Tail [$^\\circ$]} \\\\\n');
fprintf('\\hline\n');

for i = 1:N
    t0 = t(starts(i));
    t1 = t(ends(i));
    dur = t1 - t0;
    fprintf('%d & %.0f--%.0f & %.0f & %.3f & %.3f & %.3f & %.3f & %.3f \\\\\n', ...
        i, t0, t1, dur, RMSE(i), MAE(i), MaxE(i), Bias(i), Tail(i));
end

fprintf('\\hline\n');
fprintf('\\textbf{Global} & \\textbf{Active Only} & -- & ');
fprintf('\\textbf{%.3f} & \\textbf{%.3f} & \\textbf{%.3f} & -- & -- \\\\\n', RMSEg, MAEg, MaxEg);

fprintf('\\hline\n');
fprintf('\\end{tabular*}\n');
fprintf('\\end{table}\n\n');

fprintf('====================================================\n');
fprintf('END TABLE\n');
fprintf('====================================================\n\n');
end