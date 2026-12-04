## =============================================================================
## Complementary experiment 2: does the EWAS change if cell composition is
## adjusted with DNAm-predicted fractions instead of microscopy counts?
##
## Same model as scripts_R/04a_ewas_contrasts.R (meffil.ewas, SVA, seed 12345,
## covariates sex + age + cell terms), same 14 contrasts, same samples
## (complete cases on the measured counts, so only the cell terms change).
## Three arms:
##   MEASURED : microscopy ratios (neutrophils, lymphocytes, monocytes/macrophages,
##              eosinophils, squamous cells), exactly as in the primary analysis.
##   PREDICTED: HEpiDISH Houseman-CP fractions mapped to the same five cell groups:
##              Neutro, Lymph = B+NK+CD4T+CD8T, Mono, Eos, Epi (Fib left out as
##              the reference category, so the design is not collinear).
##   NONE     : no cell adjustment (sex + age only); reference for how much any
##              cell adjustment matters.
##
## Two models are saved per arm: <ARM> = meffil "all" table (covariates only, which is
## what the published step 04a reads, i.e. SVs estimated but NOT in the model) and
## <ARM>_SVA = meffil "sva" table (covariates + surrogate variables).
##
## Usage (array task 1..42): Rscript 02_ewas_cell_adjustment.R <task_id>
##   task 1-14 = MEASURED, 15-28 = PREDICTED, 29-42 = NONE (contrast = (task-1)%%14+1)
## =============================================================================
suppressPackageStartupMessages({ library(meffil); library(dplyr); library(readr) })
args <- commandArgs(trailingOnly = TRUE); task <- as.integer(args[1])
n_cores <- as.integer(Sys.getenv("SLURM_CPUS_PER_TASK", unset = 4)); options(mc.cores = n_cores)
source("scripts_R/00_config.R")
EXP_DIR <- "experiments/cell_deconvolution"
OUT_DIR <- file.path(EXP_DIR, "results", "ewas"); dir.create(OUT_DIR, recursive = TRUE, showWarnings = FALSE)

inputs <- c(
  A1 = "df_A1_asthma_GLOBAL_vs_CONTROLS",            A2 = "df_A2_asthma_ATOPIC_vs_Control_Atopic",
  A3 = "df_A3_asthma_NONATOPIC_vs_Control_NonAtopic", A4 = "df_B5_atopy_CONTROLS_C6_vs_C4",
  A5 = "df_B6_atopy_IN_ASTHMA",                       A6 = "df_B7_atopy_GLOBAL",
  A7 = "df_A7_severity_INDEPENDENT",                  A8 = "df_A8_severity_ATOPIC_C1_vs_C3",
  A9 = "df_A9_phenotype_signature_C1_vs_rest",        A10 = "df_A10_phenotype_signature_C2_vs_rest",
  A11 = "df_A11_phenotype_signature_C3_vs_rest",      A12 = "df_A12_phenotype_signature_C4_vs_rest",
  A13 = "df_A13_phenotype_signature_C5_vs_rest",      A14 = "df_A14_phenotype_signature_C6_vs_rest")
arms <- c("MEASURED", "PREDICTED", "NONE")
arm  <- arms[(task - 1) %/% 14 + 1]
code <- names(inputs)[(task - 1) %% 14 + 1]
cat("[task]", task, arm, code, inputs[[code]], "\n")

load(file.path(DATA_DIR, paste0(inputs[[code]], ".RData")))   # beta_sub, keep
keep <- keep %>% mutate(comparison = droplevels(factor(comparison)))

meas <- c("neutrophils1_ratio","lymphocytes1_ratio","monocytesmacrophages1_ratio",
          "eosinophils1_ratio","squamouscells1_ratio")
pred <- read_csv(file.path(EXP_DIR, "results", "predicted_cell_fractions.csv"), show_col_types = FALSE) %>%
  transmute(Sample_Name,
            pred_neutro = HEPI_CP_Neutro,
            pred_lymph  = HEPI_CP_B + HEPI_CP_NK + HEPI_CP_CD4T + HEPI_CP_CD8T,
            pred_mono   = HEPI_CP_Mono,
            pred_eos    = HEPI_CP_Eosino,
            pred_epi    = HEPI_CP_Epi)
