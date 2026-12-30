#!/bin/bash
# Chain file / liftover: gorilla Susie3 (source) -> Gorilla_T2T.fasta (target), lastz on both strands
# Run on the cluster with bash:  bash run_gorilla_Susie3_to_T2T_lastz.sh
#
# Why not the nf-LO 'near' preset: it sets B=0 (forward strand only), so the chain has no
# reverse-strand alignments. Here the 'near' settings are passed with --custom and
# --strand=both, using the same scoring matrix (assets/human_chimp.v2.q).
# Chunk sizes are twice the nf-LO defaults used before (fewer, larger lastz jobs).
# Susie3 is filtered to sequences >= 1 Mb (run_LO_pipeline.sh default for lastz).
# Result: gorilla_Susie3_to_T2T_lastz_both/chainnet/liftover.chain
# Afterwards check that both strands are present:
#   awk '$1=="chain"{n[$10]++} END{for(s in n) print s,n[s]}' gorilla_Susie3_to_T2T_lastz_both/chainnet/liftover.chain

set -euo pipefail

NF_LO=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/chains/nf_LO
INPUTS=/scratch_isilon/groups/compgen/lwange/gorilla_GT-seq/gorilla_inputs
SOURCE=$INPUTS/GCA_900006655.3_Susie3_genomic.fna
TARGET=$INPUTS/Gorilla_T2T.fasta
OUTDIR=$NF_LO/gorilla_Susie3_to_T2T_lastz_both
QSCORES=$NF_LO/assets/human_chimp.v2.q

# lastz 'near' settings without B=0, searching both strands
CUSTOM="--strand=both C=0 E=150 H=0 K=4500 L=3000 M=254 O=600 T=2 Y=15000"
NF_OPTIONS="custom=$CUSTOM,qscores=$QSCORES,tgtSize=20000000,srcSize=60000000,tgtOvlp=100000,srcOvlp=0"

for f in "$SOURCE" "$TARGET" "$QSCORES"; do
    if [ ! -r "$f" ]; then
        echo "ERROR: cannot read $f" >&2
        ls -l "$f" >&2 || true
        exit 1
    fi
done

mkdir -p "$NF_LO/logs"
ALIGNER=lastz sbatch --mem 100G \
    -o "$NF_LO/logs/LO_prepare_%j.out" -e "$NF_LO/logs/LO_prepare_%j.err" \
    "$NF_LO/run_LO_pipeline.sh" "$SOURCE" "$TARGET" "$OUTDIR" near "$NF_OPTIONS"
