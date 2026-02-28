# Dataset & Script Mapping (DATA_README)

This document describes the `.mat` files and how each script uses them.

## Data files

All data files live in `data/`:

1. `ankle_highPretension_tracking.mat`
2. `ankle_relaxedState_tracking.mat`
3. `ankle_cyclicConsistency_9cycles.mat`
4. `ankle_thermalEndurance_40min.mat`

## Required variables in each .mat

Each `.mat` contains Simulink timeseries-like structs:

- `real_pos`:
  - `real_pos.time`           (Nx1)
  - `real_pos.signals.values` (Nx1)  measured ankle angle in **deg**
- `ref_pos`:
  - `ref_pos.time`            (Nx1)  (can differ from `real_pos.time`)
  - `ref_pos.signals.values`  (Nx1)  reference ankle angle in **deg**
- `pwm_flexor1`:
  - `pwm_flexor1.time`            (Mx1)
  - `pwm_flexor1.signals.values`  (Mx1) flexor PWM duty in **%** (0–100)
- `pwm_extensor1`:
  - `pwm_extensor1.time`            (Kx1)
  - `pwm_extensor1.signals.values`  (Kx1) extensor PWM duty in **%** (0–100)

Notes:
- Time vectors are expected to be **monotonically increasing**. Scripts sort if needed.
- PWM signals are treated as zero-order hold (ZOH) using `interp1(...,"previous",0)`.

## Script-to-file mapping

### Script 1 — Tracking Performance
File: `analyze_tracking_performance.m`

Uses:
- `data/ankle_highPretension_tracking.mat` when `cfg.case="HIGH"`
- `data/ankle_relaxedState_tracking.mat`  when `cfg.case="RELAXED"`

Required variables:
- `ref_pos`, `real_pos`, `pwm_flexor1`, `pwm_extensor1`

Outputs:
- One figure: tracking, error, PWM
- Metrics: RMSE, MAE, max|e|, tail mean error

---

### Script 2 — Cyclic Consistency
File: `analyze_cyclic_consistency.m`

Uses:
- `data/ankle_cyclicConsistency_9cycles.mat`

Required variables:
- `ref_pos`, `real_pos`
(PWM channels are not required.)

Outputs:
- Mean cycle with ±1σ band
- Optional min–max envelope plot
- Metrics: sigma_mean, sigma_max, peak-to-peak envelope, RMSE/MAE summaries

---

### Script 3 — Thermal Endurance
File: `analyze_thermal_endurance.m`

Uses:
- `data/ankle_thermalEndurance_40min.mat`

Required variables:
- `ref_pos`, `real_pos`, `pwm_flexor1`, `pwm_extensor1`

Outputs:
- Paper figure: tracking + PWM
- Batch metrics figure
- Optional debug figure
- Metrics: global active-only RMSE/MAE/MaxE, batch-wise RMSE/MAE/MaxE/Bias/Tail,
  plus RMSE/Bias trends (deg/h)

Toolbox requirement:
- Statistics and Machine Learning Toolbox (k-means).