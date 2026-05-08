#!/usr/bin/env bash
# Batch-rename refgenie genome files to match updated aliases in genome_metadata.tsv.
#
# Assumes the top-level genome directories have already been renamed to the new
# refgenie_alias. This script renames files *inside* each genome directory that
# still carry the old assembly_name prefix (fasta, indices, etc.).
#
# Note: toga_gtf assets added via "refgenie add --path" store an absolute path
# in genome_config.yaml pointing to the original GTF file — those are unaffected
# by this rename and may need updating in the yaml separately.
#
# Usage:
#   ./rename_refgenie_genome.sh /path/to/genome_metadata.tsv /path/to/refgenie/data
#
# genome_metadata.tsv columns used:
#   1: refgenie_alias  — new name, already used as top-level directory name
#   2: assembly_name   — old name, embedded in filenames inside the directory

set -uo pipefail

METADATA_FILE="${1:-}"
DATA_DIR="${2:-}"

if [[ -z "$METADATA_FILE" || -z "$DATA_DIR" ]]; then
    echo "Usage: $0 METADATA_TSV REFGENIE_DATA_DIR"
    exit 1
fi

if [[ ! -f "$METADATA_FILE" ]]; then
    echo "ERROR: metadata file not found: $METADATA_FILE"
    exit 1
fi

if [[ ! -d "$DATA_DIR" ]]; then
    echo "ERROR: refgenie data directory not found: $DATA_DIR"
    exit 1
fi

PROCESSED=0
SKIPPED=0
FAILED=0

while IFS=$'\t' read -r refgenie_alias assembly_name _rest; do
    # Skip header
    [[ "$refgenie_alias" == "refgenie_alias" ]] && continue

    # Skip if names are identical — nothing to rename
    if [[ "$refgenie_alias" == "$assembly_name" ]]; then
        echo "[skip] $refgenie_alias — alias matches assembly name"
        ((SKIPPED++)) || true
        continue
    fi

    GENOME_DIR="$DATA_DIR/$refgenie_alias"

    if [[ ! -d "$GENOME_DIR" ]]; then
        echo "[skip] $refgenie_alias — directory not found: $GENOME_DIR"
        ((SKIPPED++)) || true
        continue
    fi

    echo ""
    echo "========================================"
    echo "Renaming: $assembly_name -> $refgenie_alias"
    echo "  Directory: $GENOME_DIR"
    echo "========================================"

    COUNT=0
    FOUND=0
    while IFS= read -r f; do
        ((FOUND++)) || true
        dir=$(dirname "$f")
        base=$(basename "$f")
        newbase="${base//${assembly_name}/${refgenie_alias}}"
        newf="$dir/$newbase"
        if mv "$f" "$newf"; then
            echo "  $base -> $newbase"
            ((COUNT++)) || true
        else
            echo "  ERROR: failed to rename $f"
            ((FAILED++)) || true
        fi
    done < <(find "$GENOME_DIR" \( -type f -o -type l \) -name "*${assembly_name}*")

    if [[ $FOUND -eq 0 ]]; then
        echo "  (no files found containing '$assembly_name' — may already be renamed)"
    fi

    ((PROCESSED++)) || true
    echo "[done] $refgenie_alias: $COUNT file(s) renamed"

done < "$METADATA_FILE"

echo ""
echo "========================================"
echo "Summary: Processed=$PROCESSED, Skipped=$SKIPPED, Failed=$FAILED"
echo "========================================"
echo ""
echo "Next: verify a genome with: refgenie seek <alias>/fasta"
echo "      check genome_config.yaml for any hardcoded paths to old assembly names"