keep <- keep %>% left_join(pred, by = "Sample_Name")

## identical sample set for all arms: complete on comparison + sex + age + measured cells
ok <- complete.cases(keep[, c("comparison", "sex", "age", meas)])
keep <- keep[ok, , drop = FALSE]; beta_sub <- beta_sub[, keep$Sample_Name, drop = FALSE]
stopifnot(identical(colnames(beta_sub), keep$Sample_Name), !anyNA(keep$pred_epi))

covs <- switch(arm,
  MEASURED  = c("sex", "age", meas),
  PREDICTED = c("sex", "age", "pred_neutro", "pred_lymph", "pred_mono", "pred_eos", "pred_epi"),
  NONE      = c("sex", "age"))
covs <- covs[vapply(covs, function(cn) length(unique(na.omit(keep[[cn]]))) > 1, logical(1))]

set.seed(12345)
sva_used <- TRUE
ew <- tryCatch(meffil.ewas(beta_sub, variable = keep$comparison,
                           covariates = keep[, covs, drop = FALSE], sva = TRUE),
  error = function(e) { cat("[warn] SVA failed:", conditionMessage(e), "-> no SVA\n"); NULL })
if (is.null(ew)) { sva_used <- FALSE
  ew <- meffil.ewas(beta_sub, variable = keep$comparison,
                    covariates = keep[, covs, drop = FALSE], sva = FALSE) }

## meffil returns one table per covariate set: "all" = covariates only (this is the
## table the published step 04a reads), "sva" = covariates + surrogate variables.
## Both are written so the comparison can show the effect of SVA as well.
annot <- as.data.frame(meffil.get.features("epic"))
annot <- annot[, intersect(c("name", "gene.symbol"), names(annot)), drop = FALSE]
models <- c(COV = "all", SVA = "sva")
for (mname in names(models)) {
  an <- ew$analyses[[models[[mname]]]]
  if (is.null(an)) { cat("[skip] no", models[[mname]], "analysis\n"); next }
  res <- as.data.frame(an$table); res$probeID <- rownames(res)
  res <- res %>% left_join(annot, by = c("probeID" = "name")) %>%
    transmute(probeID, beta = coefficient, se = coefficient.se, t = t.statistic, p = p.value,
              gene_all = gene.symbol,
              gene = ifelse(!is.na(gene.symbol) & gene.symbol != "", sub(";.*", "", gene.symbol), NA_character_)) %>%
    arrange(p) %>% mutate(fdr = p.adjust(p, "fdr"))
  arm_m <- if (mname == "COV") arm else paste0(arm, "_SVA")
  stem <- file.path(OUT_DIR, paste0(arm_m, "_", code))
  write_csv(res, paste0(stem, ".csv.gz"))
  chisq <- qchisq(1 - res$p[is.finite(res$p) & res$p > 0], 1)
  write_csv(tibble(arm = arm_m, code, contrast = inputs[[code]], n = ncol(beta_sub),
                   n_case = as.integer(table(keep$comparison)[2]), n_ref = as.integer(table(keep$comparison)[1]),
                   covariates = paste(covs, collapse = "+"), model = models[[mname]],
                   n_sv = if (mname == "SVA") tryCatch(as.integer(ew$sva.ret$n.sv), error = function(e) NA_integer_) else 0L,
                   n_tested = nrow(res), n_fdr05 = sum(res$fdr < 0.05), n_hits = sum(res$fdr < 0.05 & abs(res$beta) > 0.01),
                   n_bonf = sum(res$p < 0.05 / nrow(res)), lambda = median(chisq) / qchisq(0.5, 1)),
            paste0(stem, "_SUMMARY.csv"))
  cat("[ok]", arm_m, code, "hits:", sum(res$fdr < 0.05 & abs(res$beta) > 0.01), "\n")
}
