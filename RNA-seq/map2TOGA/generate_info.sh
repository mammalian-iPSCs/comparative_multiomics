#!/bin/bash

SAMPLES=/home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/sample_to_genome.csv
FASTQ_LIST=/home/groups/compgen/lwange/Cryozoo_data/CGLZOO_RNA.rds

module load R

Rscript /home/groups/compgen/lwange/Cryozoo_data/RNA-seq/scripts/make_sample_lists.R $SAMPLES $FASTQ_LIST