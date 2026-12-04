# Complementary experiment: sputum cell composition, measured vs DNAm-predicted

Branch `complementary-cell-deconvolution`. Requested by David on 2026-12-04.

| Report | Question |
|---|---|
| `reports/01_measured_vs_predicted_cells.html` | How well do microscopy differential counts agree with Houseman/EpiDISH-predicted fractions? |
| `reports/02_ewas_measured_vs_predicted.html` | Does the EWAS change when cells are adjusted with predicted instead of measured fractions (and with/without SVs)? Which is more reliable? |

## Key results
- Agreement measured vs predicted is moderate (Spearman ~0.5 for neutrophils, macrophages, eosinophils), poor for lymphocytes (~0.15) and epithelium (~0.36). Macrophages have no reference.
- The published EWAS (`scripts_R/04a`, `08`) reads `ew$analyses$all` = covariates WITHOUT the surrogate variables, although the methods say the models are SV-adjusted. Reproduced exactly here.
- With SVs: λ ≈ 1 in all 14 contrasts; A1 23,378 → 0 hits, C1 2,479 → 0, C2 33 → 9. C1 hits were 88% cell-composition marker CpGs.
- With SVs, measured vs predicted cells give nearly the same results (t-stat r 0.86–0.97).
- Robust finding: C2 (severe non-atopic) signature, CHSY3, GALNT10, ADAMTS12, TTLL11, WFDC3 + 4 intergenic CpGs.

## Run order (from the repository root)
1. `sbatch experiments/cell_deconvolution/scripts/run_01_deconvolution.sh`
2. `sbatch experiments/cell_deconvolution/scripts/run_02_ewas_array.sh` (42 tasks: 3 cell arms x 14 contrasts; each saves the model without and with SVs)
3. `sbatch experiments/cell_deconvolution/scripts/run_03_compare.sh` and `run_04_enrichment.sh`
4. Render `reports/*.Rmd` with `rmarkdown::render()`.

KEGG uses a snapshot (`results/kegg_hsa_snapshot.rds`) fetched on the login node, because compute nodes have no internet. Per-sample predicted fractions and the full per-probe tables are git-ignored (individual-level / size).
