## =============================================================================
## Paper Figures 3 and 4 (revised): asthma-status volcanoes (Domain A) and the two
## severe-phenotype volcanoes (Domain D), rebuilt directly from the per-comparison
## EWAS result tables. The KEGG/GO enrichment panels have moved to the supplement,
## so Figure 3 now carries three volcano panels (A1, A2, A3) and Figure 4 two
## (C1 vs rest, C2 vs rest). Gene symbols are italicised; CpG identifiers stay
## upright. Panel titles are wrapped so they never clip, at a larger size.
##
## Run from the repository root (needs the full per-CpG result CSVs that step 04
## writes to EWAS_TAB_DIR):
##   Rscript scripts_R/make_paper_fig3_fig4.R
## =============================================================================
suppressPackageStartupMessages({
  library(dplyr); library(readr); library(ggplot2); library(ggrepel)
  library(patchwork); library(stringr)
})
source("scripts_R/00_config.R")

PAPER_FIG_DIR <- file.path(FIG_ROOT, "paper")
if (!dir.exists(PAPER_FIG_DIR)) dir.create(PAPER_FIG_DIR, recursive = TRUE)

TITLE_SIZE <- 20   # panel title size (Paul/David asked for larger, readable titles)
WRAP_WIDTH <- 38   # wrap long titles to avoid clipping

## Horizontal FDR line: -log10 of the largest nominal p among CpGs at or below the
## FDR target (NA when no CpG reaches it).
log10_line_for_fdr <- function(p, fdr, target) {
  ok <- which(fdr <= target & is.finite(p) & p > 0)
  if (!length(ok)) return(NA_real_)
  -log10(max(p[ok], na.rm = TRUE))
}

cols  <- c("Down GW"="#84D2F6","Down strong"="#6BAED6","Down medium"="#2C7FB8",
           "Not Sig"="#54494B","Up medium"="#B22222","Up strong"="#E6550D","Up GW"="#FF8C00")
sizes <- c("Down GW"=1.2,"Down strong"=1.0,"Down medium"=0.7,"Not Sig"=0.3,
           "Up medium"=0.7,"Up strong"=1.0,"Up GW"=1.2)

make_volcano <- function(csv, title, force_probes = character(0)) {
  res <- read_csv(csv, show_col_types = FALSE)
  res <- res %>% mutate(across(any_of(c("beta","p","log10p","fdr")), as.numeric)) %>%
    filter(is.finite(beta), is.finite(log10p), is.finite(fdr))
  t05 <- log10_line_for_fdr(res$p, res$fdr, 0.05)
  t10 <- log10_line_for_fdr(res$p, res$fdr, 0.10)
  t20 <- log10_line_for_fdr(res$p, res$fdr, 0.20)

  catg <- ifelse(abs(res$beta) > 0.01 & res$fdr < 0.05,
            ifelse(res$beta > 0, "Up GW", "Down GW"),
          ifelse(abs(res$beta) > 0.01 & res$fdr < 0.10,
            ifelse(res$beta > 0, "Up strong", "Down strong"),
          ifelse(abs(res$beta) > 0.01 & res$fdr < 0.20,
            ifelse(res$beta > 0, "Up medium", "Down medium"), "Not Sig")))
  res$category <- factor(catg, levels = c("Down GW","Down strong","Down medium",
                                          "Not Sig","Up medium","Up strong","Up GW"))
  res$label_txt <- ifelse(!is.na(res$gene) & res$gene != "", res$gene, res$probeID)

  p <- ggplot(res, aes(x = beta, y = log10p, color = category)) +
    geom_point(aes(size = category), alpha = 0.85, show.legend = TRUE) +  # TRUE keeps keys for absent levels so patchwork can collect one legend
    { if (is.finite(t20)) geom_hline(yintercept = t20, colour = "red", linetype = "dotted", linewidth = 0.8) } +
    { if (is.finite(t10)) geom_hline(yintercept = t10, colour = "red", linetype = "dashed", linewidth = 0.8) } +
    { if (is.finite(t05)) geom_hline(yintercept = t05, colour = "#B22222", linetype = "dashed", linewidth = 1.2) } +
    geom_vline(xintercept = c(-0.01, 0.01), linetype = "dotted", color = "black", linewidth = 0.8) +
    scale_color_manual(values = cols, drop = FALSE, name = "Significance\n(|Beta|>0.01)") +
    scale_size_manual(values = sizes, drop = FALSE, guide = "none") +
    ## headroom above the most significant CpGs so their labels are never clipped
    scale_y_continuous(expand = expansion(mult = c(0.02, 0.12))) +
    guides(color = guide_legend(override.aes = list(size = 4))) +
    theme_classic(base_size = 16) +
    ylab(expression(bold(-log[10](p-value)))) +
    xlab(expression(bold("Effect size (" * beta * ")"))) +
    ggtitle(str_wrap(title, WRAP_WIDTH)) +
    theme(plot.title   = element_text(hjust = 0.5, size = TITLE_SIZE, face = "bold"),
          axis.title   = element_text(size = 16, face = "bold"),
          axis.text    = element_text(size = 13, color = "black"),
          legend.title = element_text(size = 14, face = "bold"),
          legend.text  = element_text(size = 13))

  ## Hybrid labels. The top-8 per direction by (FDR, effect size) correspond to
  ## the top loci listed in Table S3. In addition, `force_probes` (a named vector
  ## probeID -> display label) force-labels a curated set of CpGs even when they
  ## fall below the top-8: here, genes that are pathophysiologically relevant to
  ## asthma and/or concordant with previously published asthma EWAS (Table 3).
  ## Labelling by probeID avoids annotation gaps in the EWAS gene column (e.g.
  ## RNASE2 at cg18368116 is left unannotated there but is a genuine C1 DMP).
  lab <- bind_rows(
    res %>% filter(category != "Not Sig", beta >  0.01) %>% arrange(fdr, desc(abs(beta))) %>% slice_head(n = 8),
    res %>% filter(category != "Not Sig", beta < -0.01) %>% arrange(fdr, desc(abs(beta))) %>% slice_head(n = 8))
  if (length(force_probes)) {
    fp <- res %>% filter(probeID %in% names(force_probes))
    if (nrow(fp)) {
      fp$label_txt <- unname(force_probes[fp$probeID])
      lab <- bind_rows(fp, lab) %>% distinct(probeID, .keep_all = TRUE)  # forced labels take precedence
    }
  }
  if (nrow(lab)) {
    ## One repel layer so gene and CpG labels repel each other. Gene symbols
    ## (anything that is not a CpG identifier) are italic; CpG ids stay upright.
    lab$face <- ifelse(grepl("^cg[0-9]", lab$label_txt), "bold", "bold.italic")
    p <- p + geom_label_repel(data = lab,
                              aes(x = beta, y = log10p, label = label_txt, fontface = face),
                              size = 4.6, label.size = 0.3, box.padding = 0.5, point.padding = 0.5,
                              force = 3, max.overlaps = Inf, min.segment.length = 0,
                              segment.alpha = 0.7, seed = 42, show.legend = FALSE)
  }
  p
}

