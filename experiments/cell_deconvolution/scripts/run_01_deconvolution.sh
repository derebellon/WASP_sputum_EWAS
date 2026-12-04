#!/bin/bash
#SBATCH --job-name=wasp_decon
#SBATCH --cpus-per-task=2
#SBATCH --mem=32G
#SBATCH --time=02:00:00
#SBATCH --output=experiments/cell_deconvolution/logs/01_decon_%j.log
# Run from the repository root: sbatch experiments/cell_deconvolution/scripts/run_01_deconvolution.sh
source ~/miniconda3/etc/profile.d/conda.sh
conda activate R_env
Rscript experiments/cell_deconvolution/scripts/01_deconvolution.R
