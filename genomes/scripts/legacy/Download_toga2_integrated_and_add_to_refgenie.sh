#!/usr/bin/env bash
#SBATCH --job-name=toga2_integrated_refgenie
#SBATCH --output=logs/toga2_integrated_%j.out
#SBATCH --error=logs/toga2_integrated_%j.err
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --partition=research,all

set -euo pipefail

#########################
# User-configurable paths — edit these for your environment
#########################
CONDA_ENV_PATH="/home/groups/compgen/lwange/.conda/envs/genomes/bin"
UCSC_BIN_PATH="/home/groups/compgen/lwange/ucsc-bin-env/bin"
export PATH="${CONDA_ENV_PATH}:${UCSC_BIN_PATH}:$PATH"

#########################
# Load cluster modules if available
#########################
if command -v module &>/dev/null; then
    module load Java 2>/dev/null || true
fi

#########################
# Usage
#########################
usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Download TOGA2 integrated GTF annotations and add them as toga2_integrated_gtf assets
to existing refgenie genomes. The integrated annotation combines predictions from
multiple reference species (unlike toga2_gtf which uses a single reference).

Requires the genome (fasta) to already be registered in refgenie under Species_name_TOGA.
Run Download_toga2_and_add_to_refgenie.sh first if it is not.

Options:
  -a ASSEMBLIES   Comma-separated list of assembly names (e.g. HLaciJub2,HLailMel2)
                  If not provided, all assemblies in the TSV are processed.
  -t TSV_FILE     Path to assemblies_and_species.tsv (default: download from TOGA2 server)
  -c CLASS        Taxonomic class: Mammalia, Aves, CEC (default: Mammalia)
  -v VERSION      Integration version (default: v1)
  -o OUTDIR       Output directory for downloaded files (default: \$PWD/toga2_integrated_downloads)
  -m METADATA     Path to genome_metadata.tsv (default: \$PWD/genome_metadata.tsv)
  -h              Show this help message

Set CONDA_ENV_PATH at the top of this script for your environment.

Prerequisites:
  - refgenie in PATH (via CONDA_ENV_PATH)
  - wget available
EOF
    exit 0
}

#########################
# Defaults
#########################
SELECT_ASSEMBLIES=""
TSV_FILE=""
TAXON_CLASS="Mammalia"
VERSION="v1"
OUTDIR="$PWD/toga2_integrated_downloads"
METADATA_FILE="$PWD/genome_metadata.tsv"

#########################
# Parse arguments
#########################
while getopts "a:t:c:v:o:m:h" opt; do
    case $opt in
        a) SELECT_ASSEMBLIES="$OPTARG" ;;
        t) TSV_FILE="$OPTARG" ;;
        c) TAXON_CLASS="$OPTARG" ;;
        v) VERSION="$OPTARG" ;;
        o) OUTDIR="$OPTARG" ;;
        m) METADATA_FILE="$OPTARG" ;;
        h) usage ;;
        *) usage ;;
    esac
done

#########################
# URLs
#########################
BASE_URL="https://genome.senckenberg.de/download/TOGA2/TOGA2integration/${VERSION}/${TAXON_CLASS}"
TSV_URL="https://genome.senckenberg.de/download/TOGA2/assemblies_and_species.tsv"

GTF_DIR="$OUTDIR/annotations"
mkdir -p "$GTF_DIR" logs

#########################
# Metadata tracking
#########################
METADATA_HEADER="refgenie_alias\tassembly_name\tspecies\tcommon_name\taccession\ttaxonomy_id\tlineage\tgenome_source\tannotation_source\tannotation_reference\tdate_added"

if [[ ! -f "$METADATA_FILE" ]]; then
    echo -e "$METADATA_HEADER" > "$METADATA_FILE"
    echo "[metadata] Created $METADATA_FILE"
fi

record_metadata() {
    local refgenie_alias="$1" assembly_name="$2" species="$3" common_name="$4" accession="$5"
    local taxonomy_id="$6" lineage="$7" genome_source="$8"
    local annotation_source="$9" annotation_ref="${10}"

    # Metadata is keyed by refgenie_alias; if the genome row already exists from
    # a previous toga2_gtf run, skip rather than overwrite the genome_source field.
    if grep -qP "^${refgenie_alias}\t" "$METADATA_FILE" 2>/dev/null; then
        echo "[metadata] $refgenie_alias already in metadata — skipping (integrated GTF noted in annotation_source field only if this is a fresh entry)."
        return
    fi

    local date_added
    date_added=$(date +%Y-%m-%d)

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$refgenie_alias" "$assembly_name" "$species" "$common_name" "$accession" \
        "$taxonomy_id" "$lineage" "$genome_source" "$annotation_source" \
        "$annotation_ref" "$date_added" >> "$METADATA_FILE"

    echo "[metadata] Recorded $refgenie_alias in $METADATA_FILE"
}

#########################
# Check prerequisites
#########################
for cmd in wget refgenie; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "ERROR: $cmd not found in PATH."
        echo "       Set CONDA_ENV_PATH at the top of this script to your conda env."
        exit 1
    fi
done

#########################
# Download or use provided TSV
#########################
if [[ -z "$TSV_FILE" ]]; then
    TSV_FILE="$OUTDIR/assemblies_and_species.tsv"
    if [[ ! -f "$TSV_FILE" ]] || [[ ! -s "$TSV_FILE" ]]; then
        echo "Downloading assemblies_and_species.tsv from TOGA2 ..."
        wget --no-check-certificate "$TSV_URL" -O "$TSV_FILE"
    fi
fi

