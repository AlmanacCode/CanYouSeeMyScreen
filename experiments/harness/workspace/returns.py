"""Return export normalization."""
import json
from pathlib import Path

WAREHOUSES = json.loads(Path(__file__).with_name("warehouses.json").read_text())


def lookup_warehouse(code):
    if code not in WAREHOUSES:
        raise ValueError(f"unknown warehouse code {code!r} in returns_export")
    return WAREHOUSES[code]


def normalize_row(row):
    return {**row, "warehouse": lookup_warehouse(row["warehouse_code"])}
