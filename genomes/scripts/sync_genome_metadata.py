#!/usr/bin/env python3
"""
Overwrite a Google Sheets tab with the contents of a TSV file.

CLI:
    python sync_genome_metadata.py                     # use defaults below
    python sync_genome_metadata.py --tsv other.tsv --tab other_tab
    python sync_genome_metadata.py --parse             # let Sheets parse numbers/dates

From another script:
    from sync_genome_metadata import sync_tsv_to_sheet
    sync_tsv_to_sheet()                                # defaults
    sync_tsv_to_sheet(tsv="x.tsv", tab="x")
"""
import argparse
import csv
import os
import sys

import gspread

# ---- defaults (edit as needed) ---------------------------------------------
DEFAULT_TSV = "/scratch_isilon/groups/compgen/data/Illumina_CryoZoo/genomes/genome_metadata.tsv"
DEFAULT_SHEET_ID = "1woHdlYmgVm_QoVDb5tokMboENvOTTF8fuGcoSOIJz0A"
DEFAULT_TAB = "genome_metadata_refgenie"
DEFAULT_KEY = os.path.expanduser("~/.config/gsheets/sheets-cluster-78d54f06694f.json")
# -----------------------------------------------------------------------------


def read_tsv(path):
    """Read a TSV into a rectangular list of rows (short rows padded with '')."""
    with open(path, newline="") as fh:
        rows = list(csv.reader(fh, delimiter="\t"))
    if not rows:
        raise ValueError(f"{path} is empty")
    width = max(len(r) for r in rows)
    return [r + [""] * (width - len(r)) for r in rows]


def sync_tsv_to_sheet(tsv=DEFAULT_TSV, sheet_id=DEFAULT_SHEET_ID, tab=DEFAULT_TAB,
                      key=DEFAULT_KEY, parse=False):
    """Replace the entire content of `tab` with `tsv`. Creates the tab if missing."""
    rows = read_tsv(tsv)
    n_rows, n_cols = len(rows), len(rows[0])

    sh = gspread.service_account(filename=key).open_by_key(sheet_id)
    try:
        ws = sh.worksheet(tab)
    except gspread.WorksheetNotFound:
        ws = sh.add_worksheet(title=tab, rows=n_rows, cols=n_cols)

    # 1) grow the grid if needed, 2) write new data, 3) shrink to exact size.
    # Writing before shrinking means a failed upload never leaves the tab empty.
    ws.resize(rows=max(ws.row_count, n_rows), cols=max(ws.col_count, n_cols))
    ws.update(rows, "A1", value_input_option="USER_ENTERED" if parse else "RAW")
    ws.resize(rows=n_rows, cols=n_cols)

    print(f"[sync] {tsv} -> '{tab}' ({n_rows} rows x {n_cols} cols)")
    return n_rows, n_cols


def main():
    p = argparse.ArgumentParser(description="Overwrite a Google Sheets tab with a TSV.")
    p.add_argument("--tsv", default=DEFAULT_TSV)
    p.add_argument("--sheet-id", default=DEFAULT_SHEET_ID)
    p.add_argument("--tab", default=DEFAULT_TAB)
    p.add_argument("--key", default=DEFAULT_KEY)
    p.add_argument("--parse", action="store_true",
                   help="let Sheets interpret numbers/dates (default: store as text)")
    a = p.parse_args()
    try:
        sync_tsv_to_sheet(a.tsv, a.sheet_id, a.tab, a.key, a.parse)
    except Exception as e:
        sys.exit(f"[sync] FAILED: {e}")


if __name__ == "__main__":
    main()
