# Metabolic trajectories and survival in mice

`metabolic-class` is an R pipeline for identifying distinct patterns of metabolic change across the lifespan and testing how those patterns relate to survival. The study analyses use body weight, fat mass, and fasting blood glucose from the Study of Longitudinal Aging in Mice (SLAM), with complementary body-weight analyses in the National Institute on Aging Interventions Testing Program (ITP).

The workflow fits trait-specific latent class mixed models (LCMMs), estimates each animal's posterior probability of class membership, and relates class membership or probabilities to survival using Kaplan–Meier summaries and Cox proportional hazards models. SLAM cohorts 1–10 provide the development data. Cohorts 16–18 support external validation, including analyses that restrict the measurements available for class assignment to early-life windows. The ITP workflow applies models fitted in control mice to intervention cohorts and supports downstream treatment-response analyses.

[Set up](#set-up) · [Reproduce the study](#reproduce-the-study) · [Use your own data](#use-your-own-data) · [Find outputs](#find-outputs)

## Set up

Install Git, **R 4.4.2** (the version in [`renv.lock`](renv.lock)), and Pandoc for R Markdown reporting. From a terminal:

```sh
git clone https://github.com/wfmueller29/metabolic-class.git
cd metabolic-class
Rscript -e 'renv::restore()'
Rscript -e 'renv::status(); print(rmarkdown::pandoc_available())'
```

The project [`.Rprofile`](.Rprofile) activates `renv` when R starts from the repository root. The lockfile records package versions and GitHub revisions for project dependencies, including [callframe](https://github.com/wfmueller29/callframe), [helphlme](https://github.com/wfmueller29/helphlme), [SLAM](https://github.com/wfmueller29/SLAM), and [consoler](https://github.com/wfmueller29/consoler). [`installer.R`](installer.R) installs unpinned packages.

### Match the numerical environment

For comparison with the reference analyses, use the official CRAN build of R for macOS on Apple Silicon (`arm64`) with R's bundled reference BLAS and LAPACK (`libRblas` and `libRlapack`). The lockfile captures R and package versions. Record the platform and numerical libraries separately because differences in those libraries can change model convergence, covariance factorization, or class assignment.

```sh
Rscript -e 'print(R.version[c("version.string", "platform")]); print(sessionInfo()[c("BLAS", "LAPACK")])'
```

If your R build uses OpenBLAS, set `OPENBLAS_NUM_THREADS=1` before starting R to limit BLAS to one thread. This is separate from the workers controlled by `plan` and `ncpus` in the YAML. Several supplied configurations use `multicore`. For a local test run or on a platform without forked workers, use `plan: sequential`, `ncpus: 1`, and a new `out_tag`. Reproduction across numerical environments can still differ.

On Apple Silicon, if `gdtools` fails to build or load with an error such as `_FT_Done_Face`, check that `pkg-config` resolves Cairo, Fontconfig, and FreeType for arm64. For the [CRAN macOS toolchain](https://mac.r-project.org/), the expected library prefix is `/opt/R/arm64`. Check it with `pkg-config --variable=prefix cairo`. If you installed the CRAN arm64 libraries there, run the restore with `PKG_CONFIG_PATH=/opt/R/arm64/lib/pkgconfig`.

## Reproduce the study

### 1. Stage the inputs

The public checkout contains analysis code and configurations. Obtain the study inputs and static figure assets from the project team before running the study workflow. Paths below are relative to the repository root and filenames are case-sensitive.

| Input | Destination | Required files |
| --- | --- | --- |
| SLAM cohorts 1–10 | `00a_clean_slam_c1-c10/data/` and `00a_clean_slam_c1-c10_landmark/data/` | `census.csv`, `BW_Temp_FC_All_2021-12-23.csv`, `gluc_lact_2021-12-01.csv`, `nmr_compiled_2021-11-10.csv`, `survival_2021-12-17.csv` |
| SLAM cohorts 16–18 | `00a_clean_slam_c16-c18/data/`, `00a_clean_slam_c16-c18_landmark/data/`, and `00a_clean_slam_c16-c18_landmark45/data/` | `Body-weight_2025-02-14.xlsx`, `Glucose_2025-02-14.xlsx`, `NMR-fat_2025-02-14.xlsx`, `Survival_2025-02-14.csv` |
| ITP intervention data | `00a_itp2/data/` | Eight CSVs. The `itp_bw_` and `itp_surv_` prefixes each take the suffixes `17aE2_16m.csv`, `17aE2_20m.csv`, `controls.csv`, and `rapa.csv`. |
| Genotyped ITP | `00a_clean_itp_geno/data/` | `itp_genotyped_bw_og.csv`, `Mortality_Class_Predictions_RW_JP_fixed(84).xlsx` (sheets 5 and 6), `main_cat_surv.csv` |
| SLAM healthcard | `95_healthcard_cod/data/` | `SLAM Healthcard reconciled.xlsx` (sheet `Healthcard`) |
| ITP genotype map | `98_itp_genotype/` | `um-het3-rqtl.csvr` |
| Static figure panels | `figures/images/` | Hand-made images referenced in [`figure_spec.R`](figures/figure_spec.R) |

For the SLAM rows, place the same named source files in each listed destination. [`preprocess.R`](preprocess.R) builds the derived longitudinal and survival datasets from those source files and the ITP inputs. The healthcard workbook and genotype map are read later by their respective downstream analyses.

### 2. Reproduce the analyses

After restoring the R environment and staging the study inputs, run this command from the repository root:

```sh
Rscript reproduce.R
```

[`reproduce.R`](reproduce.R) runs preprocessing, the configured SLAM and ITP training jobs, three external SLAM validations (the main held-out analysis and the 45- and 60-week landmark analyses), ITP class prediction, and the downstream analyses listed in the script. It finishes by rendering the publication figures and figure deck. Candidate fitting can be compute-intensive.

### 3. Check the figure deck

Inspect `figures/final_figure_deck.html` and `figures/output/panel_index.csv` for missing panels. The deck can render with missing assets. To rebuild the panels and deck from existing analysis outputs, run `Rscript render_figures.R`.

### 4. Record the environment

```sh
Rscript session_info.R
```

[`session_info.R`](session_info.R) writes a timestamped environment record in `run_records/`. It records the Git revision, R version and architecture, BLAS/LAPACK, and key package versions. It summarizes timings when a `run_records/run_log.csv` already exists. The current study driver has no step-timing instrumentation, so capture wall-clock time separately if needed.

## Use your own data

Run commands from the repository root and use the checked-in YAML files as templates. A YAML file passed as a command-line argument is resolved from the repository root when you run from there. The relative data paths and model-manifest paths **inside** the checked-in configurations are written from the perspective of `01_prep_model_data/`. Absolute data paths are also useful when developing a configuration.

| Goal | Entry point | Starting configuration |
| --- | --- | --- |
| Fit candidate LCMMs, select models, and generate training reports | [`train.R`](train.R) | [SLAM multi-trait training](inputs/train/slam_c1-c10_age_all_bwfatgluc.yaml) or [ITP body-weight training](inputs/train/itp_c10c11c13c16_age_controls_bw.yaml) |
| Apply an existing fit to an external cohort and generate validation reports | [`validate.R`](validate.R) | [SLAM external validation](inputs/validate/slam_c1-c10_x_slam_c16-c18.yaml) |
| Apply an existing fit and generate class assignments and posterior probabilities | [`predict.R`](predict.R) | [ITP control-to-treatment prediction](inputs/predict/itp_controls_p_treatment.yaml) |

Example to run train.R
```sh
Rscript train.R my_train.yaml
```

Example to run validate.R
```sh
Rscript validate.R my_validate.yaml
```

Example to run predict.R
```sh
Rscript predict.R my_predict.yaml
```

Start with one row per subject and measurement time in each longitudinal CSV. Use a shared subject identifier across longitudinal and survival tables, with one record per subject in the survival table. Confirm age units, follow-up times, event and censoring codes, and covariate coding before fitting or validating models. Check that the external data supply the age terms and covariates expected by the trained fit.

### YAML field reference

Use spaces for indentation and quote R formulas, hex colors, and interval strings. The examples below use the column names from the SLAM configurations. Copy a complete configuration from [`inputs/train/`](inputs/train), [`inputs/validate/`](inputs/validate), or [`inputs/predict/`](inputs/predict) before replacing its paths and column names.

#### Run settings and saved models

| Field | Value and effect |
| --- | --- |
| `out_tag` | String used to name stage manifests and output directories, such as `slam_bw_trial`. Choose a unique tag for each experiment. |
| `tag_time` | Boolean. Keep `FALSE` with the top-level scripts, which look up downstream manifests by `out_tag`. |
| `plan`, `ncpus` | Parallel strategy and worker count. Use `plan: sequential` and `ncpus: 1` for a serial run. A study config may specify `plan: multicore` with multiple workers on a platform that supports forked processes. |
| `sample_n` | `FALSE` uses all eligible subjects. A positive integer requests a shared subject subsample across outcomes during fitting. |
| `center`, `scale` | Booleans that control centering and standardization of model age terms. The example study settings are `center: TRUE` and `scale: FALSE`. Prediction windows use the original age scale. |
| `complete_ng` | `NULL` lets model selection choose the class count. To constrain it, give one count per outcome in `datasets` order, such as `[3, 3, 2]`. |
| `train_ng` | `NULL`, one class count per outcome, or `"complete_ng"` to reuse the counts selected on the complete dataset. Requested counts still have to meet the model-selection criteria and fall within the candidate grid. |
| `external_validate` | `FALSE` for fitting or prediction. For validation, point it to the trained run's stage 06 YAML, such as `"../06_create_figures/output/slam_c1-c10_age_all_bwfatgluc.yaml"`. |

For a prediction YAML, set `predict` to the trained run’s stage 06 YAML and `external_validate: FALSE`. Keep the training configuration and artifacts referenced by the manifest available.

#### Class labels and palettes

`custom_palette` and `custom_palette_train` control palettes for the complete-data and training-subset fits. Start with both set to `FALSE`. For custom palettes, pair `palette_colors` with `legend_labels`, and `palette_colors_train` with `legend_labels_train`. Keep the entries in fitted class order and quote colors such as `"#DF536B"`. Compare fitted trajectories before carrying class labels across fits.

#### Survival dataset

| Field | Value and effect |
| --- | --- |
| `survival_dataset.path` | CSV containing one record per subject. Keep this mapping for prediction too, since stage 04 uses the survival file to build the census. |
| `survival_dataset.id` | Identifier column used in the survival file, such as `"idno"`. |
| `survival_dataset.age_death` | Age at death or censoring, such as `"le_wk"`. Use the same units as the first age column. Training and validation preparation require measurements to precede this age. |
| `survival_dataset.event` | Event indicator column, such as `"dead_censor"`. Use 1 for death and 0 for right censoring. |

Add this block at the top level of the YAML, alongside `meta_dataset` and `datasets`. This example uses the SLAM cohorts 1–10 survival CSV generated by preprocessing. For external validation, use the survival CSV for the validation cohort.

```yaml
survival_dataset:
  path: "../00c_survival_data/output/slam_c1-c10/data/main_cat_surv.csv"
  id: "idno"
  age_death: "le_wk"
  event: "dead_censor"
```

The CSV should have one row per subject. For example, `idno,le_wk,dead_censor` could be followed by `101,87.4,1` for a death at 87.4 weeks and `102,95.0,0` for a subject right-censored at 95 weeks.

#### Survival formulas

```yaml
individual_cox:
  - "~ Class"
  - "~ Class + sex * strain"
  - "~ Class + sex + strata(strain)"
combined_cox:
  forms:
    - "~ <class+> + sex + strain"
    - "~ <probs+> + sex + strata(strain)"
    - "~ <probs+> + sex + strata(strain) + frailty(cohort)"
  tts: [NULL, NULL, NULL]
```

- `individual_cox` supplies one-sided formulas for each trait's class models. Use `Class` for the class term. The report code supplies the survival response.
- `combined_cox.forms` supplies one-sided formulas across traits. `<class+>` and `<probs+>` expand to additive class or posterior-probability terms. The corresponding `*` placeholders expand those terms with R's interaction operator.
- `combined_cox.tts` follows the order of `forms`. Use a YAML `NULL` for a formula without time transformations. For a formula that uses `tt()`, supply quoted R function definitions in the same order as the transformed terms, for example `["function(x, t, ...) x * log(t + 20)"]`.

#### Age windows and measurement frequency

```yaml
prediction_data:
  filter_interval:
    intervals:
      - [age_wk_ns: "[6.5, 60]"]
      - [age_wk_ns: "[19.5, 60]"]
  filter_window:
    age_var: "age_wk"
    start: 6.5
    end: 117
    window_size_vector: [26, 52]
    step: 13
  filter_cumulative:
    age_var: "age_wk"
    start_vector: [6.5, 19.5]
    end: 117
    step: 13
  resample:
    age_var: "age_wk"
    fraction_vector: [0.25, 0.5, 0.75, 1]
```

- `filter_interval.intervals` lists fixed intervals keyed by the original-scale age column with the `_ns` suffix. Square brackets include a boundary and parentheses exclude it. For example, `"[19.5, 60)"` includes 19.5 and excludes 60.
- `filter_window` moves fixed-width windows from `start` toward `end` in increments of `step`. Each value of `window_size_vector` defines a width in the units of `age_var`.
- `filter_cumulative` anchors a series at each value in `start_vector` and advances the upper bound toward `end` by `step`.
- `resample.fraction_vector` gives fractions of measurements to retain, expressed as numbers from greater than zero through one. For `filter_window`, `filter_cumulative`, and `resample`, specify the base age name in `age_var`, such as `"age_wk"`.

#### Subject metadata and train/test split

| Field | Value and effect |
| --- | --- |
| `meta_dataset.id` | Subject identifier column. Use a numeric ID such as `"idno"`, with the same column name and values in the linked files. Stage 01 coerces longitudinal IDs to numeric. |
| `meta_dataset.age_var` | Age columns in increasing polynomial order. For `["age_wk", "age_wk2"]`, provide both columns in the longitudinal data. The first is the underlying age for follow-up checks and plotting. |
| `meta_dataset.covariates` | Columns to carry through preparation, such as `["sex", "strain"]`. Include the variables needed for split stratification and downstream formulas. |
| `meta_dataset.covariates_dummy` | Existing indicator columns used by model formulas, such as `["sex_F", "strain_HET3"]`. Supply these columns in the input CSVs. |
| `meta_dataset.train_test.sample_by` | Categorical columns used together to stratify the subject-level split, such as `["sex", "strain"]`. |
| `meta_dataset.train_test.split` | Training fraction, such as `0.8` for an 80/20 split. Measurements from a given subject are kept together. |

Stage 01 retains subjects shared across all configured outcomes after dropping rows with missing outcome values. When adapting an external validation or prediction config, keep the outcome entries in the same order as training and match the measurement units, age terms, and model covariate coding.

#### One model specification per outcome

`datasets` is a YAML list. The following entry shows the nesting for a body-weight outcome:

```yaml
datasets:
  - name: "slam"
    path: "../00b_dataset_mods/output/slam_c1-c10/data/slam_bw_og.csv"
    outcome: "bw"
    model:
      fixed: "~ age_wk + age_wk2 + sex_F * strain_HET3"
      fixcov: ["sex_F", "strain_HET3"]
      mixture: "~ age_wk + age_wk2"
      random:
        - "~ 1"
        - "~ age_wk"
        - "~ age_wk + age_wk2"
      idiag: [FALSE, TRUE]
      nwg: [FALSE, TRUE]
      ng_max: 5
    labels:
      oc_name: "Body Weight"
      oc_units: "(g)"
      age_var_name: "Age"
      age_var_units: "(weeks)"
      data_name: "SLAM Body Weight"
    harmonize:
      execute: TRUE
      formula: "~ age_wk + age_wk2 + sex * strain + (1|idno)"
      variable: "cohort"
```

| Field within a dataset entry | Value and effect |
| --- | --- |
| `name`, `path`, `outcome` | Dataset identifier used in run metadata, source path, and numeric response column. Stage 01 reads CSVs and single-object `.RDATA` inputs. |
| `model.fixed` | Right-hand side for the fixed effects. The pipeline prepends the response column. |
| `model.fixcov` | Names of fixed-effect covariate columns used with the fit, such as the sex and strain indicators above. List the individual columns used in an interaction. |
| `model.mixture` | Right-hand side for terms whose fixed-effect coefficients can differ across latent classes. |
| `model.random` | Candidate right-hand sides for subject-level random effects. The example tries a random intercept, a random linear age slope, and random linear and quadratic age slopes. |
| `model.idiag` | Boolean candidates. `TRUE` uses a diagonal random-effects covariance matrix. `FALSE` allows covariance between random effects. |
| `model.nwg` | Boolean candidates. `TRUE` allows class-specific proportional scaling of the random-effects covariance matrix in multi-class fits. |
| `model.ng_max` | Largest class count to evaluate. The candidate grid starts at one class. |
| `labels` | `oc_name` and `oc_units` label the response. `age_var_name` and `age_var_units` label time. `data_name` labels the dataset in reports. |
| `harmonize` | `execute` enables harmonization. `formula` specifies the adjustment model, and `variable` identifies the grouping column or columns, such as `"cohort"` or `["cohort", "site"]`. Set `execute: FALSE` when the analysis calls for no harmonization. |

## Find outputs

The file-based workflow passes a run-specific YAML manifest between stages. Generated files are generally under the producing stage's `output/` directory.

| Stage | What to look for |
| --- | --- |
| [01 · Prepare data](01_prep_model_data) | Prepared measurements and a run manifest. |
| [02 · Fit candidates](02_model) | Candidate LCMM fits and the manifest consumed by model selection. |
| [03 · Select models](03_model_select) | Comparison report and selected fits. The selector ranks converged candidates by BIC after requiring the smallest class to contain at least 5% of subjects and applying any requested class-count constraint. |
| [04 · Create census](04_create_census) | Subject-level class assignments and posterior probabilities. Look for `output/RUN_TAG/complete_census.csv`. |
| [05 · Build prediction datasets](05_prediction_data) | Age-window and measurement-subsampling datasets used to evaluate class assignment. |
| [06 · Create figures](06_create_figures) and [07 · Display figures](07_display_figures) | Run-level figures, tables, and reports. The stage 06 manifest links training to external validation or prediction. |
| [Publication figures](99_pub_ready_figs) and [figure deck](figures) | Publication panels in `99_pub_ready_figs/output/`, the rendered `figures/final_figure_deck.html`, and numbered panel exports in `figures/output/panels/`. |

The separate analysis directories cover [joint longitudinal–survival models](94_jointlcm), [treatment response](97_treatment_response), [genotype analyses](98_itp_genotype), and other sensitivity and descriptive analyses. See the driver for the subset run automatically.

For questions about the code, open a [GitHub issue](https://github.com/wfmueller29/metabolic-class/issues). Include the commit, command, run tag, and error message. When referencing a run, record the repository URL, its commit SHA, and the configuration used. This project builds on [`traj_models`](https://github.com/wfmueller29/traj_models).
