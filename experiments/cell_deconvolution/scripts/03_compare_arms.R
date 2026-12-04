## =============================================================================
## Complementary experiment 2 (comparison step): MEASURED vs PREDICTED vs NONE.
## Reads the 42 per-arm EWAS tables written by 02_ewas_cell_adjustment.R and writes
## compact comparison tables used by reports/02_ewas_measured_vs_predicted.Rmd:
##   compare_summary.csv          one row per arm x contrast (hits, lambda, ...)
##   compare_pairwise.csv         per contrast, arm-vs-arm agreement metrics
##   compare_reproduction.csv     MEASURED arm vs the published results/04_ewas
##   compare_top_genes.csv        top 30 CpGs per arm x contrast
##   compare_hits_long.csv.gz     every hit (FDR<0.05 & |beta|>0.01) per arm x contrast
##   compare_cellmarker.csv       share of hits that are cell-composition marker CpGs
##   compare_known_genes.csv      hits in a curated asthma / type-2 airway gene panel
##   enrich_<arm>_<code>_{KEGG,GO}.csv  gometh on the top-200 CpGs (same rule as step 06)
## Run on a compute node: scripts/run_03_compare.sh
## =============================================================================
suppressPackageStartupMessages({
  library(dplyr); library(readr); library(tidyr); library(missMethyl); library(data.table)
})
source("scripts_R/00_config.R")
EXP  <- "experiments/cell_deconvolution"
EW   <- file.path(EXP, "results", "ewas")
OUT  <- file.path(EXP, "results", "compare"); dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
ENR  <- file.path(OUT, "enrichment");          dir.create(ENR, showWarnings = FALSE)
arms <- c("MEASURED", "PREDICTED", "NONE")
codes <- paste0("A", 1:14)
orig_stem <- c(A1 = "A1_asthma_GLOBAL_vs_CONTROLS", A2 = "A2_asthma_ATOPIC_vs_Control_Atopic",
  A3 = "A3_asthma_NONATOPIC_vs_Control_NonAtopic", A4 = "A4_atopy_CONTROLS_C6_vs_C4",
  A5 = "A5_atopy_IN_ASTHMA", A6 = "A6_atopy_GLOBAL", A7 = "A7_severity_INDEPENDENT",
  A8 = "A8_severity_ATOPIC_C1_vs_C3", A9 = "A9_phenotype_signature_C1_vs_rest",
  A10 = "A10_phenotype_signature_C2_vs_rest", A11 = "A11_phenotype_signature_C3_vs_rest",
  A12 = "A12_phenotype_signature_C4_vs_rest", A13 = "A13_phenotype_signature_C5_vs_rest",
  A14 = "A14_phenotype_signature_C6_vs_rest")
is_hit <- function(r) r$fdr < 0.05 & abs(r$beta) > 0.01

rd <- function(arm, code) fread(file.path(EW, paste0(arm, "_", code, ".csv.gz")),
                                select = c("probeID", "beta", "t", "p", "fdr", "gene", "gene_all"))

## ---- cell-marker CpGs: strongly associated with measured OR predicted fractions --
load(file.path(DATA_DIR, "clinical_QC-EPIGEN_meffil.RData"))
load(file.path(DATA_DIR, "beta_total_meffil.RData"))
B <- beta_total_meffil[, qc_epigen_df$Sample_Name]; rm(beta_total_meffil); gc()
pred <- read_csv(file.path(EXP, "results/predicted_cell_fractions.csv"), show_col_types = FALSE)
pred <- pred[match(colnames(B), pred$Sample_Name), ]
C <- cbind(as.matrix(qc_epigen_df[, c("neutrophils1_ratio", "lymphocytes1_ratio", "monocytesmacrophages1_ratio",
                                      "eosinophils1_ratio", "squamouscells1_ratio")]),
           pred_neutro = pred$HEPI_CP_Neutro, pred_mono = pred$HEPI_CP_Mono,
           pred_eos = pred$HEPI_CP_Eosino, pred_epi = pred$HEPI_CP_Epi,
           pred_lymph = pred$HEPI_CP_B + pred$HEPI_CP_NK + pred$HEPI_CP_CD4T + pred$HEPI_CP_CD8T)
