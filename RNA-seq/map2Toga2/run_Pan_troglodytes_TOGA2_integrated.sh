#!/bin/bash
# Map BB1545 and BB1550 to chimp (Pan_troglodytes_TOGA, HLpanTro7) using the TOGA2 integrated annotation.
# Run on the cluster login node: submits a SLURM job that builds the samplesheet/params, then runs nf-core/rnaseq.
# To resume later: bash <generated run script> resume

BASE=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/map2Toga2

bash $BASE/run_rna-seq_pipeline.v2.TOGA2.sh \
 $BASE/sample_lists/Pan_troglodytes_TOGA_integrated_Samples.txt \
 /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/CGLZOO_RNA.rds \
 $BASE/Pan_troglodytes_TOGA_integrated \
 Pan_troglodytes_TOGA \
 toga2_integrated_gtf \
 "skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/databases/kraken/core_nt/,remove_ribo_rna=true,ribo_removal_tool=ribodetector"
