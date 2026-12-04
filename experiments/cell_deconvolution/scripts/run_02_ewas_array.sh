#!/bin/bash
#SBATCH --job-name=wasp_cellEWAS
#SBATCH --array=1-42%8
#SBATCH --cpus-per-task=4
#SBATCH --mem=32G
#SBATCH --time=03:00:00
#SBATCH --output=experiments/cell_deconvolution/logs/02_ewas_%A_%a.log
# Run from the repository root, after 01_deconvolution:
#   sbatch experiments/cell_deconvolution/scripts/run_02_ewas_array.sh
source ~/miniconda3/etc/profile.d/conda.sh
conda activate R_env
export OMP_NUM_THREADS=1 MKL_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1
Rscript experiments/cell_deconvolution/scripts/02_ewas_cell_adjustment.R $SLURM_ARRAY_TASK_ID