ok <- complete.cases(C); Bk <- B[, ok]; Ck <- scale(C[ok, ])
## Pearson r of every CpG with every cell fraction, vectorised on standardised data
Bz <- t(scale(t(Bk))); Bz[!is.finite(Bz)] <- 0
R  <- (Bz %*% Ck) / (ncol(Bz) - 1)
max_r <- apply(abs(R), 1, max)
cellmarker <- names(max_r)[max_r > 0.5]
cat("[cell-marker CpGs |r|>0.5]", length(cellmarker), "\n")
fwrite(data.table(probeID = names(max_r), max_abs_r_cell = round(max_r, 3),
                  which_cell = colnames(R)[apply(abs(R), 1, which.max)])[max_abs_r_cell > 0.3],
       file.path(OUT, "cpg_cell_association.csv.gz"))
rm(B, Bk, Bz); gc()

## ---- curated panel: type-2 airway inflammation / asthma genes ----------------
known <- c("POSTN","CLCA1","SERPINB2","CST1","CST2","CST4","CCL26","CCL11","CCL24","CCL17","CCL22",
  "ALOX15","NOS2","CDH26","NTRK1","NTRK2","DPP4","FETUB","CPA3","TPSAB1","MS4A2","FCER1A","HDC","KIT",
  "IL4","IL5","IL13","IL33","IL1RL1","TSLP","IL4R","IL5RA","IL13RA1","IL13RA2","IL25","IL17RB","CCR3","CCR4",
  "GATA1","GATA2","GATA3","SIGLEC8","CLC","PRG2","PRG3","EPX","RNASE2","RNASE3","CEBPE","ALOX5","ALOX5AP","LTC4S",
  "CYSLTR1","HPGDS","PTGDR2","PTGDS","MUC5AC","MUC5B","SCGB1A1","ORMDL3","GSDMB","GSDMA","IKZF3","ZPBP2",
  "SMAD3","RORA","IL18R1","IL1RL2","TLR1","TLR6","CD274","HLA-DQA1","HLA-DQB1","HLA-DRB1","ACOT7","EPAS1",
  "SMAD7","TGFB1","CHI3L1","CHIT1","ARG1","CD1A","SOCS1","STAT6","CCL5","CXCL8","IL1B","IL6","TNF","CXCR2",
  "FPR1","FCGR3B","CSF3R","MMP9","S100A8","S100A9","SAA1","LCN2","CEACAM8","ELANE","MPO","AZU1","PRTN3")

