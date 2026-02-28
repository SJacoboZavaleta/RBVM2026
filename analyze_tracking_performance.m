%% analyze_tracking_performance.m
%==========================================================================
% Tracking Performance Figure + Metrics
%
% This script loads one experiment (.mat) containing:
%   - ref_pos        : reference angle timeseries (deg)
%   - real_pos       : measured angle timeseries (deg)
%   - pwm_flexor1    : flexor PWM duty cycle timeseries (%)
%   - pwm_extensor1  : extensor PWM duty cycle timeseries (%)
%
% It interpolates all signals on a common time base and generates:
%   (a) reference vs measured angle
%   (b) tracking error
%   (c) PWM activation (flexor/extensor)
%
% Metrics printed to console:
%   RMSE, MAE, max|e|, tail mean error (last cfg.metrics.tail_window_s seconds)
%
% Requirements:
%   MATLAB R2020b+ (tested for R2024+)
%==========================================================================
clear; clc; close all;

%% -------------------------- 1) CONFIG -----------------------------------
cfg = struct();

% Data selection (use descriptive MAT filenames in your repo)
cfg.case = "HIGH";  % "HIGH" or "RELAXED"

switch cfg.case
    case "RELAXED"
        cfg.io.mat_file  = "data/ankle_relaxedState_tracking.mat";
        cfg.io.fig_name  = "Fig_Tracking_Performance_relaxed";
        cfg.meta.label   = "Relaxed state";

        cfg.window.t_start = 218;
        cfg.window.t_end   = 390;

    case "HIGH"
        cfg.io.mat_file  = "ankle_highPretension_tracking.mat";
        cfg.io.fig_name  = "Fig_Tracking_Performance_highpretension";
        cfg.meta.label   = "High pre-tension";

        cfg.window.t_start = 37;
        cfg.window.t_end   = 375;

    otherwise
        error('cfg.case must be "HIGH" or "RELAXED".');
end

% Sampling for plotting (does not affect raw data acquisition)
cfg.plot.dt = 0.01;  % [s]

% Tail window for terminal offset (paper-consistent)
cfg.metrics.tail_window_s = 20; % [s]

% Export
cfg.export.enable = false;
cfg.export.format = "pdf";   % "pdf" recommended
cfg.export.vector = false;    % vector graphics

% Plot style (double-column readable)
cfg.style.font_axis  = 12;
cfg.style.font_title = 14;
cfg.style.font_leg   = 11;

%% --------------------- 2) LOAD + VALIDATE --------------------------------
S = load(cfg.io.mat_file);

required = {'ref_pos','real_pos','pwm_flexor1','pwm_extensor1'};
assert_all_fields(S, required, cfg.io.mat_file);

ref_pos       = S.ref_pos;
real_pos      = S.real_pos;
pwm_flexor1   = S.pwm_flexor1;
pwm_extensor1 = S.pwm_extensor1;

[t_ref,  y_ref_raw]  = unpack_timeseries(ref_pos,       "ref_pos");
[t_real, y_real_raw] = unpack_timeseries(real_pos,      "real_pos");
[t_flex, u_flex_raw] = unpack_timeseries(pwm_flexor1,   "pwm_flexor1");
[t_ext,  u_ext_raw]  = unpack_timeseries(pwm_extensor1, "pwm_extensor1");

% Ensure time vectors are strictly increasing
[t_ref,  y_ref_raw]  = sort_by_time(t_ref,  y_ref_raw);
[t_real, y_real_raw] = sort_by_time(t_real, y_real_raw);
[t_flex, u_flex_raw] = sort_by_time(t_flex, u_flex_raw);
[t_ext,  u_ext_raw]  = sort_by_time(t_ext,  u_ext_raw);

%% --------------------- 3) INTERPOLATE ------------------------------------
tq = (cfg.window.t_start : cfg.plot.dt : cfg.window.t_end).';

y_ref  = interp1(t_ref,  y_ref_raw,  tq, "linear", "extrap");
y_real = interp1(t_real, y_real_raw, tq, "linear", "extrap");

% PWM as zero-order-hold (previous sample), default 0 when out of range
u_flex = interp1(t_flex, u_flex_raw, tq, "previous", 0);
u_ext  = interp1(t_ext,  u_ext_raw,  tq, "previous", 0);

%% ------------------------ 4) METRICS -------------------------------------
e = y_ref - y_real;

rmse_val  = sqrt(mean(e.^2));
mae_val   = mean(abs(e));
max_error = max(abs(e));

tail_n = max(5, round(cfg.metrics.tail_window_s / cfg.plot.dt));
tail_n = min(tail_n, numel(e));
tail_mean = mean(e(end-tail_n+1:end));

%% ------------------------- 5) PLOT ---------------------------------------
fig = figure('Units','centimeters','Position',[5 5 18 14],'Color','w');
tlo = tiledlayout(3,1,'TileSpacing','tight','Padding','compact');

FSa = cfg.style.font_axis;
FSt = cfg.style.font_title;
FSl = cfg.style.font_leg;

% (a) Tracking
ax1 = nexttile; hold on; grid on; box on;
p1 = plot(tq, y_ref,  '--', 'Color',[0 0.4470 0.7410], 'LineWidth',2.0);
p2 = plot(tq, y_real, 'k-', 'LineWidth',2.2);

