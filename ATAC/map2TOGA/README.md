# ATAC-seq Pipeline - TOGA Mapping

This folder contains scripts and data for running the [nf-core/atacseq](https://nf-co.re/atacseq) pipeline on CryoZoo ATAC-seq samples, mapping reads to species-specific TOGA-projected genome annotations.

## Overview

The workflow processes ATAC-seq data from multiple species by:
1. Generating sample lists per species/genome
2. Batch submitting nf-core/atacseq jobs via SLURM
3. Extracting and combining QC metrics across all runs
4. Building cross-species gene accessibility matrices
5. Performing PCA analysis on promoter accessibility

## Directory Structure

```
map2TOGA/
├── batch_submit.sh                     # Main batch submission script
├── run_atac-seq_pipeline.v1.toga.sh    # SLURM job script for nf-core/atacseq
├── generate_info.sh                    # Generate sample lists from CSV mapping
├── sample_to_genome.csv                # Sample ID to TOGA genome mapping
│
├── sample_lists/                       # Sample list files per genome
│   ├── <Species>_TOGA_Samples1.txt     # Contains sample IDs (one per line)
│   └── ...
│
├── finished/                           # Completed sample lists (moved after run)
│
├── <Species>_TOGA/                     # Output directories per species
│   └── map_2_<Species>_TOGA/           # nf-core/atacseq output
│       ├── bwa/                        # Alignment results
│       ├── multiqc/                    # QC reports
│       └── ...
│
├── analysis/                           # QC extraction and analysis scripts
│   ├── combine_QC.R                    # Extract QC metrics from all runs
│   ├── README_extractmetrics.md        # Documentation for QC extraction
│   └── *.csv                           # Combined QC output files
│
├── build_gene_matrix.R                 # Build cross-species accessibility matrix
├── plot_pca.R                          # PCA visualization script
│
└── Output files:
    ├── gene_accessibility_matrix.csv           # Raw counts matrix
    ├── gene_accessibility_matrix_normalized.csv # CPM normalized matrix
    ├── pca_accessibility.pdf                   # PCA plot (PC1 vs PC2)
    ├── pca_accessibility_pc1_pc3.pdf           # PCA plot (PC1 vs PC3)
    └── pca_coordinates.csv                     # PCA coordinates
```

## Scripts

### 1. `generate_info.sh` - Generate Sample Lists

Creates per-genome sample list files from the master sample-to-genome mapping.

**Usage:**
```bash
./generate_info.sh
```

**Inputs:**
- `sample_to_genome.csv` - CSV mapping animal IDs to TOGA genome names
- `CGLZOO_ATAC.rds` - R data file with full FASTQ information

**Outputs:**
- `sample_lists/<Species>_TOGA_Samples1.txt` - One file per species containing sample IDs

**Calls:**
- `make_sample_lists.R` - R script to parse the mapping and generate lists

---

### 2. `batch_submit.sh` - Batch Job Submission

Iterates over all sample list files and submits SLURM jobs for each species.

**Usage:**
```bash
./batch_submit.sh
```

**Configuration variables:**
- `INPUT_DIR` - Base directory for input/output
- `FASTQ_INFO` - Path to RDS file with FASTQ metadata
- `NF_OPTIONS` - Pipeline options (e.g., `skip_plot_fingerprint=true`)
- `TAG` - Refgenie tag for genome assets

**For each species, calls:**
```bash
sbatch run_atac-seq_pipeline.v1.toga.sh <samples_file> <fastq_info> <output_dir> <refgenie_alias:tag> <nf_options>
```

---

### 3. `run_atac-seq_pipeline.v1.toga.sh` - SLURM Pipeline Runner

Main pipeline execution script. Generates a SLURM job script and submits it.

**Usage:**
```bash
./run_atac-seq_pipeline.v1.toga.sh <selected_samples_file> <full_info_rds_file> <output_directory> <refgenie_alias> [nf_options]
```

**Arguments:**
| Argument | Description |
|----------|-------------|
| `selected_samples_file` | Text file with sample IDs (one per line) |
| `full_info_rds_file` | RDS file with complete FASTQ metadata |
| `output_directory` | Where to write pipeline output |
| `refgenie_alias` | Genome alias in format `genome:tag` |
| `nf_options` | Optional comma-separated pipeline options |

**Pipeline steps:**
1. Generate nf-core sample info sheet (via `generate_sample_info.R`)
2. Generate nf-core params JSON file (via `generate_nf_core_params_toga.sh`)
3. Run nf-core/atacseq with singularity profile

**SLURM settings:**
- Partition: `genD`
- QoS: `marathon`
- Memory: 100G
- CPUs: 1

---

### 4. `build_gene_matrix.R` - Cross-Species Accessibility Matrix

Builds a gene-level accessibility matrix across all species using TOGA-projected gene annotations.

**Usage:**
```bash
Rscript build_gene_matrix.R
```

**Process:**
1. Auto-detects all `*_TOGA` species folders
2. Reads consensus peak counts from each species
3. Joins with HOMER peak annotations
4. Filters to promoter-proximal peaks (within 2kb of TSS)
5. Aggregates counts by gene symbol (from TOGA ENST IDs)
6. Combines all species into a single matrix
7. Filters to genes present in at least 2 species

**Configuration:**
- `base_dir` - Base directory with species folders
- `promoter_distance` - Distance to TSS threshold (default: 2000bp)

**Outputs:**
- `gene_accessibility_matrix.csv` - Raw counts
- `gene_accessibility_matrix_normalized.csv` - CPM normalized counts

---

### 5. `plot_pca.R` - PCA Visualization

Performs PCA on the gene accessibility matrix and creates visualizations.

**Usage:**
```bash
Rscript plot_pca.R
```

**Process:**
1. Loads CPM-normalized accessibility matrix
2. Log2-transforms values (with pseudocount)
3. Filters to top 5000 most variable genes
4. Runs PCA with centering and scaling
5. Parses species and sample IDs from sample names
6. Creates scatter plots colored by species

**Outputs:**
- `pca_accessibility.pdf` - PC1 vs PC2 plot
- `pca_accessibility_pc1_pc3.pdf` - PC1 vs PC3 plot
- `pca_coordinates.csv` - PCA coordinates for all samples

---

### 6. `analysis/combine_QC.R` - QC Metrics Extraction

Extracts and combines QC metrics from all nf-core/atacseq runs.

**Usage:**
```bash
cd analysis/
Rscript combine_QC.R
```

**Extracted metrics:**
- Picard insert size statistics (mean, median, std dev)
- Samtools percent mapped
- MACS2 FRiP scores
- MACS2 peak counts
- HOMER peak annotation distribution
- featureCounts statistics
- TSS enrichment (calculated from deeptools profile)

**Outputs:**
- `combined_atacseq_qc_metrics.csv` - Summary QC metrics per sample
- `insert_size_distributions.csv` - Raw insert size distributions
- `tss_profile_distributions.csv` - TSS profile data

---

## Input Files

### `sample_to_genome.csv`

Maps animal IDs to their corresponding TOGA genome:

```csv
animal_ID,genome_TOGA
A353,Procavia_capensis_TOGA
A422,Mustela_putorius_TOGA
A81,Callithrix_jacchus_TOGA
...
```

### Sample List Files (`sample_lists/*.txt`)

Simple text files with sample IDs, one per line:

```
BB1613
BB1610
```

---

## Workflow

### Running the Full Pipeline

```bash
# 1. Generate sample lists from mapping file
./generate_info.sh

# 2. Submit batch jobs for all species
./batch_submit.sh

# 3. (After jobs complete) Extract QC metrics
cd analysis/
Rscript combine_QC.R

# 4. Build cross-species accessibility matrix
cd ..
Rscript build_gene_matrix.R

# 5. Run PCA analysis
Rscript plot_pca.R
```

### Resuming Failed Jobs

The pipeline supports resumption. To resume a failed job:

```bash
cd <Species>_TOGA/
bash run_atac-seq_pipeline_<Species>_TOGA.sh resume
```

---

## Dependencies

### Software
- Nextflow
- Singularity
- SLURM workload manager
- nf-core/atacseq pipeline
- Refgenie (for genome assets)

### R Packages
- tidyverse
- (jsonlite - for some QC extraction)

---

## Notes

- Each species maps to a TOGA-projected genome with standardized gene annotations
- Gene symbols from TOGA (format: `ENST00000397147.NCF4.104`) allow cross-species comparison
- The pipeline uses broad peak calling mode (MACS2)
- MultiQC reports are generated for each species run

---

## Related Documentation

For detailed information on QC metrics extraction, see:
- [analysis/README_extractmetrics.md](analysis/README_extractmetrics.md)
