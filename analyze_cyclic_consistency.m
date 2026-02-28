%% analyze_cyclic_consistency.m
%==========================================================================
% Cyclic Consistency Analysis
%
% Inputs (.mat):
%   - real_pos : measured ankle angle (deg)
%   - ref_pos  : reference ankle angle (deg)
%
% Outputs:
%   - Figure 1: mean measured vs reference + ±1sigma band
%   - Figure 2 (optional): inter-cycle envelope (min-max)
%   - Console report with sigma_mean, sigma_max, envelope peaks, and tracking metrics
%
% Cycle detection:
%   Rising crossing of reference mean with optional hysteresis band.
%
% Requirements:
%   MATLAB R2020b+ (tested for R2024+)
%==========================================================================
clear; clc; close all;

%% -------------------------- 1) CONFIG -----------------------------------
cfg = struct();

cfg.io.mat_file = "data/ankle_cyclicConsistency_9cycles.mat";
cfg.io.base_name = "Fig_Cyclic_Consistency";

cfg.export.enable = false;
cfg.export.vector = false;

cfg.window.t_start = 360;
cfg.window.t_end   = 660;

cfg.cycle.samples_norm     = 1000;  % normalized axis samples (0..100%)
cfg.cycle.min_cycles_req   = 3;
cfg.cycle.hyst_rel         = 0.00;  % 0..0.05 relative to reference amplitude
cfg.cycle.min_period_frac  = 0.60;  % bounce rejection vs estimated period

cfg.reference.use_ideal_sine = true; % true: ideal sine; false: mean(ref) profile

cfg.plot.make_envelope_plot = true;

%% --------------------- 2) LOAD + VALIDATE --------------------------------
S = load(cfg.io.mat_file);
assert(isfield(S,'real_pos') && isfield(S,'ref_pos'), ...
    'MAT file must contain "real_pos" and "ref_pos": %s', cfg.io.mat_file);

[t, y]   = unpack_timeseries(S.real_pos, "real_pos");
[tR, r0] = unpack_timeseries(S.ref_pos,  "ref_pos");

[t,  y]  = sort_by_time(t,  y);
[tR, r0] = sort_by_time(tR, r0);

% Interpolate reference onto measurement time for consistent cycle detection
r = interp1(tR, r0, t, "linear", "extrap");

%% ------------------------- 3) WINDOW -------------------------------------
id = (t >= cfg.window.t_start) & (t <= cfg.window.t_end);
assert(any(id), 'Selected time window contains no samples.');

t = t(id);
y = y(id);
r = r(id);

Ts = median(diff(t));
Fs = 1/Ts;

%% ---------------------- 4) CYCLE DETECTION -------------------------------
r_max  = max(r);
r_min  = min(r);
r_mean = 0.5*(r_max + r_min);
r_amp  = 0.5*(r_max - r_min);
r_range = max(1e-9, r_max - r_min);

hi = r_mean + cfg.cycle.hyst_rel * r_amp;
lo = r_mean - cfg.cycle.hyst_rel * r_amp;

% rising crossings: from <lo to >=hi
crossings = find(r(1:end-1) < lo & r(2:end) >= hi);
assert(numel(crossings) >= 2, 'Not enough crossings. Adjust window or hyst_rel.');

dC = diff(crossings);
period_samp_est = median(dC(dC>0));
period_sec_est  = period_samp_est * Ts;

min_samples = max(10, round(cfg.cycle.min_period_frac * period_samp_est));

valid_starts = crossings(1);
for k = 2:numel(crossings)
    if crossings(k) - valid_starts(end) >= min_samples
        valid_starts(end+1,1) = crossings(k); %#ok<AGROW>
    end
end

num_cycles = numel(valid_starts) - 1;
fprintf('Fs: %.2f Hz | Estimated period: %.2f s | min_samples: %d\n', Fs, period_sec_est, min_samples);
fprintf('Detected cycles (raw): %d\n', num_cycles);
assert(num_cycles >= cfg.cycle.min_cycles_req, 'Too few cycles detected.');

%% ------------------ 5) NORMALIZE + STACK CYCLES --------------------------
Nn = cfg.cycle.samples_norm;
norm_axis = linspace(0, 100, Nn);

cycle_y   = nan(num_cycles, Nn);
cycle_r   = nan(num_cycles, Nn);

