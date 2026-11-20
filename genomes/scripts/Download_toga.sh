#!/usr/bin/env bash
#SBATCH --job-name=toga_refgenie
#SBATCH --output=logs/toga_refgenie_%j.out
#SBATCH --error=logs/toga_refgenie_%j.err
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=30G
#SBATCH --partition=research
#SBATCH --time=12:00:00
# Up to 12h -> research; longer -> research_long (the batch wrapper does this for -A)

set -euo pipefail

#########################
# User-configurable paths — edit these for your environment
#########################
CONDA_ENV_PATH="/home/groups/compgen/lwange/.conda/envs/genomes/bin"
UCSC_BIN_PATH="/home/groups/compgen/lwange/ucsc-bin-env/bin"
export PATH="${CONDA_ENV_PATH}:${UCSC_BIN_PATH}:$PATH"

if command -v module &>/dev/null; then
    module load SAMtools 2>/dev/null || true
fi

#########################
# Usage
#########################
usage() {
    cat <<EOF
Usage: $0 (-a ASSEMBLIES | -A) [OPTIONS]

One script to download TOGA / TOGA2 genomes and annotations and register them in refgenie.

What to process
  -a ASSEMBLIES   Comma-separated assembly names (e.g. HLpanTro7,HLailMel2)
  -A              Process ALL assemblies in the index (must be given explicitly)
  -v VERSION      TOGA version: 1 or 2 (default: 2)
  -s ASSETS       Comma-separated assets to add (default: fasta,gtf)
                    fasta       genome sequence
                    gtf         single-reference annotation
                                  v1 -> asset toga_gtf, v2 -> asset toga2_gtf
                    integrated  TOGA2 multi-reference integrated annotation
                                  (v2 only) -> asset toga2_integrated_gtf
                  Examples:  -s fasta,integrated   new genome + integrated GTF
                             -s integrated         integrated GTF for a genome already in refgenie
                             -s fasta,gtf,integrated

Refgenie naming:  v2 -> Species_name_TOGA     v1 -> Species_name_TOGA_<assembly>
Assets already in refgenie are skipped. A GTF asset needs the fasta in refgenie
(either already there or requested with -s fasta), otherwise the assembly is skipped.

Other options
  -c CLASS        TOGA2 taxonomic class: Mammalia, Aves, CEC (default: Mammalia)
  -r REFERENCE    Reference for the 'gtf' annotation
                  (default: v2 reference_human_hg38, v1 human_hg38_reference)
  -V INT_VERSION  TOGA2 integration version for 'integrated' (default: v1)
  -t TSV_FILE     Assembly index (default: downloaded from the TOGA server)
  -2 TOGA2_TSV    v1 only: skip assemblies that are also in TOGA2 (assemblies_and_species.tsv)
  -l LOCAL_DIR    v1 only: take GTFs from a local TOGA download tree
  -o OUTDIR       Download directory (default: \$PWD/toga<VERSION>_downloads)
  -m METADATA     genome_metadata.tsv path (default: \$PWD/genome_metadata.tsv)
  -k              Keep downloaded GTFs in <OUTDIR>/annotations after they are registered
                  (default: delete them once the copy inside refgenie is verified)
  -T              Only download/normalise the assembly index, then exit
                  (used by Download_toga_batch.sh to avoid parallel jobs racing on it)
  -h              Show this help

Fasta files and (unless -k) GTF downloads are removed after successful refgenie registration.
Set CONDA_ENV_PATH and UCSC_BIN_PATH at the top of this script for your environment.

Prerequisites: refgenie, wget; twoBitToFa (v2 fasta); datasets + unzip (v1 fasta from NCBI)
EOF
    exit "${1:-0}"
}

#########################
# Defaults + argument parsing
#########################
SELECT_ASSEMBLIES=""
ALL_ASSEMBLIES=false
VERSION=2
ASSETS="fasta,gtf"
TAXON_CLASS="Mammalia"
REFERENCE=""
INT_VERSION="v1"
TSV_FILE=""
TOGA2_TSV=""
LOCAL_DIR=""
OUTDIR=""
METADATA_FILE="$PWD/genome_metadata.tsv"
TSV_ONLY=false
KEEP_FILES=false

