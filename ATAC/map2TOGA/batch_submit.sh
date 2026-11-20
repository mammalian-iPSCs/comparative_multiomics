#!/bin/bash

# Directory containing the generated genome_TOGA files
INPUT_DIR="/home/groups/compgen/lwange/Cryozoo_data/ATAC/map2TOGA/"
cd "$INPUT_DIR" || { echo "Error: Cannot cd to $INPUT_DIR"; exit 1; }

FASTQ_INFO="/home/groups/compgen/lwange/Cryozoo_data/sample_info/CGLZOO_ATAC.rds"
NF_OPTIONS="skip_plot_fingerprint=true,skip_plot_profile=true,keep_mito:true"
TAG="default"

# Script to run for each file
SCRIPT_TO_RUN="/home/groups/compgen/lwange/Cryozoo_data/ATAC/map2TOGA/run_atac-seq_pipeline.v1.toga.sh"
cd sample_lists
# Loop through all generated files (*_TOGA.txt)
for SAMPLES in *_Samples1.txt; do
    # Extract genome_TOGA name (remove .txt extension)
    GENOME=${SAMPLES%"_Samples1.txt"}

    # Debugging output
    echo "SAMPLES: '$SAMPLES'"
    echo "GENOME: '$GENOME'"
    echo "INPUT_DIR: '$INPUT_DIR'"
    echo "OUTPUT PATH: '$INPUT_DIR/$GENOME'"
    # Submit the script with the file as input
    sbatch "$SCRIPT_TO_RUN" "$SAMPLES" "$FASTQ_INFO" "$INPUT_DIR/$GENOME" "$GENOME:$TAG" "$NF_OPTIONS"
    # "Usage: $0 <selected_samples_file> <full_info_rds_file> <output_directory> <refgenie_alias> [nf_options]"

    echo "Submitted job for: $GENOME:$TAG (file: $SAMPLES)"
    echo "Full command was: sbatch \"$SCRIPT_TO_RUN\" \"$SAMPLES\" \"$FASTQ_INFO\" \"$INPUT_DIR/$GENOME\" \"$GENOME:$TAG\" \"$NF_OPTIONS\""
done

