# RNA-seq Processing

RNA-seq data is processed using the [nf-core/rnaseq](https://nf-co.re/rnaseq) pipeline. Genome references and indices are managed via [refgenie](http://refgenie.databio.org/).

ERCC spike-in sequences are included in all runs via `refgenie seek ercc/fasta`.

## Usage

```bash
sbatch run_rna-seq_pipeline.v2.sh \
    <selected_samples_file> \
    <full_info_rds_file> \
    <output_directory> \
    <refgenie_alias> \
    [nf_options]
```

| Argument | Description |
|---|---|
| `selected_samples_file` | Text file listing sample IDs to process |
| `full_info_rds_file` | RDS file with full sample metadata (e.g. `CGLZOO_RNA.rds`) |
| `output_directory` | Directory where results and intermediate files are written |
| `refgenie_alias` | Refgenie genome alias (e.g. `Panthera_leo`; use `alias:tag` for TOGA genomes) |
| `nf_options` | Optional extra nf-core parameters as comma-separated `key=value` pairs |

**Example:**
```bash
sbatch run_rna-seq_pipeline.v2.sh \
    Samples_map2Bos_taurus.txt \
    /path/to/CGLZOO_RNA.rds \
    /path/to/RNA-seq/Batch1_HQ_Genomes/map2Bos_taurus \
    Bos_taurus
```

## Pipeline steps

1. **Sample sheet generation** (`scripts/generate_sample_info.R`) — reads the sample list and RDS metadata, writes `pipeline_info.csv` for nf-core input.
2. **Parameter file generation** (`scripts/generate_nf_core_params.sh` / `generate_nf_core_params_toga.sh`) — queries refgenie for fasta, GTF, and pre-built STAR index paths, adds the ERCC spike-in fasta, and writes `nf_core_params.json`.
3. **nf-core/rnaseq run** — submitted as a SLURM job (partition `research`, or `research_long` for runs over 12 h) using singularity, reading parameters from `nf_core_params.json`.

## Refgenie assets used

| Asset | HQ genomes | TOGA genomes |
|---|---|---|
| `fasta` | yes | yes |
| `gencode_gtf` | yes | — |
| `toga_gtf` | — | yes (TOGA1) |
| `toga2_gtf` | — | yes (TOGA2) |
| `toga2_integrated_gtf` | — | yes (TOGA2 integrated) |
| `star_index` | yes | yes |
| `ercc/fasta` (spike-in) | yes | yes |

## TOGA2 / integrated annotations (`map2Toga2/`)

`run_rna-seq_pipeline.v2.TOGA2.sh` is the TOGA2 version of the launcher. It takes an additional GTF argument
(refgenie asset name: `toga2_gtf` or `toga2_integrated_gtf`). Per-species wrappers hold the settings for one run:

- `run_Pan_troglodytes_TOGA2_integrated.sh` — chimp (BB1545, BB1550)
- `run_Phacochoerus_africanus_TOGA2_integrated.sh` — warthog (BB1530, BB1584, BB1585, BB5599); needs the `HLphaAfr1` integrated GTF in refgenie first

Sample lists are in `map2Toga2/sample_lists/`. Run folders, logs and `*_chroms*.txt` check files are git-ignored.
The integrated annotation must be downloaded first, see [genomes/README.md](../genomes/README.md).

### Submitting runs

Use the shared submitter in the repository root instead of writing one wrapper per species:

```bash
bash submit_map2toga.sh -n                      # list what is ready
bash submit_map2toga.sh -a rna                  # submit all ready rna runs
bash submit_map2toga.sh -a rna -g Oryx_dammah   # a single genome
```

It picks up `map2Toga2/sample_lists/<Genome>_TOGA_Samples.txt`, skips genomes without `toga2_integrated_gtf` or with an existing
output folder (`-f` overrides), and holds the per-assay nf-core options. The older per-species wrappers are no longer needed for new runs.

### Genomes with very many scaffolds (STAR index)

STAR reserves memory per scaffold, so assemblies with hundreds of thousands of contigs (e.g. *Miopithecus talapoin*, 651,022) need
more than 460 GB with the default bin size. Two measures, in this order:

1. **Retry with a smaller bin size.** The cluster config retries `STAR_GENOMEGENERATE` on exit 104/137/140/143 and adds
   `--genomeChrBinNbits 12` from the second attempt. To use it from the start, pass `star_chr_bin_nbits=12` in the nf options.
2. **Drop small, unannotated contigs** with `scripts/filter_small_contigs.sh <fasta> <gtf> <outdir> [name]`. A contig is kept if it
   is at least `MIN_LEN` (default 10 kb) long or carries any GTF feature; it writes `<name>.filtered.fa` and
   `<name>.dropped_contigs.tsv`. It is **off by default** (`MAX_CONTIGS=0`) because it removes sequence: for *Miopithecus*
   10 kb drops 10.6% of the bases (651,022 -> about 2,200 contigs). Enable it for one genome with
   `MAX_CONTIGS=20000 bash submit_map2toga.sh -g Miopithecus_talapoin`. When the filter runs, the refgenie `star_index` is not used.

Known issue: the refgenie `star_index` assets hold only compressed `Genome.gz`/`SA.gz`, which STAR cannot read
(`could not open genome file`). Remove the `star_index` line from `nf_core_params.json` to let the pipeline build the index.

### rRNA removal (RIBODETECTOR): CPU or GPU

The nf-core step `FASTQ_REMOVE_RRNA:RIBODETECTOR` is the slowest step on CPU. Both modes are configured in `cnag_rna-seq.config`
(on the cluster, outside this repository, because it holds an access token):

| | CPU (default) | GPU (`use_gpu_ribodetector=true`) |
|---|---|---|
| Resources | 32 cores, 72 GB | 16 cores (32 Slurm CPUs on 2-thread nodes), 72 GB, 1 GPU |
| Partition | `research`, then `research_long` on retry | `sp_gpus_spec` (set `ribodetector_gpu_partition` to change) |
| `ext.args` | `--chunk_size 1024` | `--chunk_size 256 -m 20` |
| Retries | 1 (time doubles to 24 h) | 3 (the partition is preemptible) |

Details that cost time to find out:

- On GPU, RiboDetector's `-m` is **GPU memory in GB** and sets the batch size. The nf-core module passes the task RAM (72), which gives a
  batch of 32768 reads and a CUDA out-of-memory error on the 24 GB cards. `-m 20` (given later, so it wins) gives a batch of 8192.
- The partition has to be set through the process `queue`, not `--partition` in `clusterOptions`. Nextflow polls `squeue -p <queue>`; a job
  on another partition is invisible to it, gets marked "terminated for an unknown reason" while still running, and is resubmitted.
- `--threads-per-core 1` on nodes with 2 threads per core makes Slurm allocate twice the requested CPUs.
- Do not change `cpus` mid-run: it is part of the script (`-t`) and therefore of the `-resume` hash.
- A task Nextflow has given up on has no cache entry; `-resume` cannot adopt its work directory.
- `sp_gpu_l40s` is restricted to other groups; `sp_gpus_spec` works for `g_collabs`.

Measured: *Miopithecus* BB5585, 250.8M read pairs, 3 h 14 min on one RTX 6000 (0.41% rRNA). No like-for-like CPU timing yet.
The GPU mode is opt-in: add `use_gpu_ribodetector=true` to `RNA_OPTIONS` in `submit_map2toga.sh`.
