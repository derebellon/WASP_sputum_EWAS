#!/bin/bash
#SBATCH --job-name=wasp_cellenr
#SBATCH --array=1-24%8
#SBATCH --cpus-per-task=1
#SBATCH --mem=12G
#SBATCH --time=03:00:00
#SBATCH --output=experiments/cell_deconvolution/logs/04_enrich_%A_%a.log
# Run from the repository root.
source ~/miniconda3/etc/profile.d/conda.sh
conda activate R_env
Rscript experiments/cell_deconvolution/scripts/04_enrichment.R $SLURM_ARRAY_TASK_ID
