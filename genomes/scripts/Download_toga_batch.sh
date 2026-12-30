#!/usr/bin/env bash
# Submit one SLURM job per assembly for Download_toga.sh.
#
# Takes the same options as Download_toga.sh. -a is required (or -A for all
# assemblies, which runs as ONE job). Examples:
#
#   # new TOGA2 genomes: fasta + integrated annotation
#   ./Download_toga_batch.sh -a HLaciJub2,HLailMel2 -s fasta,integrated
#
#   # integrated annotation only, genomes already in refgenie
#   ./Download_toga_batch.sh -a HLpanTro7 -s integrated
#
#   # TOGA1 genomes, fasta + annotation
#   ./Download_toga_batch.sh -v 1 -a HLaddNas1 -s fasta,gtf
#
# Jobs that only add annotations (-s without fasta) go to partitions all,research
# with a 1 h limit; jobs that include the fasta use the settings in Download_toga.sh.
#
# Run  ./Download_toga.sh -h  for the full option list.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MAIN="$SCRIPT_DIR/Download_toga.sh"
GENOMES_DIR="$(dirname "$SCRIPT_DIR")"

if [[ $# -eq 0 || "$1" == "-h" ]]; then
    sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
fi

# Pull out -a and the options we set ourselves; everything else is passed through.
ASSEMBLIES=""; ALL=false; VERSION=2; OUTDIR=""; METADATA="$GENOMES_DIR/genome_metadata.tsv"
PASS=()
ASSETS="fasta,gtf"   # same default as Download_toga.sh
while [[ $# -gt 0 ]]; do
    case "$1" in
        -a) ASSEMBLIES="$2"; shift 2 ;;
        -A) ALL=true; shift ;;
        -v) VERSION="$2"; PASS+=("-v" "$2"); shift 2 ;;
        -o) OUTDIR="$2"; shift 2 ;;
        -m) METADATA="$2"; shift 2 ;;
        -s) ASSETS="$2"; PASS+=("-s" "$2"); shift 2 ;;
        *)  # keep option and its argument together (all remaining options except the flags -T and -k take one)
            if [[ "$1" == "-T" || "$1" == "-k" ]]; then PASS+=("$1"); shift; else PASS+=("$1" "$2"); shift 2; fi ;;
    esac
done

[[ -n "$ASSEMBLIES" || "$ALL" == true ]] || { echo "ERROR: specify -a ASSEMBLIES or -A" >&2; exit 1; }
OUTDIR="${OUTDIR:-$GENOMES_DIR/toga${VERSION}_downloads}"
mkdir -p "$OUTDIR" logs

COMMON_ARGS=(-o "$OUTDIR" -m "$METADATA" ${PASS[@]+"${PASS[@]}"})

# Fetch the assembly index once so parallel jobs don't race on the same NFS file.
bash "$MAIN" "${COMMON_ARGS[@]}" -T

if [[ "$ALL" == true ]]; then
    # all assemblies in one job will exceed 12h -> research_long
    sbatch --partition=research_long --time=7-00:00:00 --job-name="toga${VERSION}_all" \
           --output="logs/toga${VERSION}_all_%j.out" --error="logs/toga${VERSION}_all_%j.err" \
           "$MAIN" -A "${COMMON_ARGS[@]}"
    echo "Submitted single job for all TOGA v$VERSION assemblies"
else
    # annotation-only jobs are short: let them start on whichever of all/research is free first.
    # These override the #SBATCH lines in Download_toga.sh.
    SBATCH_OPTS=()
    if [[ ",${ASSETS// /}," != *",fasta,"* ]]; then
        SBATCH_OPTS=(--partition=all,research --time=1:00:00)
        echo "Annotation only (-s $ASSETS): using partitions all,research with a 1 h limit"
    fi
    IFS=',' read -ra ASMS <<< "$ASSEMBLIES"
    for asm in "${ASMS[@]}"; do
        sbatch ${SBATCH_OPTS[@]+"${SBATCH_OPTS[@]}"} --job-name="toga${VERSION}_${asm}" \
               --output="logs/toga${VERSION}_${asm}_%j.out" --error="logs/toga${VERSION}_${asm}_%j.err" \
               "$MAIN" -a "$asm" "${COMMON_ARGS[@]}"
        echo "Submitted job for $asm"
    done
fi