for i = 1:num_cycles
    a = valid_starts(i);
    b = valid_starts(i+1);

    t_seg = t(a:b);
    y_seg = y(a:b);
    r_seg = r(a:b);

    if numel(t_seg) < 5 || t_seg(end) <= t_seg(1)
        continue;
    end

    % unique times for safe interp
    [tU, ia] = unique(t_seg, 'stable');
    yU = y_seg(ia);
    rU = r_seg(ia);

    t_lin = linspace(tU(1), tU(end), Nn);
    cycle_y(i,:) = interp1(tU, yU, t_lin, "linear", "extrap");
    cycle_r(i,:) = interp1(tU, rU, t_lin, "linear", "extrap");
end

good = all(isfinite(cycle_y),2) & all(isfinite(cycle_r),2);
cycle_y = cycle_y(good,:);
cycle_r = cycle_r(good,:);
num_cycles = size(cycle_y,1);

fprintf('Valid cycles after cleanup: %d\n', num_cycles);
assert(num_cycles >= cfg.cycle.min_cycles_req, 'Too few cycles after cleanup.');

%% -------------------------- 6) STATS -------------------------------------
y_mean = mean(cycle_y, 1);
y_std  = std(cycle_y, 0, 1);

sigma_mean = mean(y_std);
sigma_min  = min(y_std);
sigma_max  = max(y_std);

std_norm_pct      = 100 * (y_std / r_range);
std_norm_mean_pct = mean(std_norm_pct);
std_norm_max_pct  = max(std_norm_pct);

y_max_inter = max(cycle_y, [], 1);
y_min_inter = min(cycle_y, [], 1);
delta_pk    = y_max_inter - y_min_inter;

delta_pk_mean = mean(delta_pk);
delta_pk_max  = max(delta_pk);

delta_pk_norm_pct      = 100 * (delta_pk / r_range);
delta_pk_norm_mean_pct = mean(delta_pk_norm_pct);
delta_pk_norm_max_pct  = max(delta_pk_norm_pct);

% Reference profile used for tracking metrics
if cfg.reference.use_ideal_sine
    ref_profile = r_amp * sin(linspace(0, 2*pi, Nn)) + r_mean;
else
    ref_profile = mean(cycle_r, 1);
end

% Coherent metrics
e_cons = cycle_y - y_mean;                 % dispersion about mean
MAE_cons  = mean(abs(e_cons(:)));
RMSE_cons = sqrt(mean(e_cons(:).^2));
MaxE_cons = max(abs(e_cons(:)));

e_mean_ref = y_mean - ref_profile;         % mean vs ref
MAE_mean  = mean(abs(e_mean_ref));
RMSE_mean = sqrt(mean(e_mean_ref.^2));
MaxE_mean = max(abs(e_mean_ref));

e_all_ref = cycle_y - ref_profile;         % all cycles vs ref
MAE_all  = mean(abs(e_all_ref(:)));
RMSE_all = sqrt(mean(e_all_ref(:).^2));
MaxE_all = max(abs(e_all_ref(:)));

%% -------------------------- 7) REPORT ------------------------------------
fprintf('\n--- CYCLIC CONSISTENCY (stacked STD) ---\n');
fprintf('sigma_mean: %.4f deg | sigma_min: %.4f deg | sigma_max: %.4f deg\n', sigma_mean, sigma_min, sigma_max);
fprintf('STD norm mean: %.3f %% | STD norm max: %.3f %% (vs ref range)\n', std_norm_mean_pct, std_norm_max_pct);

fprintf('\n--- INTER-CYCLE ENVELOPE (min-max) ---\n');
fprintf('Delta_pk mean: %.4f deg | Delta_pk max: %.4f deg\n', delta_pk_mean, delta_pk_max);
fprintf('Delta_pk norm mean: %.3f %% | Delta_pk norm max: %.3f %% (vs ref range)\n', ...
    delta_pk_norm_mean_pct, delta_pk_norm_max_pct);

fprintf('\n--- TRACKING METRICS (coherent: RMSE >= MAE) ---\n');
fprintf('[Dispersion vs mean]       MAE: %.4f | RMSE: %.4f | Max: %.4f (deg)\n', MAE_cons, RMSE_cons, MaxE_cons);
fprintf('[Mean vs reference]        MAE: %.4f | RMSE: %.4f | Max: %.4f (deg)\n', MAE_mean, RMSE_mean, MaxE_mean);
fprintf('[All cycles vs reference]  MAE: %.4f | RMSE: %.4f | Max: %.4f (deg)\n', MAE_all, RMSE_all, MaxE_all);
fprintf('-------------------------------------------------\n');

