#!/bin/bash

# Check if the correct number of arguments is provided
if [ "$#" -lt 5 ]; then
    echo "Usage: $0 <selected_samples_file> <full_info_rds_file> <output_directory> <refgenie_alias> <gtf_name> [nf_options]"
    exit 1
fi

# Arguments
SELECTED_SAMPLES_FILE=$1
FULL_INFO_RDS_FILE=$2
OUTPUT_DIRECTORY=$3
REFGENIE_ALIAS=$4
GTF=$5
NF_OPTIONS=${6:-}


# Check if REFGENIE_ALIAS contains a colon
if [[ "$REFGENIE_ALIAS" == *:* ]]; then
  alias="${REFGENIE_ALIAS%%:*}"
  tag="${REFGENIE_ALIAS#*:}"
else
  alias="$REFGENIE_ALIAS"
  tag="default"
fi

# If mode is empty, set to "default"
if [ -z "$tag" ]; then
  tag="default"
fi

echo "Refgenie_alias: $REFGENIE_ALIAS"
echo "Alias: $alias"
echo "Tag: $tag"
echo "gtf asset: $GTF"


# Create the output directory if it doesn't exist
mkdir -p "$OUTPUT_DIRECTORY"

# Create a temp file for the Slurm script
JOB_SCRIPT="$OUTPUT_DIRECTORY/run_atac-seq_pipeline_${alias}.sh"

# Write the Slurm script to the file
cat <<EOF > "$JOB_SCRIPT"
#!/bin/bash
#SBATCH -n 1
#SBATCH -N 1
#SBATCH -c 1
#SBATCH -J $alias.ATAC
#SBATCH -e /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/ATAC/map2Toga2/logs/${alias}.%J.err
#SBATCH -o /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/ATAC/map2Toga2/logs/${alias}.%J.out
#SBATCH --mem=10G
#SBATCH --partition "research_long"

# Description: This script runs the nf-core ATAC-seq pipeline for a selected set of samples.
# Read the first command line argument into a variable named resume
resume=\$1
echo "Node: \$(hostname)"

# Check if resume is empty
if [ -z "\$resume" ]; then
    echo "Resume argument is empty. Generating sample info and parameter files"

    mkdir -p $OUTPUT_DIRECTORY

    # Parse NF_OPTIONS into an array
    IFS=',' read -r -a NF_OPTIONS_ARRAY <<< "$NF_OPTIONS"
    NF_OPTIONS_PARSED=""

    # Iterate over the array and construct the options string
    for option in "\${NF_OPTIONS_ARRAY[@]}"; do
        key=\$(echo \$option | cut -d'=' -f1)
        value=\$(echo \$option | cut -d'=' -f2)
        if [[ "\$value" == "true" || "\$value" == "false" ]]; then
            NF_OPTIONS_PARSED+="\"\$key\":\$value,"
        else
            NF_OPTIONS_PARSED+="\"\$key\":\"\$value\","
        fi
    done

    # Convert the options string to a valid JSON object
    NF_OPTIONS_PARSED=\$(echo "\$NF_OPTIONS_PARSED" | sed 's/,$//')
    echo \$NF_OPTIONS_PARSED

    # remove files from earlier attempts so a failed step cannot go unnoticed
    rm -f $OUTPUT_DIRECTORY/pipeline_info.csv $OUTPUT_DIRECTORY/nf_core_params.json

    # Step 1: Generate the nf-core sample info
    module load R
    echo "Generating nf-core sample info..."
    Rscript /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/ATAC/scripts/generate_sample_info.R $SELECTED_SAMPLES_FILE $FULL_INFO_RDS_FILE $OUTPUT_DIRECTORY

    # Step 2: Generate the nf-core params file
    echo "Generating nf-core params file..."
    bash /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/ATAC/scripts/generate_nf_core_params_toga2.sh $OUTPUT_DIRECTORY $alias:$tag $GTF \$NF_OPTIONS_PARSED

    for f in $OUTPUT_DIRECTORY/pipeline_info.csv $OUTPUT_DIRECTORY/nf_core_params.json; do
        [ -s "\$f" ] || { echo "ERROR: \$f was not created, stopping" >&2; exit 1; }
    done
else
    echo "Resume argument is not empty. Resuming nf-core ATAC-seq pipeline..."
fi
# Step 3: Run the nf-core ATAC-seq pipeline
echo "Running nf-core ATAC-seq pipeline..."
module load Java/21.0.8
command -v nextflow >/dev/null 2>&1 || { echo "ERROR: nextflow not found on \$(hostname)" >&2; exit 1; }
cd $OUTPUT_DIRECTORY
# nf-core/atacseq 2.1.2 config is not valid for the strict config parser in Nextflow >=26; pin an older release
export NXF_VER=24.10.5
nextflow run nf-core/atacseq -r 2.1.2 -profile singularity -params-file $OUTPUT_DIRECTORY/nf_core_params.json -c /scratch_isilon/groups/compgen/lwange/singularity/atacseq/cnag2.config -resume --outdir $OUTPUT_DIRECTORY/map_2_${alias} -name "${alias,,}_atac_\$(date +%Y%m%d_%H%M%S)"
EOF

# Submit the job
sbatch "$JOB_SCRIPT" 

