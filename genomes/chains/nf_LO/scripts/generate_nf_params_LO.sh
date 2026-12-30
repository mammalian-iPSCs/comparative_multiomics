#!/bin/bash

# Description: This script generates the parameters file to run the nf-core rna-seq pipeline
# Usage: generate_nf_params_LO.sh <output_directory> <genome_alias1> <genome_alias2> <distance_num> <lift_gtf> [nf_options]

# Check if the correct number of arguments is provided
source ~/.bashrc
unset PYTHONPATH
conda activate genomes
if [ "$#" -lt 2 ]; then
    echo "Usage: $0 <output_directory> <genome_alias1> <genome_alias2> <distance_num> <lift_gtf> [NF_OPTIONS_PARSED]"
    exit 1
fi


# Arguments
OUTPUT_DIRECTORY=$1
genome_alias1=$2
genome_alias2=$3
distance_num=$4
lift_gtf=$5
NF_OPTIONS_PARSED=${6:-""}

echo "the following additional paramters were provided $NF_OPTIONS_PARSED"

# Ensure the output directory exists
if [ ! -d "$OUTPUT_DIRECTORY" ]; then
    mkdir -p "$OUTPUT_DIRECTORY"
fi

# Redirect output and error to files
exec > >(tee -a "$OUTPUT_DIRECTORY/generate_params.out") 2> >(tee -a "$OUTPUT_DIRECTORY/generate_params.err" >&2)


# get refgenie assets
#GENOME_FASTA1=$(refgenie seek $genome_alias1/fasta)
#GENOME_FASTA2=$(refgenie seek $genome_alias2/fasta)

if [[ "$lift_gtf" == "true" ]]; then

    lift_annotation="$(refgenie seek $genome_alias1/gencode_gtf)"
    annotation_type="gtf"

fi

# get the mapping presets based on the distance in mya based on timetree
# https://www.timetree.org/
if [[ "$distance_num" =~ ^[a-zA-Z]+$ && "$distance_num" == "primate" ]]; then
    distance_label="primate"
elif [[ "$distance_num" =~ ^[[:digit:]]+$ ]]; then
    if (( distance_num < 10 )); then
        distance_label="near"
    elif (( distance_num <= 90 )); then
        distance_label="medium"
    else
        distance_label="far"
    fi
else
    echo "Error: distance_num is not a recognized value: $distance_num"
    exit 1
fi

# Check if NF_OPTIONS_PARSED is not empty and set the options accordingly
if [ -n "$NF_OPTIONS_PARSED" ]; then
    NF_OPTIONS_PARSED=",$NF_OPTIONS_PARSED"
fi

if [[ "$lift_gtf" == "true" ]]; then
    # Create the parameters JSON
    params=$(cat <<EOF
{   "distance": "$distance_label",
    "aligner": "lastz",
    "annotation": "$lift_annotation",
    "annotation_type": "$annotation_type",
    "liftover_algorithm": "liftover",
    "max_memory": "100.GB",
    "max_cpus":"32" $NF_OPTIONS_PARSED

}
EOF
)
else
    # Create the parameters JSON without annotation
    
params=$(cat <<EOF
{   "distance": "$distance_label",
    "aligner": "lastz",
    "max_memory": "100.GB",
    "max_cpus":"32" $NF_OPTIONS_PARSED
}
EOF
)

fi

echo "Parameters JSON: $params"

# Write the parameters to a JSON file
echo "$params" > $OUTPUT_DIRECTORY/nf_params.json