ylabel('Angle [deg]','Interpreter','latex','FontSize',FSa);
title(['\textbf{(a) Trajectory Tracking} --- ' cfg.meta.label], ...
    'Interpreter','latex','FontSize',FSt);

leg1 = legend([p1 p2], {'Reference','Measured'}, ...
    'Location','northeast','Orientation','horizontal', ...
    'Interpreter','latex','FontSize',FSl);
set(leg1,'Box','on');

xlim([cfg.window.t_start cfg.window.t_end]);
ylim([min(y_real)-5, max(y_real)+5]);
set(gca,'XTickLabel',[],'FontSize',FSa,'FontName','Times New Roman');

% (b) Error
ax2 = nexttile; hold on; grid on; box on;
yline(0,'k--','LineWidth',1.3);
plot(tq, e, 'Color',[0.8500 0.3250 0.0980], 'LineWidth',1.9);

ylabel('Error [deg]','Interpreter','latex','FontSize',FSa);
title('\textbf{(b) Tracking Error}','Interpreter','latex','FontSize',FSt);

max_err = max(abs(e));
ylim([-1.2*max_err, 1.2*max_err]);
xlim([cfg.window.t_start cfg.window.t_end]);
set(gca,'XTickLabel',[],'FontSize',FSa,'FontName','Times New Roman');

% Metrics box
box_str = { ...
    ['$RMSE: ' sprintf('%.3f', rmse_val) '^{\circ}$'], ...
    ['$MAE: '  sprintf('%.3f', mae_val)  '^{\circ}$'], ...
    ['$\max|e|: ' sprintf('%.3f', max_error) '^{\circ}$'], ...
    ['$\overline{e}_{tail}: ' sprintf('%.3f', tail_mean) '^{\circ}$'] ...
};
text(cfg.window.t_end, 0.80*max_err, box_str, ...
    'Interpreter','latex','HorizontalAlignment','right', ...
    'BackgroundColor',[1 1 0.85],'EdgeColor','k','Margin',5,'FontSize',FSl);

% (c) PWM
ax3 = nexttile; hold on; grid on; box on;
area(tq, u_flex, 'FaceColor',[0 1 1], 'FaceAlpha',0.75, 'EdgeColor','none');
plot(tq, u_flex, 'c', 'LineWidth',0.4);

area(tq, u_ext,  'FaceColor',[1 0 1], 'FaceAlpha',0.75, 'EdgeColor','none');
plot(tq, u_ext,  'm', 'LineWidth',0.4);

ylabel('PWM Duty [\%]','Interpreter','latex','FontSize',FSa);
xlabel('Time [s]','Interpreter','latex','FontSize',FSa);
title('\textbf{(c) Control Activation}','Interpreter','latex','FontSize',FSt);

L1 = plot(nan,nan,'s','MarkerFaceColor',[0 1 1],'MarkerEdgeColor','none','MarkerSize',10);
L2 = plot(nan,nan,'s','MarkerFaceColor',[1 0 1],'MarkerEdgeColor','none','MarkerSize',10);
leg2 = legend([L1 L2], {'Flexor ($u_{agonist}$)','Extensor ($u_{antagonist}$)'}, ...
    'Location','northeast','Orientation','horizontal', ...
    'Interpreter','latex','FontSize',FSl);
set(leg2,'Box','on');

ylim([0 100]);
xlim([cfg.window.t_start cfg.window.t_end]);
set(gca,'FontSize',FSa,'FontName','Times New Roman');

linkaxes([ax1 ax2 ax3],'x');

%% ------------------------- 6) PRINT --------------------------------------
fprintf('\n====================================================\n');
fprintf('TRACKING PERFORMANCE (%s)\n', cfg.meta.label);
fprintf('Window: [%.1f, %.1f] s | dt=%.3f s | tail=%.1f s\n', ...
    cfg.window.t_start, cfg.window.t_end, cfg.plot.dt, cfg.metrics.tail_window_s);
fprintf('RMSE                 : %.3f deg\n', rmse_val);
fprintf('MAE                  : %.3f deg\n', mae_val);
fprintf('Max |e|              : %.3f deg\n', max_error);
fprintf('Tail mean error      : %.3f deg\n', tail_mean);
fprintf('====================================================\n\n');

%% ------------------------- 7) EXPORT -------------------------------------
if cfg.export.enable
    out = cfg.io.fig_name + "." + cfg.export.format;
    if cfg.export.vector
        exportgraphics(fig, out, 'ContentType','vector');
    else
        exportgraphics(fig, out);
    end
    fprintf('Saved: %s\n', out);
end

%% ---------------------- LOCAL HELPER FUNCTIONS ---------------------------
function assert_all_fields(S, names, file)
for i = 1:numel(names)
    assert(isfield(S, names{i}), 'Missing variable "%s" in MAT file: %s', names{i}, file);
end
end

function [t, x] = unpack_timeseries(ts, name)
assert(isfield(ts,'time') && isfield(ts,'signals') && isfield(ts.signals,'values'), ...
    'Variable "%s" is not a Simulink timeseries-like struct with fields .time and .signals.values.', name);
t = ts.time(:);
x = ts.signals.values(:);
assert(numel(t)==numel(x), 'Size mismatch in "%s": time and values must have same length.', name);
end

function [t, x] = sort_by_time(t, x)
if any(diff(t) <= 0)
    [t, idx] = sort(t);
    x = x(idx);
end
end