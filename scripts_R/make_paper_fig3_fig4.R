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
fig3 <- (p_A1 + p_A2) / p_A3 +
  plot_layout(guides = "collect") + plot_annotation(tag_levels = "A") &
  theme(plot.tag = element_text(size = 24, face = "bold"))
ggsave(file.path(PAPER_FIG_DIR, "Figure3_asthma_status_domainA.png"),
       fig3, width = 18, height = 13, dpi = 300, bg = "white")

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

cat("[ok] Figure 3 and Figure 4 written to", PAPER_FIG_DIR, "\n")