while getopts "a:Av:s:c:r:V:t:2:l:o:m:Tkh" opt; do
    case $opt in
        a) SELECT_ASSEMBLIES="$OPTARG" ;;
        A) ALL_ASSEMBLIES=true ;;
        v) VERSION="$OPTARG" ;;
        s) ASSETS="$OPTARG" ;;
        c) TAXON_CLASS="$OPTARG" ;;
        r) REFERENCE="$OPTARG" ;;
        V) INT_VERSION="$OPTARG" ;;
        t) TSV_FILE="$OPTARG" ;;
        2) TOGA2_TSV="$OPTARG" ;;
        l) LOCAL_DIR="$OPTARG" ;;
        o) OUTDIR="$OPTARG" ;;
        m) METADATA_FILE="$OPTARG" ;;
        T) TSV_ONLY=true ;;
        k) KEEP_FILES=true ;;
        h) usage 0 ;;
        *) usage 1 ;;
    esac
done

die() { echo "ERROR: $*" >&2; exit 1; }

[[ "$VERSION" == "1" || "$VERSION" == "2" ]] || die "-v must be 1 or 2 (got '$VERSION')"
if [[ -z "$SELECT_ASSEMBLIES" && "$ALL_ASSEMBLIES" == false && "$TSV_ONLY" == false ]]; then
    die "specify assemblies with -a, or -A to process everything"
fi

WANT_FASTA=false; WANT_GTF=false; WANT_INT=false
IFS=',' read -ra _ASSET_ARR <<< "$ASSETS"
for a in "${_ASSET_ARR[@]}"; do
    case "$a" in
        fasta)      WANT_FASTA=true ;;
        gtf)        WANT_GTF=true ;;
        integrated) WANT_INT=true ;;
        *) die "unknown asset '$a' in -s (valid: fasta, gtf, integrated)" ;;
    esac
done
if [[ "$WANT_INT" == true && "$VERSION" == "1" ]]; then
    die "'integrated' annotation only exists for TOGA2 (use -v 2)"
fi
if [[ "$VERSION" == "2" && ( -n "$TOGA2_TSV" || -n "$LOCAL_DIR" ) ]]; then
    die "-2 and -l are only valid with -v 1"
fi

if [[ -z "$REFERENCE" ]]; then
    [[ "$VERSION" == "2" ]] && REFERENCE="reference_human_hg38" || REFERENCE="human_hg38_reference"
fi
[[ -n "$OUTDIR" ]] || OUTDIR="$PWD/toga${VERSION}_downloads"

#########################
# URLs and directories
#########################
SERVER="https://genome.senckenberg.de/download"
if [[ "$VERSION" == "2" ]]; then
    TSV_URL="${SERVER}/TOGA2/assemblies_and_species.tsv"
    TSV_NAME="assemblies_and_species.tsv"
else
    TSV_URL="${SERVER}/TOGA/${REFERENCE}/overview.table.tsv"
    TSV_NAME="overview.table.tsv"
fi

GENOME_DIR="$OUTDIR/genomes"
GTF_DIR="$OUTDIR/annotations"
TMPDIR_BASE="$OUTDIR/tmp"
mkdir -p "$GENOME_DIR" "$GTF_DIR" "$TMPDIR_BASE" logs

command -v wget &>/dev/null || die "wget not found in PATH"

#########################
# Assembly index (TSV)
#########################
if [[ -z "$TSV_FILE" ]]; then
    TSV_FILE="$OUTDIR/$TSV_NAME"
    if [[ ! -s "$TSV_FILE" ]]; then
        echo "Downloading $TSV_NAME from $TSV_URL ..."
        wget --no-check-certificate "$TSV_URL" -O "$TSV_FILE"
        if [[ "$VERSION" == "2" ]]; then   # TOGA2 index has \r-only line endings
            tr '\r' '\n' < "$TSV_FILE" | tr -s '\n' > "${TSV_FILE}.tmp" && mv "${TSV_FILE}.tmp" "$TSV_FILE"
        fi
    fi
fi
[[ -s "$TSV_FILE" ]] || die "TSV file missing or empty: $TSV_FILE (check $TSV_URL)"

if [[ "$TSV_ONLY" == true ]]; then
    echo "Assembly index ready: $TSV_FILE"
    exit 0
fi

# Work on a local copy (avoids NFS races when many jobs share the index); also
# normalises line endings without writing back to NFS.
LOCAL_TSV=$(mktemp /tmp/toga_tsv.XXXXXX)
tr '\r' '\n' < "$TSV_FILE" | tr -s '\n' > "$LOCAL_TSV"
trap 'rm -f "$LOCAL_TSV"' EXIT