f <- function(stem) file.path(EWAS_TAB_DIR, stem)

## ---- Figure 3: Domain A (A1, A2, A3) ----------------------------------------
p_A1 <- make_volcano(f("EWAS_A1_asthma_GLOBAL_vs_CONTROLS.csv"),            "Asthma versus non-asthmatic controls")
p_A2 <- make_volcano(f("EWAS_A2_asthma_ATOPIC_vs_Control_Atopic.csv"),     "Atopic asthma versus atopic controls")
p_A3 <- make_volcano(f("EWAS_A3_asthma_NONATOPIC_vs_Control_NonAtopic.csv"),"Non-atopic asthma versus non-atopic controls")
## Figure 3 layout: panel A (global asthma, the informative one) large on top,
## the two near-null atopy-stratified panels (B, C) small underneath.
fig3 <- p_A1 / (p_A2 + p_A3) +
  plot_layout(guides = "collect", heights = c(1.9, 1)) + plot_annotation(tag_levels = "A") &
  theme(plot.tag = element_text(size = 24, face = "bold"))
ggsave(file.path(PAPER_FIG_DIR, "Figure3_asthma_status_domainA.png"),
       fig3, width = 15, height = 13, dpi = 300, bg = "white")

## ---- Figure 4: Domain D (C1 vs rest, C2 vs rest) ----------------------------
## C1: force-label the eosinophil-granule / asthma loci concordant with the Reese
## childhood-asthma meta-analysis (Table 3); marked with an asterisk.
C1_FORCE <- c(cg02970679 = "EPX*", cg15700636 = "PRG2*", cg18368116 = "RNASE2*",
              cg14084609 = "EVL*", cg13054523 = "METRNL*")
## C2 had no concordance with published EWAS; force-label the pathophysiologically
## relevant, large-effect loci highlighted in the text (no asterisk).
C2_FORCE <- c(cg16434774 = "PDE4B", cg08571639 = "LRRFIP1")
p_C1 <- make_volcano(f("EWAS_A9_phenotype_signature_C1_vs_rest.csv"),  "Severe atopic asthma (C1) versus all other participants", force_probes = C1_FORCE)
p_C2 <- make_volcano(f("EWAS_A10_phenotype_signature_C2_vs_rest.csv"), "Severe non-atopic asthma (C2) versus all other participants", force_probes = C2_FORCE)
fig4 <- (p_C1 + p_C2) +
  plot_layout(guides = "collect") +
  plot_annotation(tag_levels = "A",
                  caption = "Gene symbols in italics. *CpG concordant with previously reported childhood asthma EWAS (Table 3).") &
  theme(plot.tag = element_text(size = 24, face = "bold"),
        plot.caption = element_text(size = 12, hjust = 0))
