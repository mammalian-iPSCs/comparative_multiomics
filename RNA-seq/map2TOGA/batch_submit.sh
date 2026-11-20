#!/bin/bash

# Directory containing the generated genome_TOGA files
INPUT_DIR="/home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/"
cd "$INPUT_DIR" || { echo "Error: Cannot cd to $INPUT_DIR"; exit 1; }

FASTQ_INFO="/home/groups/compgen/lwange/Cryozoo_data/CGLZOO_RNA.rds"
NF_OPTIONS="skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/home/groups/compgen/lwange/Cryozoo_data/genomes/kraken/,remove_ribo_rna=true"

# Script to run for each file
SCRIPT_TO_RUN="/home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/run_rna-seq_pipeline.v2.TOGA.sh"
cd sample_lists
# Loop through all generated files (*_TOGA.txt)
for SAMPLES in *_Samples.txt; do
    # Extract genome_TOGA name (remove .txt extension)
    GENOME=${SAMPLES%"_Samples.txt"}

    # Debugging output
    echo "SAMPLES: '$SAMPLES'"
    echo "GENOME: '$GENOME'"
    echo "INPUT_DIR: '$INPUT_DIR'"
    echo "OUTPUT PATH: '$INPUT_DIR/$GENOME'"

    # Submit the script with the file as input
    sbatch -J setup_nexflow_run --partition genD "$SCRIPT_TO_RUN" "$SAMPLES" "$FASTQ_INFO" "$INPUT_DIR/$GENOME" "$GENOME" "$NF_OPTIONS"

    echo "Submitted job for: $GENOME (file: $SAMPLES)"
    echo "Full command was: sbatch \"$SCRIPT_TO_RUN\" \"$SAMPLES\" \"$FASTQ_INFO\" \"$INPUT_DIR/$GENOME\" \"$GENOME\" \"$NF_OPTIONS\""
done

