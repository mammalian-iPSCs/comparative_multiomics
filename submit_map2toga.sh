#!/bin/bash
# Submit TOGA2-integrated RNA-seq / ATAC-seq runs, one SLURM job per genome and assay.
# Replaces the per-species run_*_TOGA2_integrated.sh wrappers: everything is derived
# from the sample list names  <assay>/map2Toga2/sample_lists/<Genome>_TOGA_Samples.txt
#
# Usage: bash submit_map2toga.sh [options]
#   -a ASSAY    rna | atac | all                      (default: all)
#   -g GENOMES  comma-separated, with or without _TOGA (default: every sample list)
#   -n          dry run: show what would be submitted
#   -f          also submit if the output folder already exists
#   -h          this help
#
# A genome/assay is skipped if the integrated GTF is not in refgenie yet, or if its
# output folder (<Genome>_TOGA_integrated) already exists. So you can simply re-run
# the same command as more annotations arrive.
#
# Examples:
#   bash submit_map2toga.sh -n                      # what is ready?
#   bash submit_map2toga.sh                         # submit everything that is ready
#   bash submit_map2toga.sh -a atac -g Oryx_dammah
#
# Defaults for RNA-seq (see RNA_OPTIONS below):
#   - RIBODETECTOR runs on CPU. A GPU mode is prepared in cnag_rna-seq.config; enable it by adding
#     use_gpu_ribodetector=true to RNA_OPTIONS. It uses partition sp_gpus_spec (preemptible; sp_gpu_l40s
#     is closed to our groups). See RNA-seq/README.md, "rRNA removal".
#   - Genomes with very many scaffolds: STAR is retried with --genomeChrBinNbits 12 (config).
#     Small contigs without annotation are only removed if you ask for it, e.g.
#       MAX_CONTIGS=20000 bash submit_map2toga.sh -g Miopithecus_talapoin
#     (RNA-seq/scripts/filter_small_contigs.sh; the variable is passed on to the job).
#
# Run on the cluster with bash (not sbatch).

set -euo pipefail

ROOT="${CRYOZOO_ROOT:-/scratch_isilon/groups/compgen/data/Illumina_CryoZoo}"
# the .rds files in the project root are the current ones (sample_info/ holds older copies)
RDS_DIR="${CRYOZOO_RDS_DIR:-$ROOT}"
GTF_ASSET=toga2_integrated_gtf

# ---- assay settings (edit here to change options for all genomes) ----
RNA_OPTIONS="skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/databases/kraken/core_nt/,remove_ribo_rna=true,ribo_removal_tool=ribodetector"
ATAC_OPTIONS="skip_plot_fingerprint=true,skip_plot_profile=true,keep_mito=true"

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

ASSAY=all; GENOMES=""; DRY=false; FORCE=false
while getopts "a:g:nfh" opt; do
    case $opt in
        a) ASSAY=$OPTARG ;;
        g) GENOMES=$OPTARG ;;
        n) DRY=true ;;
        f) FORCE=true ;;
        h) usage; exit 0 ;;
        *) usage >&2; exit 1 ;;
    esac
done
shift $((OPTIND - 1))
[ $# -eq 0 ] || { echo "ERROR: unexpected argument(s): $*" >&2; exit 1; }

case $ASSAY in
    rna)  ASSAYS="rna" ;;
    atac) ASSAYS="atac" ;;
    all)  ASSAYS="rna atac" ;;
    *)    echo "ERROR: -a must be rna, atac or all" >&2; exit 1 ;;
esac

n_submit=0; n_skip=0; n_fail=0; n_match=0

for assay in $ASSAYS; do
    if [ "$assay" = rna ]; then
        base="$ROOT/RNA-seq/map2Toga2"
        launcher="$base/run_rna-seq_pipeline.v2.TOGA2.sh"
        rds="$RDS_DIR/CGLZOO_RNA.rds"
        options=$RNA_OPTIONS
    else
        base="$ROOT/ATAC/map2Toga2"
        launcher="$base/run_atac-seq_pipeline.v1.TOGA2.sh"
        rds="$RDS_DIR/CGLZOO_ATAC.rds"
        options=$ATAC_OPTIONS
    fi
    [ -f "$launcher" ] || { echo "ERROR: launcher not found: $launcher (set CRYOZOO_ROOT?)" >&2; exit 1; }

    if [ -n "$GENOMES" ]; then
        wanted=$(echo "$GENOMES" | tr ',' ' ')
    else
        # *_TOGA_Samples.txt only: the older *_TOGA_integrated_Samples.txt lists are not picked up
        wanted=""
        for f in "$base"/sample_lists/*_TOGA_Samples.txt; do
            [ -e "$f" ] && wanted="$wanted $(basename "$f" _Samples.txt)"
        done
    fi

    for g in $wanted; do
        genome="${g%_TOGA}_TOGA"
        list="$base/sample_lists/${genome}_Samples.txt"
        outdir="$base/${genome}_integrated"
        label=$(printf '%-4s %-40s' "$assay" "$genome")

        # with -g, a genome may have a list for only one of the two assays
        [ -s "$list" ] || continue
        n_match=$((n_match + 1))
        ids=$(tr -s '\r\n' '  ' < "$list")

        if ! ls "$ROOT/genomes/alias/$genome/$GTF_ASSET/default/"*.gtf* >/dev/null 2>&1; then
            echo "SKIP   $label no $GTF_ASSET yet"
            n_skip=$((n_skip + 1)); continue
        fi
        if [ -e "$outdir" ] && [ "$FORCE" = false ]; then
            echo "SKIP   $label output folder exists (-f to submit anyway)"
            n_skip=$((n_skip + 1)); continue
        fi

        if [ "$DRY" = true ]; then
            echo "READY  $label $ids"
            n_submit=$((n_submit + 1)); continue
        fi

        echo "SUBMIT $label $ids"
        mkdir -p "$base/logs"
        if bash "$launcher" "$list" "$rds" "$outdir" "$genome" "$GTF_ASSET" "$options"; then
            n_submit=$((n_submit + 1))
        else
            echo "FAILED $label" >&2
            n_fail=$((n_fail + 1))
        fi
    done
done

[ "$n_match" -gt 0 ] || { echo "ERROR: no matching sample lists" >&2; exit 1; }
if [ "$DRY" = true ]; then word="ready"; else word="submitted"; fi
echo "---- $n_submit $word, $n_skip skipped, $n_fail failed"
[ "$n_fail" -eq 0 ]
