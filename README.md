# Comparative Multiomics preprocessing Workflow

## Overview 

![Workflow showing the general preprocesing startegy](processing_workflow.drawio.png)
This repository contains scripts to process high throughput sequencing data from different molecular assays using standardized nf-core pipelines and refgenie to manage the high number of genomes and annotations. TOGA genome annotations are either downloaded from the [Hiller Lab server](https://genome.senckenberg.de//download/TOGA/) or generated from scratch using TOGA.


## BasicQC pipeline
Initial quality control (QC) for raw sequencing data using a Nextflow pipeline.

- **Input**: Sample sheet CSV with sample IDs and FASTQ file paths
- **Tools**: [FastQC](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/), [FastQ Screen](https://www.bioinformatics.babraham.ac.uk/projects/fastq_screen/), [Kraken2](https://ccb.jhu.edu/software/kraken2/) (mtDNA species ID), sex-marker and XIST-based sex determination (RNA-seq), rRNA screening (SortMeRNA / RiboDetector + Kraken2), [MultiQC](https://multiqc.info/)
- **Output**: MultiQC reports (HTML/summary tables)

**Usage example:**
```bash
nextflow run /Users/lucas/scratch/lwange/nf-basicqc/main.nf \
    --input samplesheet.csv \
    --outdir results \
    -profile slurm
```

For more information see the [nf-basicqc repository](https://github.com/lewange/nf-basicqc) or [BasicQC/nf-basicqc](BasicQC/nf-basicqc)  


## ATAC-seq
ATAC-seq data is processed using [nf-core/atacseq](https://nf-co.re/atacseq). The general strategy is to run the pipeline once per species: a wrapper script generates a per-species SLURM job that builds the nf-core samplesheet and parameter file (fetching genome paths from refgenie) and then submits the nf-core run. This way all species can be processed in parallel with one `sbatch` call per genome.

See [ATAC/README.md](ATAC/README.md) for usage details.

---

## RNA-seq
RNA-seq data is processed using [nf-core/rnaseq](https://nf-co.re/rnaseq), following the same per-species strategy as ATAC-seq. The wrapper script generates a SLURM job per genome that builds the samplesheet and parameter file from refgenie assets (fasta, GTF, pre-built STAR index, ERCC spike-in) and launches the nf-core pipeline.

See [RNA-seq/README.md](RNA-seq/README.md) for usage details.

---

## Liftover chains (nf-LO)
Pairwise liftover chains are built with [nf-LO](https://github.com/hillerlab/make_lastz_chains) on SLURM; wrappers and notes are in
[genomes/chains/nf_LO/](genomes/chains/nf_LO/README.md). Chain files and run folders are git-ignored.
**Check the strands:** the nf-LO lastz presets `near`, `medium` and `far` set `B=0` (forward strand only), and GSAlign was seen to lose
reverse strands as well, so inversions are lost. Use `run_gorilla_Susie3_to_T2T_lastz.sh` (lastz `near` scoring with `--strand=both`) as the template.

---

## Genomes
This repository uses [refgenie](http://refgenie.databio.org/) to manage genome references.  
See [genomes/README.md](genomes/README.md) for instructions on how to download and add genomes and assets.
Genomes and TOGA1/TOGA2/TOGA2-integrated annotations are added with one script, `genomes/scripts/Download_toga.sh` (batch wrapper: `Download_toga_batch.sh`); the old scripts are in `genomes/scripts/legacy/`. `genomes/genome_metadata.tsv` records every genome and is synced to Google Sheets by `genomes/update_genome_list.sh`.

SLURM: jobs up to 12 h use partition `research`, longer ones `research_long` (no `genD`, no QOS).
The available genomes are listed below and updated automatically:  

<!-- GENOMES_START -->
## Available Genomes
```
                                                    Local refgenie assets                                                    
                                     Server subscriptions: http://refgenomes.databio.org                                     
┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┳━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
┃ genome                                                     ┃ assets                                                       ┃
┡━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━╇━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┩
│ Aepyceros_melampus_TOGA                                    │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Ailuropoda_melanoleuca_TOGA                                │ fasta, toga2_gtf                                             │
│ Anolis_carolinensis_NCBI                                   │ fasta, bowtie2_index, gencode_gtf                            │
│ Bombina_bombina_NCBI                                       │ fasta, bowtie2_index                                         │
│ Bos_grunniens_TOGA                                         │ fasta, toga_gtf, toga2_integrated_gtf                        │
│ Bos_taurus_NCBI                                            │ fasta, bowtie2_index, gencode_gtf                            │
│ Bos_taurus_TOGA                                            │ fasta, toga2_gtf                                             │
│ Callithrix_jacchus_NCBI, Callithrix_jacchus_TOGA_HLcalJac5 │ fasta, bowtie2_index, gencode_gtf                            │
│ Callithrix_jacchus_TOGA                                    │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Canis_lupus_familiaris_TOGA                                │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Canis_lupus_NCBI                                           │ fasta, bowtie2_index                                         │
│ Caretta_caretta_NCBI                                       │ fasta, bowtie2_index                                         │
│ Diceros_bicornis_minor_TOGA                                │ fasta, toga2_gtf                                             │
│ Dolichotis_patagonum_TOGA                                  │ fasta, star_index, toga_gtf, toga2_integrated_gtf            │
│ EBV                                                        │ fasta                                                        │
│ Elephas_maximus_indicus_TOGA                               │ fasta, toga2_gtf                                             │
│ Equus_caballus_NCBI                                        │ fasta, star_index, bowtie2_index, gencode_gtf                │
│ Equus_quagga_TOGA                                          │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Equus_burchellii_quagga_TOGA                               │ fasta, toga_gtf                                              │
│ ercc                                                       │ fasta, bowtie2_index                                         │
│ Gallus_gallus_NCBI                                         │ fasta, bowtie2_index                                         │
│ GorGor1                                                    │ fasta, bowtie2_index                                         │
│ Gorilla_gorilla_T2Tv2                                      │ fasta, gencode_gtf                                           │
│ Gorilla_gorilla_TOGA                                       │ fasta, toga2_gtf, toga_gtf, toga2_integrated_gtf             │
│ Heterocephalus_glaber_TOGA                                 │ fasta, toga2_gtf                                             │
│ hg38                                                       │ fasta, gencode_gtf                                           │
│ Hippopotamus_amphibius_TOGA                                │ fasta, toga_gtf                                              │
│ Hydrochoerus_hydrochaeris_TOGA                             │ fasta, star_index, toga_gtf                                  │
│ Hylobates_moloch_TOGA                                      │ fasta, toga2_gtf                                             │
│ Hystrix_cristata_TOGA                                      │ fasta, toga_gtf                                              │
│ Loxodonta_africana_NCBI                                    │ fasta, bowtie2_index, star_index, gencode_gtf                │
│ Loxodonta_africana_TOGA                                    │ toga_gtf, toga2_integrated_gtf                               │
│ Lutra_lutra_TOGA                                           │ fasta, toga_gtf, toga2_integrated_gtf                        │
│ Macaca_fascicularis_TOGA                                   │ fasta, toga2_gtf                                             │
│ Macaca_mulatta_TOGA                                        │ fasta, toga2_gtf                                             │
│ mm10                                                       │ fasta, gencode_gtf                                           │
│ Monodelphis_domestica_TOGA                                 │ fasta, toga2_gtf                                             │
│ Muntiacus_reevesi_TOGA                                     │ fasta, toga_gtf                                              │
│ Mus_musculus_TOGA                                          │ fasta, toga2_gtf                                             │
│ Mustela_putorius_furo_TOGA                                 │ fasta, toga2_gtf                                             │
│ Mustela_putorius_TOGA                                      │ fasta, star_index, toga_gtf                                  │
│ Notamacropus_eugeni_NCBI                                   │ fasta, bowtie2_index                                         │
│ Oryctolagus_cuniculus_TOGA                                 │ fasta, star_index, toga_gtf                                  │
│ Pan_paniscus_TOGA                                          │ fasta, toga2_gtf                                             │
│ Pan_troglodytes_T2Tv2, Pan_troglodytes_NCBI                │ fasta, bowtie2_index, star_index, gencode_gtf                │
│ Pan_troglodytes_TOGA                                       │ fasta, star_index, toga2_gtf, toga_gtf, toga2_integrated_gtf │
│ Panthera_leo_NCBI                                          │ fasta, bowtie2_index, star_index, gencode_gtf                │
│ Panthera_leo_TOGA                                          │ fasta, star_index, toga_gtf                                  │
│ Panthera_tigris_altaica_TOGA                               │ fasta, star_index, toga_gtf                                  │
│ Papio_anubis_TOGA                                          │ fasta, star_index, toga_gtf                                  │
│ Pongo_abelii_T2Tv2                                         │ fasta, gencode_gtf                                           │
│ Pongo_abelii_TOGA                                          │ fasta, toga2_gtf                                             │
│ Pongo_pygmaeus_T2Tv2, Pongo_pygmaeus_NCBI                  │ fasta, gencode_gtf                                           │
│ Pongo_pygmaeus_TOGA                                        │ fasta, star_index, toga_gtf, toga2_gtf, toga2_integrated_gtf │
│ Rhinolophus_ferrumequinum_TOGA                             │ fasta, toga2_gtf                                             │
│ Sus_scrofa_TOGA                                            │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Symphalangus_syndactylus_TOGA                              │ fasta, toga2_gtf                                             │
│ Zalophus_californianus_TOGA                                │ fasta, star_index, toga_gtf                                  │
│ Giraffa_camelopardalis_rothschildi_TOGA                    │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Procavia_capensis_TOGA                                     │ fasta, toga2_gtf, toga_gtf                                   │
│ Homo_sapiens_TOGA                                          │ fasta, toga2_gtf                                             │
│ Equus_asinus_TOGA                                          │ fasta, toga2_gtf                                             │
│ Equus_caballus_TOGA                                        │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Phacochoerus_africanus_TOGA                                │ fasta, toga2_gtf, toga2_integrated_gtf                       │
│ Equus_caballus_TOGA_equCab3                                │ fasta, toga_gtf                                              │
│ Macaca_nemestrina_TOGA                                     │ fasta, toga2_gtf                                             │
│ Mandrillus_sphinx_TOGA                                     │ fasta, toga2_integrated_gtf                                  │
│ Oryx_dammah_TOGA                                           │ fasta, toga2_integrated_gtf                                  │
│ Miopithecus_talapoin_TOGA                                  │ fasta, toga2_integrated_gtf                                  │
│ Canis_lupus_TOGA                                           │ fasta, toga2_integrated_gtf                                  │
│ Ceratotherium_simum_simum_TOGA                             │ fasta, toga2_integrated_gtf                                  │
│ Elaphurus_davidianus_TOGA                                  │ fasta, toga2_integrated_gtf                                  │
│ Ateles_hybridus_TOGA                                       │ fasta, toga2_integrated_gtf                                  │
│ Bison_bonasus_TOGA                                         │ fasta, toga2_integrated_gtf                                  │
│ Papio_hamadryas_TOGA                                       │ fasta, toga2_integrated_gtf                                  │
│ Loxodonta_africana_TOGA                                    │ fasta, toga2_integrated_gtf                                  │
└────────────────────────────────────────────────────────────┴──────────────────────────────────────────────────────────────┘
                                    use refgenie list -g <genome> for more detailed view                                     
```
