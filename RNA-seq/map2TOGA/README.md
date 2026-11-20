 # Step 1 generate per genome sample infos
 bash generate_info.sh 

 # Step 2 generate run scripts per genome and start pipeline

bash batch_submit.sh

bash /home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/run_rna-seq_pipeline.v2.TOGA.sh

### Problems
1. fasta Gtf missmatches
   *Fix:* rename chromosomes in fasta removing version number 
   fasta: CM016703.1 gtf: CM016703
   included in generate_nf_core_params_toga.sh
2. STAR Index can't be build,too many sequences
    *Fix:* parameter specified in refgenie build command
3. STAR Index and fasta don't match
   *Fix:* instead of renaming the fasta rename the gtf file
4. Some genomes have too many scaffolds still so I removed scaffolds below 1000bp that had no overlap with the gtf
      this was the case for:
       Hydrochoerus hydrochaeris
       Hypopotamus_amphibius
       Dolichotis patagonium



bash run_rna-seq_pipeline.v2.TOGA.sh \
 /home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/sample_lists/Hydrochoerus_hydrochaeris_TOGA_Samples.txt \
 /home/groups/compgen/lwange/Cryozoo_data/sample_info/CGLZOO_RNA.rds \
/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/map2TOGA/Hydrochoerus_hydrochaeris_TOGA \
Hydrochoerus_hydrochaeris_TOGA:main_scaffolds \
"skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/home/groups/compgen/lwange/Cryozoo_data/genomes/kraken/,remove_ribo_rna=true"

bash run_rna-seq_pipeline.v2.TOGA.sh \
 /home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/sample_lists/Canis_lupus_familiaris_TOGA_Samples.txt \
 /home/groups/compgen/lwange/Cryozoo_data/sample_info/CGLZOO_RNA.rds \
/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/map2TOGA/Canis_lupus_familiaris_TOGA_integrated \
Canis_lupus_familiaris_TOGA \
toga2_integrated_gtf \
"skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/home/groups/compgen/lwange/Cryozoo_data/genomes/databases/kraken/core_nt/,remove_ribo_rna=true,ribo_removal_tool=ribodetector"

bash run_rna-seq_pipeline.v2.TOGA.sh \
 /home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/sample_lists/Giraffa_camelopardalis_TOGA_Samples.txt \
 /home/groups/compgen/lwange/Cryozoo_data/sample_info/CGLZOO_RNA.rds \
/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/map2TOGA/Giraffa_camelopardalis_TOGA \
Giraffa_camelopardalis_rothschildi_TOGA \
toga2_gtf \
"skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/home/groups/compgen/lwange/Cryozoo_data/genomes/databases/kraken/core_nt/,remove_ribo_rna=true,ribo_removal_tool=ribodetector"

bash run_rna-seq_pipeline.v2.TOGA.sh \
 /home/groups/compgen/lwange/Cryozoo_data/RNA-seq/map2TOGA/sample_lists/Phacochoerus_africanus_TOGA_Samples.txt \
 /home/groups/compgen/lwange/Cryozoo_data/sample_info/CGLZOO_RNA.rds \
/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/RNA-seq/map2TOGA/Phacochoerus_africanus_TOGA \
Phacochoerus_africanus_TOGA \
toga2_gtf \
"skip_biotype_qc=true,contaminant_screening=kraken2,kraken_db=/home/groups/compgen/lwange/Cryozoo_data/genomes/databases/kraken/core_nt/,remove_ribo_rna=true,ribo_removal_tool=ribodetector"