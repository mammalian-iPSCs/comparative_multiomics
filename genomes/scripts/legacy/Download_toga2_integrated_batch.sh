#!/bin/bash
# Submit one SLURM job per assembly for TOGA2 integrated GTF download + refgenie registration.
#
# Usage:
#   ./Download_toga2_integrated_batch.sh HLaciJub2,HLailMel2,HLaddNas1
#   ./Download_toga2_integrated_batch.sh            # processes ALL assemblies (careful!)

set -euo pipefail

ASSEMBLIES="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTDIR="$(dirname "$(dirname "$SCRIPT_DIR")")/toga2_integrated_downloads"
METADATA_FILE="$(dirname "$(dirname "$SCRIPT_DIR")")/genome_metadata.tsv"
TSV_FILE="$OUTDIR/assemblies_and_species.tsv"

mkdir -p "$OUTDIR" logs

if [[ -z "$ASSEMBLIES" ]]; then
    echo "WARNING: No assemblies specified — this will process ALL ~700+ species!"
    echo "Press Ctrl+C within 5s to cancel..."
    sleep 5
fi

# Download and normalize TSV once, then pass to each job via -t.
if [[ ! -f "$TSV_FILE" ]] || [[ ! -s "$TSV_FILE" ]]; then
    echo "Downloading assemblies_and_species.tsv ..."
    wget --no-check-certificate \
        "https://genome.senckenberg.de/download/TOGA2/assemblies_and_species.tsv" \
        -O "$TSV_FILE"
    tr '\r' '\n' < "$TSV_FILE" | tr -s '\n' > "${TSV_FILE}.tmp" && mv "${TSV_FILE}.tmp" "$TSV_FILE"
fi

# Submit one job per assembly so they can run in parallel
if [[ -n "$ASSEMBLIES" ]]; then
    IFS=',' read -ra ASSEMBLY_ARRAY <<< "$ASSEMBLIES"
    for asm in "${ASSEMBLY_ARRAY[@]}"; do
        sbatch --job-name="toga2_int_${asm}" \
               --output="logs/toga2_integrated_${asm}_%j.out" \
               --error="logs/toga2_integrated_${asm}_%j.err" \
               "$SCRIPT_DIR/Download_toga2_integrated_and_add_to_refgenie.sh" \
               -a "$asm" -o "$OUTDIR" -m "$METADATA_FILE" -t "$TSV_FILE"
        echo "Submitted job for $asm"
    done
else
    sbatch --job-name="toga2_integrated_all" \
           --output="logs/toga2_integrated_all_%j.out" \
           --error="logs/toga2_integrated_all_%j.err" \
           "$SCRIPT_DIR/Download_toga2_integrated_and_add_to_refgenie.sh" \
           -o "$OUTDIR" -m "$METADATA_FILE" -t "$TSV_FILE"
    echo "Submitted single job for all assemblies"
fi