if [[ ! -f "$TSV_FILE" ]] || [[ ! -s "$TSV_FILE" ]]; then
    echo "ERROR: TSV file not found or empty: $TSV_FILE"
    exit 1
fi

LOCAL_TSV=$(mktemp /tmp/toga2_tsv.XXXXXX)
tr '\r' '\n' < "$TSV_FILE" | tr -s '\n' > "$LOCAL_TSV"
trap 'rm -f "$LOCAL_TSV"' EXIT

#########################
# Process TSV
#########################
PROCESSED=0
SKIPPED=0
FAILED=0
MATCHED_ASSEMBLIES=""

while IFS=$'\t' read -r dir_name species common_name _rest; do
    [[ "$dir_name" == "Directory Name" ]] && continue

    assembly_name=$(echo "$dir_name" | awk -F'__' '{print $3}')
    accession=$(echo "$dir_name"     | awk -F'__' '{print $4}')
    [[ -z "$assembly_name" ]] && continue

    if [[ -n "$SELECT_ASSEMBLIES" ]]; then
        if ! echo ",$SELECT_ASSEMBLIES," | grep -qF ",$assembly_name,"; then
            continue
        fi
        MATCHED_ASSEMBLIES="${MATCHED_ASSEMBLIES},${assembly_name}"
    fi

    refgenie_name=$(echo "$species" | tr ' ' '_')_TOGA

    echo ""
    echo "========================================"
    echo "Processing: $assembly_name ($species - $common_name)"
    echo "  Refgenie name: $refgenie_name"
    echo "  Directory: $dir_name"
    echo "========================================"

    #########################
    # 1. Require existing fasta in refgenie
    #########################
    if ! refgenie list -g "$refgenie_name" 2>/dev/null | grep -q "fasta"; then
        echo "[skip] $refgenie_name — no fasta in refgenie."
        echo "       Run Download_toga2_and_add_to_refgenie.sh first to register the genome."
        ((SKIPPED++)) || true
        continue
    fi

    #########################
    # 2. Download integrated GTF
    #########################
    GTF_FILE="$GTF_DIR/${assembly_name}_toga2_integrated.gtf"

    if [[ -f "$GTF_FILE" ]]; then
        echo "[gtf] Already exists: $GTF_FILE — skipping download."
    else
        GTF_URL="${BASE_URL}/${dir_name}/query_annotation.gtf.gz"
        echo "[gtf] Downloading from: $GTF_URL"
        if ! wget -q --no-check-certificate -c "$GTF_URL" -O "${GTF_FILE}.gz"; then
            echo "[gtf] WARNING: Failed to download GTF for $assembly_name — skipping."
            rm -f "${GTF_FILE}.gz"
            ((FAILED++)) || true
            continue
        fi
        gunzip -f "${GTF_FILE}.gz"
        echo "[gtf] Done: $GTF_FILE"
    fi

    #########################
    # 3. Add as toga2_integrated_gtf asset
    #########################
    if [[ -f "$GTF_FILE" ]]; then
        if refgenie list -g "$refgenie_name" 2>/dev/null | grep -q "toga2_integrated_gtf"; then
            echo "[refgenie] toga2_integrated_gtf already exists for $refgenie_name — skipping."
        else
            echo "[refgenie] Adding toga2_integrated_gtf asset for $refgenie_name ..."
            FASTA_PATH=$(refgenie seek "${refgenie_name}/fasta" 2>/dev/null || true)
            if [[ -n "$FASTA_PATH" ]]; then
                GENOME_DATA_DIR=$(dirname "$(dirname "$(dirname "$FASTA_PATH")")")
                GTF_ASSET_DIR="$GENOME_DATA_DIR/toga2_integrated_gtf/default"
                mkdir -p "$GTF_ASSET_DIR"
                cp "$GTF_FILE" "$GTF_ASSET_DIR/${refgenie_name}.gtf"
                refgenie add "${refgenie_name}/toga2_integrated_gtf" --path "$GTF_ASSET_DIR" -R
            else
                echo "[refgenie] WARNING: cannot seek fasta for $refgenie_name — adding with external path."
                refgenie add "${refgenie_name}/toga2_integrated_gtf" --path "$GTF_FILE" -R
            fi
            echo "[refgenie] toga2_integrated_gtf asset added."
        fi
    else
        echo "[refgenie] No GTF file available for $assembly_name — skipping toga2_integrated_gtf."
    fi

    #########################
    # 4. Record metadata
    #########################
    record_metadata \
        "$refgenie_name" "$assembly_name" "$species" "$common_name" "$accession" \
        "" "" \
        "" \
        "TOGA2 integrated (${BASE_URL}/${dir_name}/query_annotation.gtf.gz)" \
        "multi-reference integration ${VERSION}"

    ((PROCESSED++)) || true
    echo "[done] $assembly_name complete."

done < "$LOCAL_TSV"

# Warn about any requested assemblies not found in the TSV
if [[ -n "$SELECT_ASSEMBLIES" ]]; then
    IFS=',' read -ra REQUESTED <<< "$SELECT_ASSEMBLIES"
    for asm in "${REQUESTED[@]}"; do
        if ! echo ",$MATCHED_ASSEMBLIES," | grep -qF ",$asm,"; then
            echo "WARNING: Assembly '$asm' was not found in the TSV — check the assembly name."
        fi
    done
fi

echo ""
echo "========================================"
echo "Summary: Processed=$PROCESSED, Skipped=$SKIPPED, Failed=$FAILED"
echo "Metadata: $METADATA_FILE"
echo "========================================"
echo "All done!"
