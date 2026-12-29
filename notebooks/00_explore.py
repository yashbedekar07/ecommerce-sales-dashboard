"""Phase 1: explore the raw Olist files. This script only reads, it never changes them.

Run from the project folder:
    python notebooks/00_explore.py
"""
import sys
from pathlib import Path

import pandas as pd

PROJECT = Path(__file__).resolve().parent.parent
# An optional folder can be given, e.g. to test the script on sample files.
RAW = Path(sys.argv[1]) if len(sys.argv) > 1 else PROJECT / "data" / "raw"

# Short name -> (file name, columns that should identify one row).
# None means the table has no natural key.
FILES = {
    "customers": ("olist_customers_dataset.csv", ["customer_id"]),
    "orders": ("olist_orders_dataset.csv", ["order_id"]),
    "items": ("olist_order_items_dataset.csv", ["order_id", "order_item_id"]),
    "payments": ("olist_order_payments_dataset.csv", ["order_id", "payment_sequential"]),
    "reviews": ("olist_order_reviews_dataset.csv", ["review_id"]),
    "products": ("olist_products_dataset.csv", ["product_id"]),
    "sellers": ("olist_sellers_dataset.csv", ["seller_id"]),
    "geolocation": ("olist_geolocation_dataset.csv", None),
    "translation": ("product_category_name_translation.csv", ["product_category_name"]),
}

# Child table, child column, parent table, parent column.
LINKS = [
    ("orders", "customer_id", "customers", "customer_id"),
    ("items", "order_id", "orders", "order_id"),
    ("items", "product_id", "products", "product_id"),
    ("items", "seller_id", "sellers", "seller_id"),
    ("payments", "order_id", "orders", "order_id"),
    ("reviews", "order_id", "orders", "order_id"),
    ("products", "product_category_name", "translation", "product_category_name"),
    ("customers", "customer_zip_code_prefix", "geolocation", "geolocation_zip_code_prefix"),
    ("sellers", "seller_zip_code_prefix", "geolocation", "geolocation_zip_code_prefix"),
]


def load_files():
    """Stop if a file is missing, otherwise read all of them."""
    missing = [f for f, _ in FILES.values() if not (RAW / f).exists()]
    if missing:
        sys.exit(f"Missing from {RAW}:\n  " + "\n  ".join(missing))
    print(f"All {len(FILES)} files found in {RAW}")

    tables = {}
    for name, (file, _) in FILES.items():
        # Zip codes are labels, not numbers. Reading them as text keeps leading zeros.
        header = pd.read_csv(RAW / file, nrows=0, encoding="utf-8-sig").columns
        as_text = {c: "string" for c in header if "zip_code" in c}
        tables[name] = pd.read_csv(RAW / file, dtype=as_text, encoding="utf-8-sig")
    return tables


def profile(name, df, key):
    """Print size, types, blanks and duplicates for one table."""
    print(f"\n=== {name}: {len(df):,} rows x {df.shape[1]} columns ===")
    print(pd.DataFrame({
        "type": df.dtypes.astype(str),
        "blanks": df.isna().sum(),
        "blank_%": (df.isna().mean() * 100).round(2),
        "unique": df.nunique(),
    }).to_string())
    # Fully repeated rows, not counting the first copy.
    print(f"Duplicate rows: {df.duplicated().sum():,}")
    if key:
        print(f"Repeated key {key}: {df.duplicated(subset=key).sum():,}")


def check_links(tables):
    """Count child rows whose value does not exist in the parent table."""
    print("\n=== Links between tables ===")
    for child, child_col, parent, parent_col in LINKS:
        values = tables[child][child_col].dropna()
        orphans = (~values.isin(tables[parent][parent_col])).sum()
        print(f"{child}.{child_col} -> {parent}.{parent_col}: {orphans:,} rows without a match")

    print("\n=== Rows per order (more than 1 can double-count revenue) ===")
    for name in ("items", "payments", "reviews"):
        counts = tables[name].groupby("order_id").size()
        no_rows = (~tables["orders"]["order_id"].isin(counts.index)).sum()
        print(f"{name}: max {counts.max()}, orders with more than one row {(counts > 1).sum():,}, "
              f"orders with none {no_rows:,}")


def check_facts(tables):
    """Look at the facts that shape the later phases."""
    customers, orders = tables["customers"], tables["orders"]
    print("\n=== Customers ===")
    print(f"customer_id: {customers['customer_id'].nunique():,} unique")
    print(f"customer_unique_id: {customers['customer_unique_id'].nunique():,} unique")

    print("\n=== Order status ===")
    print(orders["order_status"].value_counts().to_string())

    bought = pd.to_datetime(orders["order_purchase_timestamp"])
    print(f"\n=== Orders per month ({bought.min()} to {bought.max()}) ===")
    print(bought.dt.strftime("%Y-%m").value_counts().sort_index().to_string())


if __name__ == "__main__":
    data = load_files()
    for table_name, (_, key_columns) in FILES.items():
        profile(table_name, data[table_name], key_columns)
    check_links(data)
    check_facts(data)
