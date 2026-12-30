# ATAC-seq Processing

ATAC-seq data is processed using the [nf-core/atacseq](https://nf-co.re/atacseq) pipeline. Genome references and indices are managed via [refgenie](http://refgenie.databio.org/).

## Usage

```bash
sbatch run_atac-seq_pipeline.v1.sh \
    <selected_samples_file> \
    <full_info_rds_file> \
    <output_directory> \
    <refgenie_alias> \
    [nf_options]
```

| Argument | Description |
|---|---|
| `selected_samples_file` | Text file listing sample IDs to process |
| `full_info_rds_file` | RDS file with full sample metadata (e.g. `CGLZOO_02.rds`) |
| `output_directory` | Directory where results and intermediate files are written |
| `refgenie_alias` | Refgenie genome alias (e.g. `Panthera_leo`; use `alias:tag` for TOGA genomes) |
| `nf_options` | Optional extra nf-core parameters as comma-separated `key=value` pairs |

**Example:**
```bash
sbatch run_atac-seq_pipeline.v1.sh \
    Samples_map2Panthera_leo.txt \
    /path/to/CGLZOO_02.rds \
    /path/to/ATAC/map2Panthera_leo \
    Panthera_leo
```

## Pipeline steps

1. **Sample sheet generation** (`scripts/generate_sample_info.R`) — reads the sample list and RDS metadata, writes `pipeline_info.csv` for nf-core input.
2. **Parameter file generation** (`scripts/generate_nf_core_params.sh` / `generate_nf_core_params_toga.sh`) — queries refgenie for fasta and GTF paths, auto-detects the mitochondrial chromosome name from COX1 and CYTB entries in the GTF, and writes `nf_core_params.json`.
3. **nf-core/atacseq run** — submitted as a SLURM job using singularity, reading parameters from `nf_core_params.json`.

## Refgenie assets used

| Asset | HQ genomes | TOGA genomes |
|---|---|---|
| `fasta` | yes | yes |
| `gencode_gtf` | yes | — |
| `toga_gtf` | — | yes (TOGA1) |
| `toga2_gtf` | — | yes (TOGA2) |
| `toga2_integrated_gtf` | — | yes (TOGA2 integrated) |

## TOGA2 / integrated annotations (`map2Toga2/`)

`map2Toga2/run_atac-seq_pipeline.v1.TOGA2.sh` takes an extra GTF argument (`toga2_gtf` or `toga2_integrated_gtf`) and calls
`scripts/generate_nf_core_params_toga2.sh`, which seeks the GTF from the refgenie asset directory, checks that fasta and GTF
contigs match, and detects the mitochondrial contig from COX1/CYTB.

- `map2Toga2/run_Pan_troglodytes_TOGA2_integrated.sh` — chimp (BB1593, BB1600), with `skip_plot_fingerprint`, `skip_plot_profile`, `keep_mito`.
- The integrated chimp GTF has no chrM, so `mito_name` stays empty and no mitochondrial fraction is reported.

**Environment:** the launcher pins `NXF_VER=24.10.5` (Nextflow 26.x rejects the pipeline's `def check_max(...)` config)
and loads `Java/21.0.8` *after* `module load R`, which otherwise swaps Java back to 25 ("Unsupported class file major version 69").

### Submitting runs

Use the shared submitter in the repository root instead of writing one wrapper per species:

```bash
bash submit_map2toga.sh -n                      # list what is ready
bash submit_map2toga.sh -a atac                  # submit all ready atac runs
bash submit_map2toga.sh -a atac -g Oryx_dammah   # a single genome
```

It picks up `map2Toga2/sample_lists/<Genome>_TOGA_Samples.txt`, skips genomes without `toga2_integrated_gtf` or with an existing
output folder (`-f` overrides), and holds the per-assay nf-core options. The older per-species wrappers are no longer needed for new runs.
