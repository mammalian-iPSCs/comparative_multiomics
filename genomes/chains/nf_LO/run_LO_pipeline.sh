#!/bin/bash
#SBATCH -J LO_prepare
#SBATCH -n 1
#SBATCH -N 1
#SBATCH -c 4
#SBATCH --mem=50G
#SBATCH --partition=research
#SBATCH --time=12:00:00
# Build a chain file between two genome FASTAs with nf-LO (no annotation liftover).
#
# Usage: sbatch run_LO_pipeline.sh <source.fa[.gz]> <target.fa[.gz]> <output_directory> [distance] [nf_options]
#   source/target  FASTA paths. The chain lifts coordinates FROM source TO target.
#   distance       same (default, same species; GSAlign only) | near | medium | far
#                  | primate (lastz only)
#   nf_options     extra nf-LO params, comma-separated key=value
#                  (default: none for gsalign;
#                   tgtSize=10000000,srcSize=30000000,tgtOvlp=100000,srcOvlp=0 for lastz)
#
# Aligner: gsalign (default) aligns the whole genomes without fragmentation.
# Use lastz with:  ALIGNER=lastz sbatch run_LO_pipeline.sh <...> near
# WARNING: the lastz presets near, medium and far set B=0 (forward strand only), so the
# chain has no reverse-strand alignments. The primate preset searches both strands.
#
# For lastz, genomes with more than 100 sequences are filtered to sequences >= MIN_LEN
# (default 1 Mb) to limit the number of alignment jobs. Dropped sequences are NOT in the
# chain. gsalign keeps everything by default (MIN_LEN=0).
#
# To resume a failed run:  sbatch <output_directory>/run_LO_pipeline_<name>.sh
#
# Result: <output_directory>/chainnet/

set -euo pipefail

if [ "$#" -lt 3 ] || [ "$#" -gt 5 ]; then
    echo "Usage: sbatch $0 <source.fa[.gz]> <target.fa[.gz]> <output_directory> [distance] [nf_options]" >&2
    exit 1
fi

SOURCE=$1
TARGET=$2
OUTDIR=$3
ALIGNER=${ALIGNER:-gsalign}
case $ALIGNER in
    gsalign)
        DISTANCE=${4:-same}
        NF_OPTIONS=${5:-}
        MIN_LEN=${MIN_LEN:-0} ;;
    lastz)
        DISTANCE=${4:-near}
        NF_OPTIONS=${5:-tgtSize=10000000,srcSize=30000000,tgtOvlp=100000,srcOvlp=0}
        MIN_LEN=${MIN_LEN:-1000000} ;;
    *) echo "ERROR: ALIGNER must be gsalign or lastz (got '$ALIGNER')" >&2; exit 1 ;;
esac
MAX_SEQS=100
LO_CONFIG="${LO_CONFIG:-/scratch_isilon/groups/compgen/lwange/singularity/liftover/LO.config}"

case $ALIGNER:$DISTANCE in
    gsalign:same|gsalign:near|gsalign:medium|gsalign:far) ;;
    lastz:near|lastz:medium|lastz:far|lastz:primate) ;;
    *) echo "ERROR: distance '$DISTANCE' is not available for $ALIGNER" >&2; exit 1 ;;
esac
for f in "$SOURCE" "$TARGET"; do
    [[ $f =~ \.(fa|fasta|fna)(\.gz)?$ ]] || { echo "ERROR: not a FASTA path: $f" >&2; exit 1; }
    [ -s "$f" ] || { echo "ERROR: file not found or empty: $f" >&2; exit 1; }
done

# conda activate is not compatible with 'set -u'
set +u
source ~/.bashrc
conda activate genomes
set -u
command -v seqkit >/dev/null || { echo "ERROR: seqkit not found (conda env 'genomes')" >&2; exit 1; }

# everything below uses absolute paths, because the pipeline runs from inside OUTDIR
abspath() { echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }
mkdir -p "$OUTDIR/logs" "$OUTDIR/input"
OUTDIR=$(cd "$OUTDIR" && pwd)
SOURCE=$(abspath "$SOURCE")
TARGET=$(abspath "$TARGET")

