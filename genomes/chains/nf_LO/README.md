# Chain files with nf-LO

`run_LO_pipeline.sh` builds a chain between two genome FASTAs with [nf-LO](https://github.com/evotools/nf-LO).
The chain lifts coordinates **from source to target**.

## Usage

```bash
sbatch run_LO_pipeline.sh <source.fa[.gz]> <target.fa[.gz]> <output_directory> [distance] [nf_options]
```

| | `gsalign` (default) | `lastz` (`ALIGNER=lastz`) |
|---|---|---|
| Use for | two assemblies of the same species | different species |
| `distance` | `same` (default), `near`, `medium`, `far` | `near` (default), `medium`, `far`, `primate` |
| Fragmentation | none, whole genomes | `tgtSize=10000000,srcSize=30000000,tgtOvlp=100000,srcOvlp=0` |
| Sequence filter (`MIN_LEN`) | 0, keep everything | 1 Mb, if a genome has more than 100 sequences |

- `nf_options` are extra nf-LO parameters as comma-separated `key=value`. Giving any replaces the
  default chunk sizes, so repeat those for `lastz`.
- The result is in `<output_directory>/chainnet/liftover.chain`.
- To resume a failed run, resubmit the generated job script:
  `sbatch <output_directory>/run_LO_pipeline_<name>.sh`
- Cluster resources are set in `/scratch_isilon/groups/compgen/lwange/singularity/liftover/LO.config`
  (override with `LO_CONFIG=`). The GSAlign job gets 32 CPUs and 200 GB in `research_long`.

## Check the strands

**The `lastz` presets `near`, `medium` and `far` set `B=0`, which searches the forward strand only.**
The run finishes without errors, but the chain has no reverse-strand (inverted) alignments.
`primate` searches both strands.

GSAlign (`same`) had the same effect in the gorilla Susie3 to T2T run: 25 reverse-strand chains against
1,320 with `lastz --strand=both`. The cause is not traced, so do not use GSAlign for same-species chains
without checking the strands. In that run it left most of one inverted chromosome pair unaligned
(Susie3 `LT578324.1` to T2T `CM055446.2`: 16% instead of 91%).

To get both strands from `lastz` at the `near` settings, pass them with `custom` (see
`run_gorilla_Susie3_to_T2T_lastz.sh`). `custom` replaces the preset arguments, and
`qscores` must be given again, because the preset's scoring file is no longer chosen.

Check every new chain; both `+` and `-` should be listed:

```bash
awk '$1=="chain"{n[$10]++} END{for(s in n) print s,n[s]}' <output_directory>/chainnet/liftover.chain
```

## Fragmentation (lastz only)

The number of `lastz` jobs is source chunks x target chunks, and each scaffold is at least one chunk.
RheMac10 has 2978 scaffolds, giving 3022 source chunks x 350 target chunks, about 1 million jobs.
This is why the script filters to scaffolds of 1 Mb or more. The gorilla Susie3 to T2T run still
needed about 38,000 `lastz` and 38,000 `axtChain` jobs. With `tgtSize=20000000,srcSize=60000000` the
`lastz_both` run needed about 10,900 of each, and finished in a few hours. `LO.config` limits job
submission with `submitRateLimit` (raised from 50/1min to 300/1min, because 50/1min was the bottleneck
for these 30-second tasks).

## Runs

| Output directory | Source to target | Aligner, preset | Status |
|---|---|---|---|
| `RheMac10_PanTroT2T` | RheMac10 to PanTro T2T | lastz `primate` | both strands |
| `hg38_Gor_gor_Susie3` | human to gorilla Susie3 | lastz `primate` | both strands |
| `gorilla_Susie3_to_T2T` | gorilla Susie3 to T2T | lastz `near` | **forward strand only, do not use** |
| `gorilla_Susie3_to_T2T_gsalign` | gorilla Susie3 to T2T | GSAlign `same` | **do not use**: only 25 reverse-strand chains, 86.8% of SNP targets aligned |
| `gorilla_Susie3_to_T2T_lastz_both` | gorilla Susie3 to T2T | lastz `near` settings with `--strand=both` | **use this one** (finished 2026-12-29): 6,302 `+` and 1,320 `-` chains, 99.5% of Susie3 sequences >= 1 Mb and 78.4% of T2T aligned, all 2,752 SNP targets aligned. Copied to `lwange/gorilla_GT-seq/gorilla_inputs/liftover.chain` |

## Commands

Gorilla Susie3 to T2T (run with `bash`, it submits the job itself):

```bash
bash run_gorilla_Susie3_to_T2T.sh
```

Gorilla Susie3 to T2T with `lastz` on both strands (`near` settings passed with `custom`, scoring file in `assets/`):

```bash
bash run_gorilla_Susie3_to_T2T_lastz.sh
```

RheMac10 to chimp T2T:

```bash
GENOMES=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/alias

ALIGNER=lastz sbatch --mem 100G run_LO_pipeline.sh \
    $GENOMES/Macaca_mullatta_RheMac10/fasta/default/Macaca_mullatta_RheMac10.fa \
    $GENOMES/Pan_troglodytes_T2Tv2/fasta/default/Pan_troglodytes_T2Tv2.fa \
    RheMac10_PanTroT2T \
    primate
```

Human to gorilla Susie3, also lifting over a set of positions:

```bash
NF_LO=/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/chains/nf_LO

ALIGNER=lastz sbatch --mem 100G run_LO_pipeline.sh \
    /scratch_isilon/groups/compgen/data/LK-cp/REFERENCES_FROZEN/Homo_sapiens/Homo_sapiens.fasta/Homo_sapiens.fasta \
    /scratch_isilon/groups/compgen/data/Illumina_PGDP_Phase2/NCBI_refs/Gorilla_gorilla/GCA_900006655.3_Susie3_genomic.fna \
    hg38_Gor_gor_Susie3 \
    primate \
    "annotation=$NF_LO/Human_Gorilla_positions_to_check.gff,annotation_format=gff,tgtSize=10000000,srcSize=30000000,tgtOvlp=100000,srcOvlp=0"
```

The two `lastz` commands are the earlier runs rewritten for the current script arguments; they have not been rerun in this form.
