#!/bin/bash
# Chain file / liftover: gorilla Susie3 (source) -> Gorilla_T2T.fasta (target)
# Run on the cluster with bash:  bash run_gorilla_Susie3_to_T2T.sh
#
# Needs read access to Gorilla_T2T.fasta (it was owner-only on 2026-11-26).
# Aligner: GSAlign, preset 'same'; all Susie3 sequences are kept.
# Result: gorilla_Susie3_to_T2T_gsalign/chainnet/

set -euo pipefail

NF_LO=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/chains/nf_LO
INPUTS=/scratch_isilon/groups/compgen/lwange/gorilla_GT-seq/gorilla_inputs
SOURCE=$INPUTS/GCA_900006655.3_Susie3_genomic.fna
TARGET=$INPUTS/Gorilla_T2T.fasta
OUTDIR=$NF_LO/gorilla_Susie3_to_T2T_gsalign

for f in "$SOURCE" "$TARGET"; do
    if [ ! -r "$f" ]; then
        echo "ERROR: cannot read $f" >&2
        ls -l "$f" >&2 || true
        exit 1
    fi
done

mkdir -p "$NF_LO/logs"
sbatch -o "$NF_LO/logs/LO_prepare_%j.out" -e "$NF_LO/logs/LO_prepare_%j.err" \
    "$NF_LO/run_LO_pipeline.sh" "$SOURCE" "$TARGET" "$OUTDIR" same
