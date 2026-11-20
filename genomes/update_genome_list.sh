#!/bin/bash
# update_genome_list.sh
source ~/.bashrc
conda activate genomes

README=../README.md

# Extract everything above a marker in the README
awk '/^<!-- GENOMES_START -->/ {exit} {print}' "$README" > README.tmp

# Add the new genome list section
{
  echo "<!-- GENOMES_START -->"
  echo "## Available Genomes"
  echo '```'
  refgenie list
  echo '```'
} >> README.tmp

# Replace the original README
mv README.tmp "$README"

# Sync genome_metadata.tsv to the Google Sheet so it stays in step with the README.
# A Sheets failure (missing gspread, no key, no network) is reported but does not fail the script.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python "$SCRIPT_DIR/scripts/sync_genome_metadata.py" --tsv "$SCRIPT_DIR/genome_metadata.tsv" \
    || echo "WARNING: Google Sheets sync failed (README was still updated)" >&2