command -v refgenie &>/dev/null || die "refgenie not found in PATH (set CONDA_ENV_PATH at the top of this script)"
if [[ "$WANT_FASTA" == true ]]; then
    if [[ "$VERSION" == "2" ]]; then
        command -v twoBitToFa &>/dev/null || die "twoBitToFa not found in PATH (set UCSC_BIN_PATH at the top of this script)"
    else
        command -v datasets &>/dev/null || echo "WARNING: NCBI 'datasets' CLI not found; GCA_/GCF_ genomes will fail."
    fi
fi

#########################
# Metadata tracking
#########################
# columns (12): refgenie_alias other_aliases assembly_id assembly_name species common_name
#   taxonomy_id lineage genome_source assets annotation_source date_added
#   assembly_id = NCBI accession (GCA_/GCF_/NC_) when there is one, otherwise the assembly
#   name (e.g. the HL id for DNA Zoo / Hiller-lab assemblies). It identifies the ASSEMBLY, so
#   two refgenie genomes made from the same assembly share it.
METADATA_HEADER=$'refgenie_alias\tother_aliases\tassembly_id\tassembly_name\tspecies\tcommon_name\ttaxonomy_id\tlineage\tgenome_source\tassets\tannotation_source\tdate_added'
ACC_RE='^(GC[AF]|N[CZ])_[0-9]+\.[0-9]+$'
TRACKED_ASSETS="fasta bowtie2_index star_index gencode_gtf toga_gtf toga2_gtf toga2_integrated_gtf"

if [[ ! -f "$METADATA_FILE" ]]; then
    printf '%s\n' "$METADATA_HEADER" > "$METADATA_FILE"
    echo "[metadata] Created $METADATA_FILE"
elif [[ "$(head -1 "$METADATA_FILE")" != "$METADATA_HEADER" ]]; then
    die "$METADATA_FILE does not use the current 12-column schema (first columns: refgenie_alias, other_aliases, assembly_id, ...). Replace it with the cleaned table (genome_metadata.cleaned.tsv) first."
fi

# The jobs of a batch run in parallel and share the metadata file -> serialise edits.
# mkdir is atomic on NFS; a lock older than ~2 min is reported, not silently stolen.
lock_metadata() {
    local i=0
    until mkdir "${METADATA_FILE}.lock" 2>/dev/null; do
        i=$((i+1))
        [[ $i -gt 120 ]] && die "metadata lock ${METADATA_FILE}.lock held for >2 min (remove it if no other job is running)"
        sleep 1
    done
}
unlock_metadata() { rmdir "${METADATA_FILE}.lock" 2>/dev/null || true; }

# Comma list of the tracked assets refgenie currently has for a genome.
current_assets() {  # current_assets <genome>
    local listing a out=""
    listing=$(refgenie list -g "$1" 2>/dev/null || true)
    for a in $TRACKED_ASSETS; do
        if grep -qw "$a" <<< "$listing"; then out="${out:+$out, }$a"; fi
    done
    echo "$out"
}

# Human-readable annotation text for the TOGA GTF assets in an asset list ('' if none).
annotation_text() {  # annotation_text "<assets>"
    local out=""
    [[ "$1" =~ (^|, )toga_gtf($|,) ]]            && out="TOGA1 (human_hg38_reference)"
    [[ "$1" =~ (^|, )toga2_gtf($|,) ]]           && out="${out:+$out; }TOGA2 (reference_human_hg38)"
    [[ "$1" =~ (^|, )toga2_integrated_gtf($|,) ]] && out="${out:+$out; }TOGA2 integrated (v1)"
    echo "$out"
}