## ---- per arm x contrast -------------------------------------------------------
S <- list(); P <- list(); TOP <- list(); HL <- list(); CM <- list(); KN <- list(); REP <- list()
for (code in codes) {
  r <- setNames(lapply(arms, rd, code = code), arms)
  ok_arms <- arms[file.exists(file.path(EW, paste0(arms, "_", code, ".csv.gz")))]
  for (a in arms) {
    x <- r[[a]]; h <- x[is_hit(x)]
    HL[[paste(a, code)]] <- h[, .(arm = a, code, probeID, beta, p, fdr, gene)]
    TOP[[paste(a, code)]] <- x[order(p)][1:30, .(arm = a, code, rank = 1:30, probeID, gene, beta, p, fdr)]
    CM[[paste(a, code)]] <- data.table(arm = a, code, n_hits = nrow(h),
      pct_cellmarker = if (nrow(h)) 100 * mean(h$probeID %in% cellmarker) else NA_real_,
      pct_cellmarker_top200 = { tt <- x[abs(beta) > 0.01][order(fdr, -abs(beta))][1:200]; 100 * mean(tt$probeID %in% cellmarker) })
    hg <- unique(na.omit(unlist(strsplit(h$gene_all, ";"))))
    t200g <- unique(na.omit(unlist(strsplit(x[abs(beta) > 0.01][order(fdr, -abs(beta))][1:200]$gene_all, ";"))))
    KN[[paste(a, code)]] <- data.table(arm = a, code, n_hit_genes = length(hg),
      known_in_hits = paste(sort(intersect(hg, known)), collapse = ", "), n_known_in_hits = length(intersect(hg, known)),
      known_in_top200 = paste(sort(intersect(t200g, known)), collapse = ", "), n_known_in_top200 = length(intersect(t200g, known)))

    ## enrichment, same candidate rule as scripts_R/06 (top 200 by FDR among |beta|>0.01)
    cand <- x[abs(beta) > 0.01][order(fdr, -abs(beta))]$probeID[1:200]
    for (coll in c("KEGG", "GO")) {
      e <- tryCatch(topGSA(gometh(sig.cpg = cand, all.cpg = x$probeID, collection = coll,
                                  array.type = "EPIC", sig.genes = TRUE), number = Inf),
                    error = function(e) NULL)
      if (!is.null(e)) { e$term_id <- rownames(e); fwrite(e, file.path(ENR, sprintf("enrich_%s_%s_%s.csv", a, code, coll))) }
    }
  }
  ## pairwise agreement
  for (pr in list(c("MEASURED", "PREDICTED"), c("MEASURED", "NONE"), c("PREDICTED", "NONE"))) {
    a <- r[[pr[1]]]; b <- r[[pr[2]]]; m <- merge(a, b, by = "probeID", suffixes = c(".a", ".b"))
    ha <- m$probeID[is_hit(data.frame(fdr = m$fdr.a, beta = m$beta.a))]
    hb <- m$probeID[is_hit(data.frame(fdr = m$fdr.b, beta = m$beta.b))]
    ta <- m[order(p.a)]$probeID[1:1000]; tb <- m[order(p.b)]$probeID[1:1000]
    u <- union(ha, hb); mu <- m[probeID %in% u]
    P[[paste(code, pr[1], pr[2])]] <- data.table(code, arm_a = pr[1], arm_b = pr[2],
      r_t_all = cor(m$t.a, m$t.b), r_beta_all = cor(m$beta.a, m$beta.b),
      n_hits_a = length(ha), n_hits_b = length(hb), n_shared = length(intersect(ha, hb)),
      jaccard = if (length(u)) length(intersect(ha, hb)) / length(u) else NA_real_,
      pct_a_replicated_in_b = if (length(ha)) 100 * length(intersect(ha, hb)) / length(ha) else NA_real_,
      pct_a_nominal_in_b = if (length(ha)) 100 * mean(m[probeID %in% ha]$p.b < 0.05 & sign(m[probeID %in% ha]$beta.b) == sign(m[probeID %in% ha]$beta.a)) else NA_real_,
      sign_concord_union = if (nrow(mu)) 100 * mean(sign(mu$beta.a) == sign(mu$beta.b)) else NA_real_,
      r_beta_union = if (nrow(mu) > 2) cor(mu$beta.a, mu$beta.b) else NA_real_,
      top1000_overlap = length(intersect(ta, tb)))
  }
  ## reproduction of the published table by the MEASURED arm
  of <- file.path(EWAS_TAB_DIR, paste0("EWAS_", orig_stem[[code]], ".csv"))
  if (file.exists(of)) {
    o <- fread(of, select = c("probeID", "beta", "p", "fdr")); m <- merge(r$MEASURED, o, by = "probeID", suffixes = c("", ".pub"))
    REP[[code]] <- data.table(code, r_beta = cor(m$beta, m$beta.pub), r_log10p = cor(-log10(m$p), -log10(m$p.pub)),
      hits_here = sum(is_hit(m)), hits_published = sum(m$fdr.pub < 0.05 & abs(m$beta.pub) > 0.01),
      hits_shared = sum(is_hit(m) & m$fdr.pub < 0.05 & abs(m$beta.pub) > 0.01))
  }
  cat("[done]", code, "\n")
}
S <- rbindlist(lapply(list.files(EW, "_SUMMARY.csv$", full.names = TRUE), fread))
fwrite(S, file.path(OUT, "compare_summary.csv"))
fwrite(rbindlist(P), file.path(OUT, "compare_pairwise.csv"))
fwrite(rbindlist(REP), file.path(OUT, "compare_reproduction.csv"))
fwrite(rbindlist(TOP), file.path(OUT, "compare_top_genes.csv"))
fwrite(rbindlist(HL), file.path(OUT, "compare_hits_long.csv.gz"))
fwrite(rbindlist(CM), file.path(OUT, "compare_cellmarker.csv"))
fwrite(rbindlist(KN), file.path(OUT, "compare_known_genes.csv"))
writeLines(known, file.path(OUT, "known_gene_panel.txt"))
cat("[ok] comparison written to", OUT, "\n")
