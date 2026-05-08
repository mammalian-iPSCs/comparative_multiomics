#!/usr/bin/env bash

###########
#get fasta
###########
wget -P toga2_downloads/genomes https://github.com/hillerlab/TOGA2/tree/main/test_input/hg38/hg28.2bit
TWOBIT_FILE=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/toga2_downloads/genomes/hg38.2bit
FASTA_GZ=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/toga2_downloads/genomes/hg38.fa.gz

#2bit to fasta
twoBitToFa "$TWOBIT_FILE" /dev/stdout | gzip -c > "$FASTA_GZ"

#add to refgenie
refgenie build "Homo_sapiens_TOGA/fasta" --files fasta="$FASTA_GZ" \
                    --genome-description "Homo_sapiens_TOGA (human), hg38" -R


###########
#get GTF
###########
wget -P toga2_downloads/annotations/ https://raw.githubusercontent.com/hillerlab/TOGA2/main/reference_annotation/hg38/hg38.toga.annotation.gtf.gz
GTF_FILE=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/toga2_downloads/annotations/hg38.toga.annotation.gtf.gz
FASTA_PATH=$(refgenie seek "Homo_sapiens_TOGA/fasta" 2>/dev/null || true)
 GENOME_DATA_DIR=$(dirname "$(dirname "$(dirname "$FASTA_PATH")")")
                GTF_ASSET_DIR="$GENOME_DATA_DIR/toga2_gtf/default"
                mkdir -p "$GTF_ASSET_DIR"
                cp "$GTF_FILE" "$GTF_ASSET_DIR/hg38.gtf"
                refgenie add "Homo_sapiens_TOGA/toga2_gtf" --path "$GTF_ASSET_DIR" -R
