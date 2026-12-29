"""Phase 3: create the MySQL tables, load data/clean and check the row counts.

Before the first run, copy .env.example to .env and fill in your MySQL login.
Run from the project folder:
    python sql/load_data.py
"""
import csv
import os
import sys
from pathlib import Path

import mysql.connector
from dotenv import load_dotenv

PROJECT = Path(__file__).resolve().parent.parent
CLEAN = PROJECT / "data" / "clean"
SCHEMA = PROJECT / "sql" / "01_schema.sql"
BATCH = 2000  # rows sent to MySQL at a time

# Parents come before children, or the foreign keys would reject the rows.
TABLES = ["geolocation", "customers", "sellers", "translation", "products",
          "orders", "items", "payments", "reviews"]


def connect():
    """Read the login from .env, so the password is never written in the code."""
    load_dotenv(PROJECT / ".env")
    missing = [k for k in ("MYSQL_USER", "MYSQL_PASSWORD") if not os.getenv(k)]
    if missing:
        sys.exit(f"Missing in .env: {', '.join(missing)}. Copy .env.example to .env first.")
    return mysql.connector.connect(
        host=os.getenv("MYSQL_HOST", "127.0.0.1"),
        port=int(os.getenv("MYSQL_PORT", "3306")),
        user=os.getenv("MYSQL_USER"),
        password=os.getenv("MYSQL_PASSWORD"),
    )


def read_statements(path):
    """Remove the -- comments, then split the file into single SQL statements."""
    lines = [line.split("--")[0] for line in path.read_text(encoding="utf-8").splitlines()]
    return [s.strip() for s in "\n".join(lines).split(";") if s.strip()]


def read_batches(path):
    """Yield the header once, then the rows in batches. Empty cells become NULL."""
    with open(path, encoding="utf-8", newline="") as file:
        reader = csv.reader(file)
        yield next(reader)
        batch = []
        for row in reader:
            batch.append([value if value != "" else None for value in row])
            if len(batch) == BATCH:
                yield batch
                batch = []
        if batch:
            yield batch


def load_table(cursor, table):
    """Insert one CSV file and return the number of rows read from it."""
    batches = read_batches(CLEAN / f"{table}.csv")
    columns = next(batches)
    # %s are placeholders: MySQL receives the values separately from the SQL text.
    sql = f"INSERT INTO {table} ({', '.join(columns)}) VALUES ({', '.join(['%s'] * len(columns))})"
    total = 0
    for batch in batches:
        cursor.executemany(sql, batch)
        total += len(batch)
    return total


def main():
    missing = [t for t in TABLES if not (CLEAN / f"{t}.csv").exists()]
    if missing:
        sys.exit(f"Missing in data/clean: {', '.join(missing)}. Run notebooks/01_cleaning.ipynb first.")

    connection = connect()
    cursor = connection.cursor()
    for statement in read_statements(SCHEMA):
        cursor.execute(statement)

    csv_rows = {}
    for table in TABLES:
        csv_rows[table] = load_table(cursor, table)
        connection.commit()
        print(f"Loaded {table}")

    print(f"\n{'table':<12}{'CSV rows':>10}{'MySQL rows':>12}  result")
    all_match = True
    for table in TABLES:
        cursor.execute(f"SELECT COUNT(*) FROM {table}")
        mysql_rows = cursor.fetchone()[0]
        match = mysql_rows == csv_rows[table]
        all_match = all_match and match
        print(f"{table:<12}{csv_rows[table]:>10,}{mysql_rows:>12,}  {'OK' if match else 'DIFFERENT'}")

    cursor.close()
    connection.close()
    if not all_match:
        sys.exit("Row counts do not match.")
    print("\nAll row counts match.")


if __name__ == "__main__":
    main()
