# Thermally Robust SMA Ankle Actuation — Analysis Scripts

This repository provides a minimal dataset and three MATLAB scripts used to reproduce the paper figures and the quantitative metrics (tracking performance, cyclic consistency, and long-duration thermal endurance) for an agonist–antagonist SMA ankle actuation unit.

---

## Repository contents

```text
.
├── data/
│   ├── ankle_highPretension_tracking.mat
│   ├── ankle_relaxedState_tracking.mat
│   ├── ankle_cyclicConsistency_9cycles.mat
│   └── ankle_thermalEndurance_40min.mat
├── analyze_tracking_performance.m
├── analyze_cyclic_consistency.m
├── analyze_thermal_endurance.m
├── DATA_README.md
└── LICENSE
````

---

## Requirements

* **MATLAB**: R2020b+ (tested with **R2024a/R2024b**)
* **Toolboxes**

  * `analyze_thermal_endurance.m` requires **Statistics and Machine Learning Toolbox** (for `kmeans`).
  * The other scripts use base MATLAB functions only.

---

## Quick start

### 1) Open MATLAB in the repository root

Add scripts to the MATLAB path.

---

## Run the analyses

### A) Tracking performance (two configurations)

Edit the case selector inside the script:

```matlab
cfg.case = "HIGH";    % or "RELAXED"
```

Run:

```matlab
run("analyze_tracking_performance.m");
```

**Outputs**

* Figure with:

  * (a) reference vs measured angle
  * (b) tracking error
  * (c) PWM activity
* Console metrics: **RMSE**, **MAE**, **max|e|**, **tail mean error**

---

### B) Cyclic consistency (9 cycles)

Run:

```matlab
run("analyze_cyclic_consistency.m");
```

**Outputs**

* Mean response over the normalized cycle with **±1σ** band
* Optional **min–max envelope** plot (configurable)
* Console metrics: **sigma_mean**, **sigma_max**, envelope peak-to-peak, RMSE/MAE summaries

---

### C) Thermal endurance (40 minutes)

Run:

```matlab
run("analyze_thermal_endurance.m");
```

**Outputs**

* Paper figure: long-duration tracking + PWM
* Batch metrics figure (RMSE and bias per batch)
* Optional debug plots (configurable)
* Console metrics: global active-only **RMSE/MAE/MaxE** and trends (deg/h)

---

## Exporting figures (PDF)

Each script includes:

```matlab
cfg.export.enable = false;
```

Set to `true` to export vector PDFs:

```matlab
cfg.export.enable = true;
```

Exports are saved in the **current working directory** using the configured filename inside each script.

---

## Data format (important)

All `.mat` files store Simulink timeseries-like structs with fields:

* `.time`
* `.signals.values`

Required variable names:

* `real_pos` (measured angle, deg)
* `ref_pos` (reference angle, deg)
* `pwm_flexor1` (PWM duty, %, flexor)
* `pwm_extensor1` (PWM duty, %, extensor)

See **DATA_README.md** for the script-to-file mapping and dataset details.

---

## Reproducibility notes

* Script 1 computes metrics on interpolated signals (configurable plotting step).
* Script 3 computes metrics on full-rate data; downsampling is used **only for plotting**.
* Batch detection is automatic, using reference peak-to-peak + PWM features (k-means), with smoothing and duration constraints.

---

## License

Released under the **MIT License**. See `LICENSE`.