ggsave(file.path(PAPER_FIG_DIR, "Figure4_severe_asthma_phenotypes.png"),
       fig4, width = 18, height = 7.5, dpi = 300, bg = "white")

## ---- Supplementary volcano figures (same make_volcano style as Fig 3/4) -----
## S3 atopy (B5/B6/B7 = A4/A5/A6), S4 severity (A7/A8), S5 one-vs-rest C3/C4/C5
## (A11/A12/A13), S10 C6 vs rest (A14). No forced/asterisk labels here. Panels
## skip gracefully if a result file is missing. S6 (sputum inflammatory
## phenotypes) lives in the complementary cell-unadjusted arm; render it with the
## same make_volcano() from its own per-CpG files (see the HPC task note).
make_supp <- function(outfile, specs, layout, width, height) {
  ps <- lapply(specs, function(s) {
    path <- if (!is.null(s$dir)) file.path(s$dir, s$csv) else f(s$csv)
    if (!file.exists(path)) { cat("[skip]", s$csv, "not found\n"); return(NULL) }
    make_volcano(path, s$title)
  })
  ps <- Filter(Negate(is.null), ps)
  if (!length(ps)) { cat("[skip]", outfile, "- no panels available\n"); return(invisible(NULL)) }
  g <- if (layout == "single") ps[[1]]
       else if (layout == "row2" && length(ps) >= 2) ps[[1]] + ps[[2]]
       else if (layout == "row3" && length(ps) >= 3) (ps[[1]] + ps[[2]]) / ps[[3]]
       else if (layout == "grid4" && length(ps) >= 4) (ps[[1]] + ps[[2]]) / (ps[[3]] + ps[[4]])
       else Reduce(`+`, ps)
  ## panel letters only for multi-panel figures (a single panel needs no "A")
  g <- if (length(ps) > 1) g + plot_layout(guides = "collect") + plot_annotation(tag_levels = "A") &
         theme(plot.tag = element_text(size = 24, face = "bold")) else g
  ggsave(file.path(PAPER_FIG_DIR, outfile), g, width = width, height = height, dpi = 300, bg = "white")
  cat("[ok]", outfile, "\n")
}

make_supp("FigureS3_atopy.png", list(
  list(csv = "EWAS_A4_atopy_CONTROLS_C6_vs_C4.csv", title = "Atopy among non-asthmatic participants (C6 vs C4)"),
  list(csv = "EWAS_A5_atopy_IN_ASTHMA.csv",         title = "Atopy within asthma"),
  list(csv = "EWAS_A6_atopy_GLOBAL.csv",            title = "Atopy overall")), "row3", 18, 13)

make_supp("FigureS4_severity.png", list(
  list(csv = "EWAS_A7_severity_INDEPENDENT.csv",     title = "Severe or uncontrolled versus mild or well-controlled asthma"),
  list(csv = "EWAS_A8_severity_ATOPIC_C1_vs_C3.csv", title = "Severe versus mild atopic asthma")), "row2", 18, 7.5)

make_supp("FigureS5_phenotype.png", list(
  list(csv = "EWAS_A11_phenotype_signature_C3_vs_rest.csv", title = "Mild atopic asthma (C3) versus all other participants"),
  list(csv = "EWAS_A12_phenotype_signature_C4_vs_rest.csv", title = "Non-atopic controls (C4) versus all other participants"),
  list(csv = "EWAS_A13_phenotype_signature_C5_vs_rest.csv", title = "Mild non-atopic asthma (C5) versus all other participants")), "row3", 18, 13)

make_supp("FigureS10_C6.png", list(
  list(csv = "EWAS_A14_phenotype_signature_C6_vs_rest.csv", title = "Atopic controls (C6) versus all other participants")), "single", 10, 8)


## S6: sputum inflammatory phenotypes, one versus rest (no cell adjustment, step 08).
SENS_DIR <- Sys.getenv("SENS_TAB_DIR", unset = file.path(RESULTS_ROOT, "06_sensitivity_inflammatory"))
make_supp("FigureS6_inflammatory.png", list(
  list(dir = SENS_DIR, csv = "EWAS_SENSITIVITY_Sputum_Eosinophilic_vs_Rest.csv",        title = "Eosinophilic sputum versus all other participants"),
  list(dir = SENS_DIR, csv = "EWAS_SENSITIVITY_Sputum_Neutrophilic_vs_Rest.csv",        title = "Neutrophilic sputum versus all other participants"),
  list(dir = SENS_DIR, csv = "EWAS_SENSITIVITY_Sputum_Mixed granulocytic_vs_Rest.csv",  title = "Mixed granulocytic sputum versus all other participants"),
  list(dir = SENS_DIR, csv = "EWAS_SENSITIVITY_Sputum_Paucigranulocytic_vs_Rest.csv",   title = "Paucigranulocytic sputum versus all other participants")), "grid4", 18, 13)

cat("[ok] Figures 3, 4 and supplementary volcanoes (S3, S4, S5, S6, S10) written to", PAPER_FIG_DIR, "\n")
