#!/bin/bash
# Map BB1530, BB1584, BB1585, BB5599 to warthog (Phacochoerus_africanus_TOGA, HLphaAfr1)
# using the TOGA2 integrated annotation.
#
# PREREQUISITE: the toga2_integrated_gtf asset must exist for this genome. Add it first with
#   cd /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes
#   ./scripts/Download_toga_batch.sh -a HLphaAfr1 -s integrated
#
# To resume later: bash Phacochoerus_africanus_TOGA_integrated/run_rna-seq_pipeline_Phacochoerus_africanus_TOGA.sh resume

BASE=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/map2Toga2

bash $BASE/run_rna-seq_pipeline.v2.TOGA2.sh \
 $BASE/sample_lists/Phacochoerus_africanus_TOGA_integrated_Samples.txt \
 /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/CGLZOO_RNA.rds \
 $BASE/Phacochoerus_africanus_TOGA_integrated \
 Phacochoerus_africanus_TOGA \
 toga2_integrated_gtf \
 "skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/databases/kraken/core_nt/,remove_ribo_rna=true,ribo_removal_tool=ribodetector"
