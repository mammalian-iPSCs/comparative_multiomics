#!/bin/bash

# Description: This script generates the parameters file to run the nf-core rna-seq pipeline
# Usage: generate_nf_core_params.sh <output_directory> <refgenie_alias> <gtf_name> [nf_options]

# Check if the correct number of arguments is provided
source ~/.bashrc
conda activate basicQC
unset PYTHONPATH
if ! command -v refgenie >/dev/null 2>&1; then
    echo "ERROR: refgenie not found on $(hostname) (conda env basicQC not activated)" >&2
    exit 1
fi
if [ "$#" -lt 3 ]; then
    echo "Usage: $0 <OUTPUT_DIRECTORY> <REFGENIE_ALIAS> <GTF_NAME> [NF_OPTIONS_PARSED]"
    exit 1
fi

# Arguments
OUTPUT_DIRECTORY=$1
REFGENIE_ALIAS=$2
GTF_NAME=$3
NF_OPTIONS_PARSED=${4:-""}

# Split using colon as delimiter
alias="${REFGENIE_ALIAS%%:*}"
tag="${REFGENIE_ALIAS#*:}"

echo "$alias"
echo "$tag"
# get refgenie assets
GENOME_FASTA=$(refgenie seek $alias/fasta:$tag)

echo "retrieving $GTF_NAME"
GENOME_GTF=$(echo "$(refgenie seek "$alias/$GTF_NAME")"/*.gtf*)
echo "$GENOME_GTF"

echo "checking if the gtf and fasta match"
# run inside the output folder: the check writes <genome>.*_chroms*.txt into the working directory
gtf_choice=$(cd "$OUTPUT_DIRECTORY" && bash /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/scripts/check_fasta_gtf_match.sh "$GENOME_FASTA" "$GENOME_GTF")

if [ "$gtf_choice" == "gtf1" ]; then
  echo "Proceeding with $GENOME_GTF"
elif [ "$gtf_choice" == "gtf2" ]; then
  echo "Proceeding with modified GTF"
  MODIFIED_GTF="$OUTPUT_DIRECTORY/${alias}_modified.gtf.gz"
  zcat -f "$GENOME_GTF" | sed -E 's/^(\S+)/\1.1/' | gzip > "$MODIFIED_GTF"
  GENOME_GTF="$MODIFIED_GTF"
else
  echo "Error: No match between fasta and gtf file found!"
  exit 1
fi

ADDITIONAL_FASTA=$(refgenie seek ercc/fasta) # hardcoded for now, if other sequences need to be added in the future adapt this

# Genomes with very many scaffolds need too much memory to build the STAR index: drop short
# contigs without annotation (only above MAX_CONTIGS contigs, see filter_small_contigs.sh).
# A filtered FASTA does not match the refgenie star_index asset, so that is not used then.
FASTA_FILTERED=0
FILTERED_FASTA=$(bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/filter_small_contigs.sh" "$GENOME_FASTA" "$GENOME_GTF" "$OUTPUT_DIRECTORY" "$alias") || { echo "Error: contig filtering failed"; exit 1; }
if [ "$FILTERED_FASTA" != "$GENOME_FASTA" ]; then
    echo "Using filtered FASTA $FILTERED_FASTA"
    GENOME_FASTA="$FILTERED_FASTA"
    FASTA_FILTERED=1
fi


# Check if NF_OPTIONS_PARSED is not empty and set the options accordingly
if [ -n "$NF_OPTIONS_PARSED" ]; then
    NF_OPTIONS_PARSED=",$NF_OPTIONS_PARSED"
fi

if [ "$FASTA_FILTERED" -eq 0 ] && refgenie seek $alias/star_index:$tag; then
    # If the gencode_gtf asset exists, use it
    STAR_INDEX="$(refgenie seek $alias/star_index:$tag)"
    params=$(cat <<EOF
{
    "input": "$OUTPUT_DIRECTORY/pipeline_info.csv",
    "outdir": "$OUTPUT_DIRECTORY/map_2_${alias}",
    "multiqc_title": "map_2_${alias}",
    "fasta": "$GENOME_FASTA",
    "gtf": "$GENOME_GTF",
    "star_index":"$STAR_INDEX",
    "additional_fasta":"$ADDITIONAL_FASTA",
    "save_reference": true,
    "gencode": false $NF_OPTIONS_PARSED
}
EOF
)
else
    
params=$(cat <<EOF
{
    "input": "$OUTPUT_DIRECTORY/pipeline_info.csv",
    "outdir": "$OUTPUT_DIRECTORY/map_2_${alias}",
    "multiqc_title": "map_2_${alias}",
    "fasta": "$GENOME_FASTA",
    "gtf": "$GENOME_GTF",
    "save_reference": true,
    "additional_fasta":"$ADDITIONAL_FASTA",
    "gencode": false $NF_OPTIONS_PARSED
}
EOF
)

fi


# Write the parameters to a JSON file
echo "$params" > $OUTPUT_DIRECTORY/nf_core_params.json