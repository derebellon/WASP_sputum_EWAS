## =============================================================================
## Complementary experiment 2: KEGG / GO enrichment per arm, same rule as the
## published step 06 (top 200 CpGs by FDR among |beta| > 0.01, missMethyl).
## KEGG uses gsameth on a local KEGG snapshot (compute nodes have no internet).
## Array tasks: 1-6 = KEGG for one arm x all 14 contrasts;
##              7-24 = GO for one arm x one key contrast (A1, A9, A10); GO is slow (~20 min).
## =============================================================================
suppressPackageStartupMessages({ library(missMethyl); library(data.table) })
task <- as.integer(commandArgs(trailingOnly = TRUE)[1])
EXP <- "experiments/cell_deconvolution"; EW <- file.path(EXP, "results", "ewas")
ENR <- file.path(EXP, "results", "compare", "enrichment"); dir.create(ENR, recursive = TRUE, showWarnings = FALSE)
arms <- c("MEASURED", "PREDICTED", "NONE", "MEASURED_SVA", "PREDICTED_SVA", "NONE_SVA")
KEGG <- readRDS(file.path(EXP, "results", "kegg_hsa_snapshot.rds"))
if (task <= 6) { jobs <- expand.grid(arm = arms[task], code = paste0("A", 1:14), coll = "KEGG", stringsAsFactors = FALSE)
} else { g <- expand.grid(code = c("A1", "A9", "A10"), arm = arms, stringsAsFactors = FALSE)[task - 6, ]
  jobs <- data.frame(arm = g$arm, code = g$code, coll = "GO") }
for (i in seq_len(nrow(jobs))) {
  a <- jobs$arm[i]; code <- jobs$code[i]; coll <- jobs$coll[i]
  x <- fread(file.path(EW, paste0(a, "_", code, ".csv.gz")), select = c("probeID", "beta", "fdr"))
  cand <- x[abs(beta) > 0.01][order(fdr, -abs(beta))]$probeID[1:200]
  e <- tryCatch({
    if (coll == "KEGG") {
      g <- as.data.frame(gsameth(sig.cpg = cand, all.cpg = x$probeID, collection = KEGG$sets,
                                 array.type = "EPIC", sig.genes = TRUE))
      g$Description <- KEGG$names[rownames(g), "Description"]; g[order(g$P.DE), ]
    } else topGSA(gometh(sig.cpg = cand, all.cpg = x$probeID, collection = "GO",
                         array.type = "EPIC", sig.genes = TRUE), number = Inf)
  }, error = function(e) { cat("[warn]", a, code, coll, conditionMessage(e), "\n"); NULL })
  if (!is.null(e)) { e$term_id <- rownames(e); fwrite(e, file.path(ENR, sprintf("enrich_%s_%s_%s.csv", a, code, coll))) }
  cat("[ok]", a, code, coll, "\n")
}
