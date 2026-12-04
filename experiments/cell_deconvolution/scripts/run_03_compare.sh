#!/bin/bash
#SBATCH --job-name=wasp_cellcmp
#SBATCH --cpus-per-task=4
#SBATCH --mem=48G
#SBATCH --time=04:00:00
#SBATCH --output=experiments/cell_deconvolution/logs/03_compare_%j.log
# Run from the repository root after the 42-task array has finished.
source ~/miniconda3/etc/profile.d/conda.sh
conda activate R_env
Rscript experiments/cell_deconvolution/scripts/03_compare_arms.R
