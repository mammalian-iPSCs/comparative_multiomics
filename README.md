# Comparative Multiomics preprocessing Workflow

## Overview 

![Workflow showing the general preprocesing startegy](processing_workflow.drawio.png)
This repository contains scripts to process high throughput sequencing data from different molecular assays using standardized nf-core pipelines and refgenie to manage the high number of genomes and annotations. TOGA genome annotations are either downloaded from the [Hiller Lab server](https://genome.senckenberg.de//download/TOGA/) or generated from scratch using TOGA.


## BasicQC pipeline
Initial quality control (QC) for raw sequencing data using a Nextflow pipeline.

- **Input**: Sample sheet CSV with sample IDs and FASTQ file paths
- **Tools**: [FastQC](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/), [FastQ Screen](https://www.bioinformatics.babraham.ac.uk/projects/fastq_screen/), [Kraken2](https://ccb.jhu.edu/software/kraken2/), [MultiQC](https://multiqc.info/)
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

## Genomes
This repository uses [refgenie](http://refgenie.databio.org/) to manage genome references.  
See [genomes/README.md](genomes/README.md) for instructions on how to download and add genomes and assets.
The available genomes are listed below and updated automatically:  

<!-- GENOMES_START -->
## Available Genomes
```
                              Local refgenie assets                               
               Server subscriptions: http://refgenomes.databio.org                
┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┳━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
┃ genome                         ┃ assets                                        ┃
┡━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━╇━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┩
│ hg38                           │ fasta, gencode_gtf, toga2_gtf                 │
│ mm10                           │ fasta, gencode_gtf                            │
│ EBV                            │ fasta                                         │
│ Pan_troglodytes_T2Tv2          │ fasta, bowtie2_index, star_index, gencode_gtf │
│ GorGor1                        │ fasta, bowtie2_index                          │
│ ercc                           │ fasta, bowtie2_index                          │
│ Bos_taurus_NCBI                │ fasta, bowtie2_index, star_index, gencode_gtf │
│ Callithrix_jacchus_NCBI        │ fasta, bowtie2_index, star_index, gencode_gtf │
│ Gallus_gallus_NCBI             │ fasta, bowtie2_index, star_index              │
│ Notamacropus_eugeni_NCBI       │ fasta, bowtie2_index                          │
│ Anolis_carolinensis_NCBI       │ fasta, bowtie2_index, star_index, gencode_gtf │
│ Panthera_leo_NCBI              │ fasta, bowtie2_index, star_index, gencode_gtf │
│ Caretta_caretta_NCBI           │ fasta, bowtie2_index, star_index              │
│ Bombina_bombina_NCBI           │ fasta, bowtie2_index                          │
│ Loxodonta_africana_NCBI        │ fasta, bowtie2_index, star_index, gencode_gtf │
│ Equus_caballus_NCBI            │ fasta, star_index, bowtie2_index, gencode_gtf │
│ Canis_lupus_NCBI               │ fasta, bowtie2_index, star_index              │
│ Pongo_pygmaeus_T2Tv2           │ fasta, gencode_gtf                            │
│ Panthera_tigris_TOGA           │ fasta, star_index                             │
│ Lutra_lutra_TOGA               │ fasta, star_index                             │
│ Mustela_putorius_TOGA          │ fasta, star_index                             │
│ Equus_caballus_TOGA            │ fasta, star_index                             │
│ Bos_grunniens_TOGA             │ fasta, star_index                             │
│ Muntiacus_reevesi_TOGA         │ fasta, star_index                             │
│ Callithrix_jacchus_TOGA        │ toga2_gtf                                     │
│ Panthera_leo_TOGA              │ fasta, star_index                             │
│ Papio_anubis_TOGA              │ fasta, star_index                             │
│ Oryctolagus_cuniculus_TOGA     │ fasta, star_index                             │
│ Hydrochoerus_hydrochaeris_TOGA │ fasta, star_index                             │
│ Zalophus_californianus_TOGA    │ fasta, star_index                             │
│ Hippopotamus_amphibius_TOGA    │ fasta, star_index                             │
│ Procavia_capensis_TOGA         │ toga2_gtf                                     │
│ Dolichotis_patagonum_TOGA      │ fasta, star_index                             │
│ Pan_troglodytes_TOGA           │ fasta, star_index, toga2_gtf                  │
│ Pongo_pygmaeus_TOGA            │ fasta, star_index                             │
│ Loxodonta_africana_TOGA        │ fasta, star_index                             │
│ Gorilla_gorilla_TOGA           │ fasta, star_index, toga2_gtf                  │
│ Equus_quagga_TOGA1             │ fasta, star_index                             │
│ Hystrix_cristata_TOGA          │ fasta, star_index                             │
│ Gorilla_gorilla_T2Tv2          │ fasta, gencode_gtf                            │
│ Pongo_abelii_T2Tv2             │ fasta, gencode_gtf                            │
│ Aepyceros_melampus_TOGA        │ fasta, toga2_gtf                              │
│ Diceros_bicornis_minor_TOGA    │ fasta, toga2_gtf                              │
│ Mus_musculus_TOGA              │ fasta, toga2_gtf                              │
│ Pan_paniscus_TOGA              │ fasta, toga2_gtf                              │
│ Rhinolophus_ferrumequinum_TOGA │ fasta, toga2_gtf                              │
│ Sus_scrofa_TOGA                │ fasta, toga2_gtf                              │
│ Mustela_putorius_furo_TOGA     │ fasta, toga2_gtf                              │
│ Heterocephalus_glaber_TOGA     │ fasta, toga2_gtf                              │
│ Bos_taurus_TOGA                │ fasta, toga2_gtf                              │
│ Pongo_abelii_TOGA              │ fasta, toga2_gtf                              │
│ Symphalangus_syndactylus_TOGA  │ fasta, toga2_gtf                              │
│ Macaca_fascicularis_TOGA       │ fasta, toga2_gtf                              │
│ Elephas_maximus_indicus_TOGA   │ fasta, toga2_gtf                              │
│ Monodelphis_domestica_TOGA     │ fasta, toga2_gtf                              │
│ Equus_quagga_TOGA              │ fasta, toga2_gtf                              │
│ Macaca_mulatta_TOGA            │ fasta, toga2_gtf                              │
│ Canis_lupus_familiaris_TOGA    │ fasta, toga2_gtf                              │
│ Ailuropoda_melanoleuca_TOGA    │ fasta, toga2_gtf                              │
│ Hylobates_moloch_TOGA          │ fasta, toga2_gtf                              │
│ Callithrix_jacchus_TOGA        │ fasta, toga2_gtf                              │
└────────────────────────────────┴───────────────────────────────────────────────┘
               use refgenie list -g <genome> for more detailed view               
```