# New alias -> append a row. Existing alias -> only refresh assets (and the TOGA annotation text);
# everything else in the row is left as curated.
upsert_metadata() {
    local alias="$1" assembly_id="$2" asm="$3" species="$4" common="$5" taxid="$6" lineage="$7" genome_src="$8"
    local assets ann tmp
    assets=$(current_assets "$alias")
    ann=$(annotation_text "$assets")
    lock_metadata
    if awk -F'\t' -v a="$alias" '$1==a {f=1} END {exit !f}' "$METADATA_FILE"; then
        tmp=$(mktemp "${METADATA_FILE}.XXXXXX")
        awk -F'\t' -v OFS='\t' -v a="$alias" -v as="$assets" -v an="$ann" \
            '$1==a {$10=as; if (an!="") $11=an} {print}' "$METADATA_FILE" > "$tmp" \
            && mv "$tmp" "$METADATA_FILE"
        echo "[metadata] Updated assets for $alias: $assets"
    else
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$alias" "" "$assembly_id" "$asm" "$species" "$common" "$taxid" "$lineage" \
            "$genome_src" "$assets" "$ann" "$(date +%Y-%m-%d)" >> "$METADATA_FILE"
        echo "[metadata] Recorded $alias (assembly_id $assembly_id) in $METADATA_FILE"
    fi
    unlock_metadata
}

#########################
# refgenie helpers
#########################
has_asset() {  # has_asset <genome> <asset>
    refgenie list -g "$1" 2>/dev/null | grep -qw "$2"
}

# Copy a GTF into the genome's refgenie tree and register it as a custom asset.
# Sets GTF_COPIED=true only if refgenie holds its own verified copy (so the download is safe to delete).
GTF_COPIED=false
register_gtf_asset() {  # register_gtf_asset <genome> <asset> <gtf_file>
    local genome="$1" asset="$2" gtf="$3" fasta_path data_dir asset_dir
    GTF_COPIED=false
    fasta_path=$(refgenie seek "${genome}/fasta" 2>/dev/null || true)
    if [[ -n "$fasta_path" ]]; then
        data_dir=$(dirname "$(dirname "$(dirname "$fasta_path")")")
        asset_dir="$data_dir/${asset}/default"
        mkdir -p "$asset_dir" || return 1
        cp "$gtf" "$asset_dir/${genome}.gtf" || return 1
        refgenie add "${genome}/${asset}" --path "$asset_dir" -R || return 1
        cmp -s "$gtf" "$asset_dir/${genome}.gtf" && GTF_COPIED=true
    else
        echo "[refgenie] WARNING: cannot seek fasta for $genome — adding with external path."
        refgenie add "${genome}/${asset}" --path "$gtf" -R || return 1
    fi
}

#########################
# Fasta acquisition
#########################
fetch_fasta_v2() {  # <dir_name> <assembly> <outfile.fa.gz>
    local dir_name="$1" asm="$2" out="$3"
    local url="${SERVER}/TOGA2/Genomes/${TAXON_CLASS}/${dir_name}/${asm}.2bit"
    local twobit="$GENOME_DIR/${asm}.2bit"
    echo "[fasta] Downloading 2bit: $url"
    if ! wget -q --no-check-certificate -c "$url" -O "$twobit"; then
        echo "[fasta] WARNING: download failed for $asm"; rm -f "$twobit"; return 1
    fi
    twoBitToFa "$twobit" /dev/stdout | gzip -c > "$out"
    rm -f "$twobit"
}