fasta_name() { basename "$1" | sed -E 's/\.(fa|fasta|fna)(\.gz)?$//' | tr -c 'A-Za-z0-9_\n-' '_'; }
SRC_NAME=$(fasta_name "$SOURCE")
TGT_NAME=$(fasta_name "$TARGET")

# prepare <fasta> <label> : sets PREPARED to the plain/filtered FASTA nf-LO should use
prepare() {
    local fasta=$1 label=$2 n kept out
    n=$(seqkit seq -n "$fasta" | wc -l | tr -d ' ')
    out="$OUTDIR/input/$label.fa"
    if [ "$n" -gt "$MAX_SEQS" ] && [ "$MIN_LEN" -gt 0 ]; then
        echo "$label: $n sequences, keeping those >= $MIN_LEN bp"
        seqkit seq -m "$MIN_LEN" "$fasta" > "$out"
    elif [[ $fasta == *.gz ]]; then
        echo "$label: $n sequences, decompressing"
        seqkit seq "$fasta" > "$out"
    else
        echo "$label: $n sequences, using the original file"
        PREPARED=$fasta
        return 0
    fi
    kept=$(grep -c '^>' "$out" || true)
    [ "$kept" -gt 0 ] || { echo "ERROR: no sequences left in $out (lower MIN_LEN)" >&2; exit 1; }
    echo "$label: kept $kept of $n sequences -> $out"
    PREPARED=$out
}
prepare "$SOURCE" "source_$SRC_NAME"; SRC_FASTA=$PREPARED
prepare "$TARGET" "target_$TGT_NAME"; TGT_FASTA=$PREPARED

# nf-LO parameters
PARAMS="$OUTDIR/nf_params.json"
{
    printf '{\n  "distance": "%s",\n  "aligner": "%s",\n  "max_memory": "200.GB",\n  "max_cpus": "32"' "$DISTANCE" "$ALIGNER"
    IFS=',' read -r -a opts <<< "$NF_OPTIONS"
    for option in ${opts[@]+"${opts[@]}"}; do
        key=${option%%=*}; value=${option#*=}
        if [[ $value == true || $value == false ]]; then
            printf ',\n  "%s": %s' "$key" "$value"
        else
            printf ',\n  "%s": "%s"' "$key" "$value"
        fi
    done
    printf '\n}\n'
} > "$PARAMS"
echo "Parameters:"; cat "$PARAMS"

# Nextflow run names: lowercase, no slashes, max 80 characters
RUN_BASE=$(echo "lo_${SRC_NAME}_${TGT_NAME}" | tr 'A-Z' 'a-z' | sed -E 's/[^a-z0-9]+/_/g; s/_+$//' | cut -c1-60 | sed -E 's/_+$//')
JOB_SCRIPT="$OUTDIR/run_LO_pipeline_${SRC_NAME}_${TGT_NAME}.sh"

cat <<JOB > "$JOB_SCRIPT"
#!/bin/bash
#SBATCH -n 1
#SBATCH -N 1
#SBATCH -c 2
#SBATCH -J LO_${SRC_NAME}_${TGT_NAME}
#SBATCH -e $OUTDIR/logs/liftover.%J.err
#SBATCH -o $OUTDIR/logs/liftover.%J.out
#SBATCH --mem=20G
#SBATCH --partition=research_long
#SBATCH --time=7-00:00:00

# Nextflow head job. Resubmit this script to resume.
module load Java/21.0.8
export NXF_VER=25.04.2
cd "$OUTDIR"
nextflow run evotools/nf-LO \\
    --source "$SRC_FASTA" \\
    --target "$TGT_FASTA" \\
    --outdir "$OUTDIR" \\
    -profile singularity -with-singularity \\
    -params-file "$PARAMS" \\
    -c "$LO_CONFIG" \\
    -resume \\
    -name "${RUN_BASE}_\$(date +%m%d%H%M%S)"
JOB

sbatch "$JOB_SCRIPT"
