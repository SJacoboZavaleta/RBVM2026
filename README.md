# Thermally Robust SMA Ankle Actuation — Analysis Scripts

This repository provides the experimental datasets and MATLAB scripts used to reproduce the results presented in the paper:

**“Thermally Robust SMA Ankle Actuation”**
Presented at the *Simposio CEA de Robótica, Bioingeniería, Visión por Computador y Automática Marina (RBVM 2026)*,
Bilbao, Spain, June 10–12, 2026.

The repository enables full reproducibility of the main experimental analyses:

* Tracking performance under different mechanical pre-tension conditions
* Cyclic consistency and inter-cycle dispersion
* Long-duration thermal endurance under passive cooling

All experiments were conducted on an agonist–antagonist SMA ankle actuation unit using a Hardware-in-the-Loop (HIL) setup.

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
```

---

## Requirements

* **MATLAB**: R2020b+ (tested with **R2024a/R2024b**)

* **Toolboxes**

  * `analyze_thermal_endurance.m` requires **Statistics and Machine Learning Toolbox** (for `kmeans`)
  * Other scripts use base MATLAB functions only

---

## Quick start

### 1) Open MATLAB in the repository root

Add the repository to the MATLAB path.

---

## Run the analyses

### A) Tracking performance (two configurations)

Edit inside the script:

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
* Console metrics:

  * **RMSE**, **MAE**, **max|e|**, **tail mean error**

---

### B) Cyclic consistency (9 cycles)

Run:

```matlab
run("analyze_cyclic_consistency.m");
```

**Outputs**

* Mean response over normalized cycle with **±1σ** band
* Optional **min–max envelope** plot
* Console metrics:

  * **sigma_mean**, **sigma_max**, peak-to-peak envelope
  * RMSE / MAE summaries

---

### C) Thermal endurance (40 minutes)

Run:

```matlab
run("analyze_thermal_endurance.m");
```

**Outputs**

* Paper figure: long-duration tracking + PWM
* Batch metrics figure (RMSE and bias per batch)
* Optional debug plots
* Console metrics:

  * Global active-only **RMSE**, **MAE**, **MaxE**
  * Batch-wise metrics (RMSE, MAE, MaxE, Bias, Tail)
  * RMSE/Bias trends (deg/h)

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

Exports are saved in the **current working directory**.

---

## Data format (important)

All `.mat` files contain Simulink timeseries-like structs:

* `.time`
* `.signals.values`

Required variables:

* `real_pos` — measured ankle angle (**deg**)
* `ref_pos` — reference ankle angle (**deg**)
* `pwm_flexor1` — flexor PWM duty (**%**)
* `pwm_extensor1` — extensor PWM duty (**%**)

See **DATA_README.md** for full dataset description and script mapping.

---

## Reproducibility notes

* Script 1 computes metrics on interpolated signals (plotting-oriented)
* Script 3 computes metrics on full-resolution data (downsampling used only for visualization)
* Batch detection is automatic using reference amplitude and PWM features (k-means clustering with smoothing and duration constraints)

---

## Citation

If you use this dataset or code, please cite:

**“Thermally Robust SMA Ankle Actuation”**, RBVM 2026.
DOI: *(to be updated after Zenodo publication)*

---

## License
This work is licensed under CC BY-NC-SA 4.0.

See `LICENSE` for details.