# TOGA1: source is an NCBI accession, an http(s)/ftp URL, or free text (not downloadable).
fetch_fasta_v1() {  # <assembly> <source> <outfile.fa.gz>
    local asm="$1" source="$2" out="$3" tmp fasta_file
    tmp="$TMPDIR_BASE/${asm}_dl"; rm -rf "$tmp"; mkdir -p "$tmp"
    if [[ "$source" =~ ^GC[AF]_ ]]; then
        echo "[fasta] Downloading from NCBI: $source"
        command -v datasets &>/dev/null || { echo "[fasta] datasets CLI not available"; rm -rf "$tmp"; return 1; }
        if ! datasets download genome accession "$source" --include genome \
                --filename "$tmp/ncbi_dataset.zip" 2>/dev/null; then
            echo "[fasta] WARNING: datasets download failed for $source"; rm -rf "$tmp"; return 1
        fi
        unzip -q -o "$tmp/ncbi_dataset.zip" -d "$tmp"
        fasta_file=$(find "$tmp/ncbi_dataset/data" -name "*.fna" -type f | head -1)
    elif [[ "$source" =~ ^https?:// ]]; then
        echo "[fasta] Downloading from URL: $source"
        if ! wget -q --no-check-certificate -c "$source" -O "$tmp/download"; then
            echo "[fasta] WARNING: wget failed for $source"; rm -rf "$tmp"; return 1
        fi
        if file "$tmp/download" | grep -q 'Zip archive'; then
            unzip -q -o "$tmp/download" -d "$tmp/extracted"
            fasta_file=$(find "$tmp/extracted" -type f \( -name "*.fa" -o -name "*.fasta" -o -name "*.fna" -o -name "*.fa.gz" -o -name "*.fasta.gz" -o -name "*.fna.gz" \) | head -1)
        else
            fasta_file="$tmp/download"
        fi
    elif [[ "$source" =~ ^ftp:// ]]; then
        echo "[fasta] Downloading from FTP: $source"
        wget -q -r -np -nd -A "*.fa.gz,*.fasta.gz,*.fna.gz,*.fa,*.fasta,*.fna" -P "$tmp" "$source" 2>/dev/null || true
        fasta_file=$(find "$tmp" -type f \( -name "*.fa" -o -name "*.fasta" -o -name "*.fna" -o -name "*.fa.gz" -o -name "*.fasta.gz" -o -name "*.fna.gz" \) | head -1)
    else
        echo "[fasta] WARNING: cannot auto-download from source '$source' — manual download required for $asm."
        rm -rf "$tmp"; return 1
    fi
    if [[ -z "${fasta_file:-}" || ! -f "$fasta_file" ]]; then
        echo "[fasta] WARNING: no fasta found for $asm"; rm -rf "$tmp"; return 1
    fi
    if file "$fasta_file" | grep -q gzip; then cp "$fasta_file" "$out"; else gzip -c "$fasta_file" > "$out"; fi
    rm -rf "$tmp"
}

#########################
# Per-assembly processing (called by the TSV loops below)
# Inputs (globals): ASM ASSEMBLY_ID ACCESSION SPECIES COMMON TAXID LINEAGE GENOME_SOURCE DIR_NAME REFGENIE_NAME ORDER
#########################
PROCESSED=0; SKIPPED=0; FAILED=0

add_annotation() {  # add_annotation <gtf|integrated>; returns 1 on failure
    local kind="$1" asset suffix url
    case "$kind" in
        gtf)
            if [[ "$VERSION" == "1" ]]; then
                asset="toga_gtf";  suffix="toga_hg38"
                url="${SERVER}/TOGA/${REFERENCE}/${ORDER}/${DIR_NAME}/geneAnnotation.gtf.gz"
            else
                asset="toga2_gtf"; suffix="toga2_hg38"
                url="${SERVER}/TOGA2/TOGA2/${REFERENCE}/${DIR_NAME}/query_annotation.gtf.gz"
            fi
            ;;
        integrated)
            asset="toga2_integrated_gtf"; suffix="toga2_integrated"
            url="${SERVER}/TOGA2/TOGA2integration/${INT_VERSION}/${TAXON_CLASS}/${DIR_NAME}/query_annotation.gtf.gz"
            ;;
    esac

    if has_asset "$REFGENIE_NAME" "$asset"; then
        echo "[$asset] already in refgenie for $REFGENIE_NAME — skipping."
        return 0
    fi

    local gtf_file="$GTF_DIR/${ASM}_${suffix}.gtf"
    if [[ ! -f "$gtf_file" ]]; then
        local local_gtf="$LOCAL_DIR/$REFERENCE/$ORDER/$DIR_NAME/geneAnnotation.gtf.gz"
        if [[ "$VERSION" == "1" && "$kind" == "gtf" && -n "$LOCAL_DIR" ]]; then
            if [[ ! -f "$local_gtf" ]]; then
                echo "[$asset] WARNING: not found locally: $local_gtf"; return 1
            fi
            echo "[$asset] Extracting from local: $local_gtf"
            gunzip -c "$local_gtf" > "$gtf_file"
            url="local: $local_gtf"
        else
            echo "[$asset] Downloading: $url"
            if ! wget -q --no-check-certificate -c "$url" -O "${gtf_file}.gz"; then
                echo "[$asset] WARNING: download failed for $ASM"; rm -f "${gtf_file}.gz"; return 1
            fi
            gunzip -f "${gtf_file}.gz"
        fi
    else
        echo "[$asset] Using existing local file: $gtf_file"
    fi

    echo "[$asset] Registering in refgenie ..."
    if ! register_gtf_asset "$REFGENIE_NAME" "$asset" "$gtf_file"; then
        echo "[$asset] WARNING: refgenie registration failed for $ASM"; return 1
    fi
    if [[ "$GTF_COPIED" == true && "$KEEP_FILES" == false ]]; then
        rm -f "$gtf_file"
        echo "[$asset] Removed download $gtf_file (copy lives in refgenie)"
    elif [[ "$GTF_COPIED" == false ]]; then
        echo "[$asset] Keeping $gtf_file — refgenie references it directly (no fasta to locate the genome dir)"
    fi
    return 0
}

process_assembly() {
    echo ""
    echo "========================================"
    echo "Processing: $ASM ($SPECIES - $COMMON)  [TOGA v$VERSION, assets: $ASSETS]"
    echo "  Refgenie name: $REFGENIE_NAME"
    echo "  Directory: $DIR_NAME"
    echo "========================================"

    local failed=0

    # ---- fasta ----
    if has_asset "$REFGENIE_NAME" fasta; then
        echo "[fasta] already in refgenie for $REFGENIE_NAME."
    elif [[ "$WANT_FASTA" == true ]]; then
        local fasta_gz="$GENOME_DIR/${ASM}.fa.gz" ok=true
        if [[ ! -f "$fasta_gz" ]]; then
            if [[ "$VERSION" == "2" ]]; then
                fetch_fasta_v2 "$DIR_NAME" "$ASM" "$fasta_gz" || ok=false
            else
                fetch_fasta_v1 "$ASM" "$ACCESSION" "$fasta_gz" || ok=false
            fi
        fi
        if [[ "$ok" == true ]]; then
            echo "[fasta] Building refgenie fasta asset ..."
            if ! refgenie build "${REFGENIE_NAME}/fasta" --files fasta="$fasta_gz" \
                    --genome-description "${SPECIES} (${COMMON}), ${ASSEMBLY_ID}" -R; then
                echo "[fasta] WARNING: refgenie build failed for $ASM (kept $fasta_gz)"
                ((FAILED++)) || true
                return
            fi
            rm -f "$fasta_gz"
        else
            echo "[fasta] Could not obtain fasta for $ASM."
            ((FAILED++)) || true
            return
        fi
    else
        echo "[skip] $REFGENIE_NAME — no fasta in refgenie and 'fasta' not requested (-s)."
        ((SKIPPED++)) || true
        return
    fi

    # ---- annotations ----
    [[ "$WANT_GTF" == true ]] && { add_annotation gtf || failed=1; }
    [[ "$WANT_INT" == true ]] && { add_annotation integrated || failed=1; }

    # ---- metadata ----
    upsert_metadata "$REFGENIE_NAME" "$ASSEMBLY_ID" "$ASM" "$SPECIES" "$COMMON" "$TAXID" "$LINEAGE" "$GENOME_SOURCE"

    if [[ $failed -eq 0 ]]; then ((PROCESSED++)) || true; else ((FAILED++)) || true; fi
    echo "[done] $ASM"
}

selected() {  # selected <assembly>
    [[ "$ALL_ASSEMBLIES" == true ]] && return 0
    [[ ",$SELECT_ASSEMBLIES," == *",$1,"* ]]
}

MATCHED=","

#########################
# TOGA2: iterate over the index
# dir_name format: Species__common_name__HLassembly__accession
# The "Other species names" column can contain tabs, so only the first three
# fields are read and assembly/accession come from dir_name.
#########################
if [[ "$VERSION" == "2" ]]; then
    while IFS=$'\t' read -r DIR_NAME SPECIES COMMON _rest; do
        [[ "$DIR_NAME" == "Directory Name" ]] && continue
        _t="${DIR_NAME#*__*__}"                  # strip Species__common__
        ASM="${_t%%__*}"
        ACCESSION="${_t#*__}"; [[ "$ACCESSION" == "$_t" ]] && ACCESSION=""
        [[ -z "$ASM" ]] && continue
        selected "$ASM" || continue
        MATCHED+="${ASM},"
        # assembly_id: NCBI accession from the directory name, else the HL id (DNA Zoo etc.)
        if [[ "$ACCESSION" =~ $ACC_RE ]]; then ASSEMBLY_ID="$ACCESSION"; else ASSEMBLY_ID="$ASM"; fi
        # taxonomy id / lineage / origin: the 'Other species names' column can hold tabs, so
        # locate the first all-digit field and read the following columns relative to it.
        TAXID=""; LINEAGE=""; ORDER=""; _origin=""
        IFS=$'\t' read -ra _F <<< "${_rest:-}"
        for ((_k=0; _k<${#_F[@]}; _k++)); do
            if [[ "${_F[_k]}" =~ ^[0-9]+$ ]]; then
                TAXID="${_F[_k]}"; LINEAGE="${_F[_k+1]:-}"; _origin="${_F[_k+4]:-}"; break
            fi
        done
        [[ "$_origin" == http* ]] && _origin=""
        if [[ -z "$_origin" && "$ASSEMBLY_ID" =~ $ACC_RE ]]; then _origin="NCBI"; fi
        GENOME_SOURCE="${_origin:+$_origin }(TOGA2 2bit)"
        REFGENIE_NAME="${SPECIES// /_}_TOGA"
        process_assembly
    done < "$LOCAL_TSV"

#########################
# TOGA1: iterate over overview.table.tsv
# columns: Species, Common name, TaxID, Lineage, Assembly name, accession/source, N50s
#########################
else
    declare -A TOGA2_SET
    if [[ -n "$TOGA2_TSV" ]]; then
        [[ -f "$TOGA2_TSV" ]] || die "TOGA2 TSV not found: $TOGA2_TSV"
        while IFS=$'\t' read -r d _r; do
            [[ "$d" == "Directory Name" ]] && continue
            a=$(echo "$d" | awk -F'__' '{print $3}')
            [[ -n "$a" ]] && TOGA2_SET["$a"]=1
        done < <(tr '\r' '\n' < "$TOGA2_TSV" | tr -s '\n')
        echo "Loaded ${#TOGA2_SET[@]} TOGA2 assemblies to exclude."
    fi

    declare -A ORDER_SET
    for o in Afrotheria Carnivora Chiroptera Dermoptera Eulipotyphla Lagomorpha Metatheria Perissodactyla \
             Pholidota Primates Prototheria Rodentia Ruminantia Scandentia Suina Tylopoda Whippomorpha Xenarthra; do
        ORDER_SET["$o"]=1
    done
    extract_order() {
        local part
        IFS=';' read -ra _P <<< "$1"
        for part in "${_P[@]}"; do
            part=$(echo "$part" | xargs)
            if [[ -n "${ORDER_SET[$part]+x}" ]]; then echo "$part"; return; fi
        done
        echo ""
    }

    while IFS=$'\t' read -r SPECIES COMMON TAXID LINEAGE ASM ACCESSION _n50a _n50b; do
        [[ "$SPECIES" == "Species" ]] && continue
        selected "$ASM" || continue
        MATCHED+="${ASM},"
        if [[ -n "$TOGA2_TSV" && -n "${TOGA2_SET[$ASM]+x}" ]]; then
            echo "[skip] $ASM — present in TOGA2 (use -v 2)"; continue
        fi
        ORDER=$(extract_order "$LINEAGE")
        if [[ -z "$ORDER" ]]; then
            echo "[skip] $ASM — could not determine order from lineage: $LINEAGE"
            ((SKIPPED++)) || true; continue
        fi
        DIR_NAME="${SPECIES// /_}__${COMMON// /_}__${ASM}"
        REFGENIE_NAME="${SPECIES// /_}_TOGA_${ASM}"
        # the TOGA1 'accession' column is an NCBI accession, a URL, or free text (e.g. DNA Zoo Consortium)
        if [[ "$ACCESSION" =~ $ACC_RE ]]; then ASSEMBLY_ID="$ACCESSION"; GENOME_SOURCE="NCBI"
        elif [[ "$ACCESSION" == http* || "$ACCESSION" == ftp* ]]; then ASSEMBLY_ID="$ASM"; GENOME_SOURCE="URL"
        else ASSEMBLY_ID="$ASM"; GENOME_SOURCE="$ACCESSION"; fi
        process_assembly
    done < "$LOCAL_TSV"
fi

# Warn about requested assemblies that were not in the index
if [[ -n "$SELECT_ASSEMBLIES" ]]; then
    IFS=',' read -ra _REQ <<< "$SELECT_ASSEMBLIES"
    for a in "${_REQ[@]}"; do
        [[ "$MATCHED" == *",${a},"* ]] || echo "WARNING: assembly '$a' not found in the TOGA v$VERSION index — check the name."
    done
fi

rm -rf "$TMPDIR_BASE"

echo ""
echo "========================================"
echo "Summary: Processed=$PROCESSED, Skipped=$SKIPPED, Failed=$FAILED"
echo "Metadata: $METADATA_FILE"
echo "========================================"
echo "All done!"
