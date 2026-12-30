#!/bin/bash
# ATAC-seq: map BB1593 and BB1600 to chimp (Pan_troglodytes_TOGA, HLpanTro7) with the TOGA2 integrated annotation.
# Submits a SLURM job that builds samplesheet/params, then runs nf-core/atacseq.
# To resume: bash Pan_troglodytes_TOGA_integrated/run_atac-seq_pipeline_Pan_troglodytes_TOGA.sh resume

BASE=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/ATAC/map2Toga2

bash $BASE/run_atac-seq_pipeline.v1.TOGA2.sh \
 $BASE/sample_lists/Pan_troglodytes_TOGA_integrated_Samples.txt \
 /scratch_isilon/groups/compgen/data/Illumina_CryoZoo/CGLZOO_ATAC.rds \
 $BASE/Pan_troglodytes_TOGA_integrated \
 Pan_troglodytes_TOGA \
 toga2_integrated_gtf \
 "skip_plot_fingerprint=true,skip_plot_profile=true,keep_mito=true"
