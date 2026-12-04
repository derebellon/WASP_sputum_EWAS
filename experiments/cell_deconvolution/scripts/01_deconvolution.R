## =============================================================================
## Complementary experiment 1: reference-based cell-type deconvolution of the
## sputum methylomes, to compare with the microscopy differential counts that the
## primary EWAS used as covariates.
##
## Methods (all Houseman-type reference projections unless stated):
##   HEPI_CP  : hierarchical EpiDISH (Zheng et al. 2018), Houseman constrained
##              projection (CP). Step 1 = epithelial / fibroblast / immune
##              (centEpiFibIC.m); step 2 splits immune into B, NK, CD4T, CD8T,
##              Mono, Neutro, Eos (centBloodSub.m). PRIMARY: it is the only
##              reference set here that contains an epithelial component, which
##              sputum has (squamous + bronchial epithelial cells).
##   HEPI_RPC : same references, robust partial correlations (sensitivity).
##   SALIVA_HS: meffil Houseman with a saliva reference (epithelial + immune cells).
##   BLOOD_HS : meffil Houseman with a blood-only reference (no epithelium), to
##              show what the "classic" Houseman blood reference does in sputum.
##
## Output: results/predicted_cell_fractions.csv (one row per sample, all methods)
## Run on a compute node (needs ~20 GB): see scripts/run_01_deconvolution.sh
## =============================================================================
suppressPackageStartupMessages({
  library(dplyr); library(readr); library(EpiDISH); library(meffil)
})
source("scripts_R/00_config.R")
EXP_DIR <- "experiments/cell_deconvolution"

load(file.path(DATA_DIR, "clinical_QC-EPIGEN_meffil.RData"))   # qc_epigen_df (183 analysed samples)
load(file.path(DATA_DIR, "beta_total_meffil.RData"))           # beta_total_meffil (CpG x sample)
beta <- beta_total_meffil[, qc_epigen_df$Sample_Name, drop = FALSE]
rm(beta_total_meffil); gc()
stopifnot(identical(colnames(beta), qc_epigen_df$Sample_Name))
cat("[beta]", dim(beta), "\n")

## ---- HEpiDISH (CP = Houseman, and RPC) -----------------------------------
data(centEpiFibIC.m); data(centBloodSub.m)
run_hepi <- function(method) {
  fr <- hepidish(beta.m = beta, ref1.m = centEpiFibIC.m, ref2.m = centBloodSub.m,
                 h.CT.idx = 3, method = method)
  fr <- as.data.frame(fr); colnames(fr) <- paste0(colnames(fr))
  fr$Sample_Name <- rownames(fr); fr
}
hepi_cp  <- run_hepi("CP")
hepi_rpc <- run_hepi("RPC")
cat("[HEpiDISH CP] cols:", paste(colnames(hepi_cp), collapse = ","), "\n")

## ---- meffil Houseman, blood reference -------------------------------------
refs <- meffil.list.cell.type.references()
cat("[meffil refs]", paste(refs, collapse = " | "), "\n")
blood_ref <- intersect(c("blood gse35069 complete", "blood gse167998", "blood idoloptimized epic",
                         "blood gse35069"), refs)[1]
cat("[meffil] using reference:", blood_ref, "\n")
bl <- meffil.estimate.cell.counts.from.betas(beta, cell.type.reference = blood_ref)
bl <- as.data.frame(bl); bl$Sample_Name <- rownames(bl)

sal_ref <- intersect(c("saliva gse147318", "saliva gse48472"), refs)[1]
cat("[meffil] saliva reference:", sal_ref, "\n")
sa <- meffil.estimate.cell.counts.from.betas(beta, cell.type.reference = sal_ref)
sa <- as.data.frame(sa); sa$Sample_Name <- rownames(sa)

pref <- function(df, p) { nm <- setdiff(names(df), "Sample_Name"); names(df)[match(nm, names(df))] <- paste0(p, nm); df }
out <- qc_epigen_df %>% dplyr::select(Sample_Name, studysubjectid) %>%
  left_join(pref(hepi_cp,  "HEPI_CP_"),  by = "Sample_Name") %>%
  left_join(pref(hepi_rpc, "HEPI_RPC_"), by = "Sample_Name") %>%
  left_join(pref(bl,       "BLOOD_HS_"), by = "Sample_Name") %>%
  left_join(pref(sa,       "SALIVA_HS_"), by = "Sample_Name")
attr(out, "blood_reference") <- blood_ref
write_csv(out, file.path(EXP_DIR, "results", "predicted_cell_fractions.csv"))
writeLines(c(paste("blood:", blood_ref), paste("saliva:", sal_ref)), file.path(EXP_DIR, "results", "blood_reference_used.txt"))
cat("[ok] wrote", nrow(out), "samples x", ncol(out), "cols\n")
