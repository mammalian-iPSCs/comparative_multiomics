#!/bin/bash

# Description: This script generates the parameters file to run the nf-core atac-seq pipeline
# Usage: generate_nf_core_params_toga2.sh <output_directory> <refgenie_alias:tag> <gtf_asset_name> [nf_options]
# GTF asset e.g. toga2_integrated_gtf (the GTF is taken from the refgenie asset directory)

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

alias="${REFGENIE_ALIAS%%:*}"
tag="${REFGENIE_ALIAS#*:}"

GENOME_FASTA=$(refgenie seek $alias/fasta:$tag)

echo "retrieving $GTF_NAME"
GENOME_GTF=$(echo "$(refgenie seek "$alias/$GTF_NAME")"/*.gtf*)
echo "$GENOME_GTF"

echo "Checking if the gtf and fasta match"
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

MITO_CONTIGS=$(comm -12 <(zcat -f $GENOME_GTF | grep "COX1" | awk '{print $1}' | sort -u) \
                        <(zcat -f $GENOME_GTF | grep "CYTB" | awk '{print $1}' | sort -u))

if [[ -n "$MITO_CONTIGS" ]]; then
    CONTIG_COUNT=$(echo "$MITO_CONTIGS" | wc -l)
    
    # Create pipe-separated list for mito_name
    MITO_NAME=$(echo "$MITO_CONTIGS" | tr '\n' '|' | sed 's/|$//')
    
    # Get first contig for ataqv
    MITO_NAME_ATAQV=$(echo "$MITO_CONTIGS" | head -n 1)
    
    if [[ $CONTIG_COUNT -gt 1 ]]; then
        echo "Warning: Mitochondrial genome fragmented across $CONTIG_COUNT contigs: $MITO_NAME"
    else
        echo "Mitochondrial chromosome identified: $MITO_NAME"
    fi
else
    echo "No common chromosome found for COX1 and CYTB"
fi

# Prepend comma to extra options so the JSON stays valid
if [ -n "$NF_OPTIONS_PARSED" ]; then
    NF_OPTIONS_PARSED=",$NF_OPTIONS_PARSED"
fi

#### Check these parameters
params=$(cat <<EOF
{
    "input": "$OUTPUT_DIRECTORY/pipeline_info.csv",
    "outdir": "$OUTPUT_DIRECTORY/map_2_${alias}",
    "multiqc_title": "map_2_${alias}",
    "fasta": "$GENOME_FASTA",
    "gtf": "$GENOME_GTF",
    "save_reference": true,
    "mito_name" : "$MITO_NAME", 
    "ataqv_mito_reference" : "$MITO_NAME_ATAQV",
    "read_length": 150$NF_OPTIONS_PARSED
}
EOF
)


# Write the parameters to a JSON file
echo "$params" > $OUTPUT_DIRECTORY/nf_core_params.json