%% -------------------------- 8) PLOT 1 ------------------------------------
top = y_mean + y_std;
bot = y_mean - y_std;

fig1 = figure('Units','centimeters','Position',[5 5 18 7],'Color','w');
hold on; grid on; box on;

fill([norm_axis, fliplr(norm_axis)], [top, fliplr(bot)], [0.85 0.85 0.85], ...
    'FaceAlpha', 0.6, 'EdgeColor', 'none', ...
    'DisplayName', 'Standard deviation ($\pm 1\sigma$)');

plot(norm_axis, y_mean, 'LineWidth', 2.5, 'DisplayName', 'Mean measured response');
plot(norm_axis, ref_profile, 'k--', 'LineWidth', 1.5, 'DisplayName', 'Reference trajectory');

xlabel('Cycle completion [\%]', 'Interpreter','latex', 'FontSize', 12);
ylabel('Ankle angle [deg]',      'Interpreter','latex', 'FontSize', 12);
title(['\textbf{Cyclic consistency (N=' num2str(num_cycles) ')}'], ...
    'Interpreter','latex', 'FontSize', 13);

legend('Location','northeast','Interpreter','latex');
xlim([0 100]);
ylim([r_min-2, r_max+2]);

stats_box = {
    ['$\bar{\sigma}=' sprintf('%.3f', sigma_mean) '^{\circ}$'], ...
    ['$\sigma_{max}=' sprintf('%.3f', sigma_max) '^{\circ}$'], ...
    ['$\bar{\sigma}_{norm}=' sprintf('%.2f', std_norm_mean_pct) '\%$'], ...
    ['$\Delta_{pk,max}=' sprintf('%.3f', delta_pk_max) '^{\circ}$'], ...
    ['RMSE$_{all}$=' sprintf('%.3f', RMSE_all) '$^{\circ}$']
};

annotation('textbox', [0.16 0.48 0.34 0.18], ...
    'String', stats_box, 'Interpreter','latex', 'FontSize', 10, ...
    'BackgroundColor','w', 'EdgeColor','k', 'FitBoxToText','on');

%% -------------------------- 9) PLOT 2 ------------------------------------
if cfg.plot.make_envelope_plot
    fig2 = figure('Units','centimeters','Position',[5 5 18 7],'Color','w');
    hold on; grid on; box on;

    fill([norm_axis, fliplr(norm_axis)], [y_max_inter, fliplr(y_min_inter)], [0.90 0.90 0.90], ...
        'FaceAlpha', 0.8, 'EdgeColor', 'none', ...
        'DisplayName', 'Inter-cycle envelope (min--max)');

    plot(norm_axis, y_mean,       'LineWidth', 2.0, 'DisplayName', 'Mean response');
    plot(norm_axis, ref_profile,  'k--',       'LineWidth', 1.2, 'DisplayName', 'Reference');

    xlabel('Cycle completion [\%]', 'Interpreter','latex', 'FontSize', 12);
    ylabel('Ankle angle [deg]',      'Interpreter','latex', 'FontSize', 12);
    title('\textbf{Inter-cycle envelope and peak-to-peak variation}', ...
        'Interpreter','latex', 'FontSize', 13);

    legend('Location','northeast','Interpreter','latex');
    xlim([0 100]);
    ylim([r_min-2, r_max+2]);

    box2 = {
        ['$\overline{\Delta}_{pk}=' sprintf('%.3f', delta_pk_mean) '^{\circ}$'], ...
        ['$\Delta_{pk,max}=' sprintf('%.3f', delta_pk_max) '^{\circ}$'], ...
        ['$\Delta_{pk,norm}^{max}=' sprintf('%.2f', delta_pk_norm_max_pct) '\%$']
    };
    annotation('textbox', [0.16 0.58 0.32 0.14], ...
        'String', box2, 'Interpreter','latex', 'FontSize', 10, ...
        'BackgroundColor','w', 'EdgeColor','k', 'FitBoxToText','on');
end

%% --------------------------- 10) EXPORT ----------------------------------
if cfg.export.enable
    exportgraphics(fig1, cfg.io.base_name + ".pdf", 'ContentType','vector');
    fprintf('Exported: %s.pdf\n', cfg.io.base_name);

    if cfg.plot.make_envelope_plot
        exportgraphics(fig2, cfg.io.base_name + "_Envelope.pdf", 'ContentType','vector');
        fprintf('Exported: %s_Envelope.pdf\n', cfg.io.base_name);
    end
end

%% ---------------------- LOCAL HELPER FUNCTIONS ---------------------------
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