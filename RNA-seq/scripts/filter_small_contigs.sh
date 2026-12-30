#!/bin/bash

# Description: reduce the number of contigs of a genome before building the STAR index.
# Genomes with very many scaffolds need a lot of memory in STAR (e.g. Miopithecus: 651,022).
# OFF BY DEFAULT: set MAX_CONTIGS to switch it on. First try the retry setting for STAR in
# cnag_rna-seq.config (--genomeChrBinNbits 12), which loses no sequence.
# If the FASTA has more than MAX_CONTIGS sequences, contigs are dropped when they are
#   - shorter than MIN_LEN  AND
#   - have no feature at all in the GTF.
# Every contig with an annotation is kept, whatever its length, so no gene is lost and
# the GTF does not need to change. Nothing happens at or below MAX_CONTIGS.
#
# Usage: filter_small_contigs.sh <fasta[.gz]> <gtf[.gz]> <output_directory> [name]
#   Prints the path of the FASTA to use on stdout (the original, or the filtered copy
#   <output_directory>/<name>.filtered.fa); all messages go to stderr.
#   Dropped contigs are listed in <output_directory>/<name>.dropped_contigs.tsv
#
# Environment variables:
#   MAX_CONTIGS  filter only above this many contigs; 0 = never filter   (default 0)
#   MIN_LEN      contigs of at least this length are always kept   (default 10000)
#                (Miopithecus, 651,022 contigs: 10 kb drops 10.6% of bases, 100 kb 11.8%)
#   DRY_RUN=1    only report what would be dropped, print the original FASTA path
#
# The GTF contig names must match the FASTA names (use the final, possibly modified, GTF).
# Reads from the dropped contigs can no longer map; for gene-level counts this is negligible
# for contigs without annotation, but it is not a neutral change, so keep a note of it.

set -euo pipefail

if [ "$#" -lt 3 ]; then
    echo "Usage: $0 <fasta[.gz]> <gtf[.gz]> <output_directory> [name]" >&2
    exit 1
fi

FASTA=$1
GTF=$2
OUTDIR=$3
NAME=${4:-$(basename "$FASTA" | sed -E 's/\.(fa|fasta|fna)(\.gz)?$//')}
MAX_CONTIGS=${MAX_CONTIGS:-0}
MIN_LEN=${MIN_LEN:-10000}
DRY_RUN=${DRY_RUN:-0}

log() { echo "[filter_small_contigs] $*" >&2; }

[ -s "$FASTA" ] || { log "ERROR: FASTA not found or empty: $FASTA"; exit 1; }
[ -s "$GTF" ]   || { log "ERROR: GTF not found or empty: $GTF"; exit 1; }
mkdir -p "$OUTDIR"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/filter_contigs.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

# contig names and lengths (reuse the .fai if there is one)
if [ -s "$FASTA.fai" ]; then
    cut -f1,2 "$FASTA.fai" > "$TMP/lengths.tsv"
else
    log "no $FASTA.fai, measuring contig lengths"
    zcat -f "$FASTA" | awk '/^>/{if (n != "") print n "\t" l; n = substr($1, 2); l = 0; next} {l += length($0)} END{if (n != "") print n "\t" l}' > "$TMP/lengths.tsv"
fi

N=$(wc -l < "$TMP/lengths.tsv" | tr -d ' ')
if [ "$MAX_CONTIGS" -le 0 ] || [ "$N" -le "$MAX_CONTIGS" ]; then
    log "$NAME: $N contigs (filter limit $MAX_CONTIGS, 0 = off), keeping the FASTA as it is"
    echo "$FASTA"
    exit 0
fi

# contigs with at least one GTF feature
zcat -f "$GTF" | awk '!/^#/ && NF >= 9 {print $1}' | sort -u > "$TMP/annotated.txt"

# keep = long enough or annotated
awk -v min="$MIN_LEN" 'NR == FNR {ann[$1] = 1; next} ($2 >= min) || ($1 in ann) {print $1}' \
    "$TMP/annotated.txt" "$TMP/lengths.tsv" > "$TMP/keep.txt"
awk 'NR == FNR {k[$1] = 1; next} !($1 in k)' "$TMP/keep.txt" "$TMP/lengths.tsv" > "$TMP/dropped.tsv"

KEPT=$(wc -l < "$TMP/keep.txt" | tr -d ' ')
DROPPED=$(wc -l < "$TMP/dropped.tsv" | tr -d ' ')
BASES_ALL=$(awk '{s += $2} END{print s + 0}' "$TMP/lengths.tsv")
BASES_DROP=$(awk '{s += $2} END{print s + 0}' "$TMP/dropped.tsv")
ANN_MISSING=$(comm -23 "$TMP/annotated.txt" <(cut -f1 "$TMP/lengths.tsv" | sort -u) | wc -l | tr -d ' ')

log "$NAME: $N contigs > $MAX_CONTIGS; keeping $KEPT, dropping $DROPPED contigs shorter than $MIN_LEN without annotation"
log "$NAME: dropped bases $BASES_DROP of $BASES_ALL ($(awk -v a="$BASES_DROP" -v b="$BASES_ALL" 'BEGIN{printf "%.2f", 100 * a / b}')%)"
if [ "$ANN_MISSING" -gt 0 ]; then
    log "WARNING: $ANN_MISSING GTF contig names are not in the FASTA; check that the names match"
fi
[ "$KEPT" -gt 0 ] || { log "ERROR: no contigs left"; exit 1; }

if [ "$DRY_RUN" = "1" ]; then
    log "DRY_RUN=1: nothing written"
    echo "$FASTA"
    exit 0
fi
if [ "$DROPPED" -eq 0 ]; then
    echo "$FASTA"
    exit 0
fi

OUT="$OUTDIR/$NAME.filtered.fa"
cp "$TMP/dropped.tsv" "$OUTDIR/$NAME.dropped_contigs.tsv"
zcat -f "$FASTA" | awk 'NR == FNR {k[$1] = 1; next} /^>/ {split(substr($0, 2), a, /[ \t]/); p = (a[1] in k)} p' \
    "$TMP/keep.txt" - > "$OUT.tmp"
mv "$OUT.tmp" "$OUT"

WRITTEN=$(grep -c '^>' "$OUT" || true)
[ "$WRITTEN" -eq "$KEPT" ] || { log "ERROR: wrote $WRITTEN contigs, expected $KEPT"; exit 1; }
log "wrote $OUT ($WRITTEN contigs)"
echo "$OUT"
