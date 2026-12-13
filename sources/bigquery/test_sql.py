"""Offline SQL integration test. Run from the repository root.

    python -m pip install sqlglot==30.40.0 duckdb==2.0.1
    python sources/bigquery/test_sql.py

SQLGlot parses GoogleSQL and translates it for a private in-memory DuckDB.
These fixtures check the computations and dependency order. They cannot
validate live schemas, cloud permissions, the BigQuery planner, or the exact
BigQuery approximation algorithm. Values are integral ETH to avoid relying
on matching BIGNUMERIC precision in DuckDB.
"""
from datetime import date, timedelta
from math import ceil, fsum, isclose, log

import duckdb
import sqlglot
from sqlglot import exp

from pipeline import queries

BEACON = "0x00000000219ab540356cbb839cbe05303d7705fa"
WINDOWS = {2022: ("2022-06-15", "2022-09-15", "2022-12-15"),
           2023: ("2023-01-12", "2023-04-12", "2023-07-12")}
COLUMNS = ["date", "hhi_entity", "n_entities", "active_addr_cnt",
           "n_entities_positive", "hill_xi_top5pct", "hill_xi_top10pct"]


def fixture(db):
    # 1,001 positive singletons keep the smallest exact tail nondegenerate.
    # The three Pool addresses belong to one ID but have two primary labels.
    db.execute(f"""
        CREATE SCHEMA eth_work;
        CREATE SCHEMA crypto_ethereum;
        CREATE SCHEMA goog_blockchain_ethereum_mainnet_us;
        CREATE TABLE eth_work.entity_map_from_combinedalllabels_prelim AS
        SELECT * FROM (VALUES
            ('A1', 'Pool', 'custody', 'pool'),
            ('A2', 'Pool', 'custody', 'pool'),
            ('A3', 'Pool', 'other', 'pool'),
            ('{BEACON}', 'Beacon Deposit Contract', 'protocol', 'beacon'),
            ('WRAP', 'Wrapped Ether', 'protocol', 'wrapped')
        ) AS labels(address, name, primary_label, entity_id_prelim);

        CREATE TABLE crypto_ethereum.balances AS
        SELECT address, amount * 1000000000000000000::HUGEINT AS eth_balance FROM (
            SELECT 'wallet' || i AS address, i AS amount FROM range(1, 1002) AS t(i)
            UNION ALL SELECT * FROM (VALUES
                ('A1', 1500), ('A2', 1000), ('A3', 800),
                ('{BEACON}', 5000), ('WRAP', 4000), ('Alice', 2000),
                ('Bob', 500), ('Tiny', 2), ('Zero', 0))
        );

        CREATE TABLE crypto_ethereum.traces AS
        SELECT row_number() OVER () AS block_number, day_::TIMESTAMP AS block_timestamp,
               sender AS from_address, recipient AS to_address,
               amount * 1000000000000000000::HUGEINT AS value, success AS status,
               'call' AS trace_type, kind AS call_type
        FROM (VALUES
            ('2022-06-15', 'Alice', 'Bob', 3, 1, 'call'),
            ('2022-09-15', 'Bob', 'Alice', 13, 1, 'call'),
            ('2022-12-15', 'Bob', 'Alice', 2, 1, 'call'),
            ('2023-01-12', 'Bob', 'Alice', 5, 1, 'call'),
            ('2023-04-12', 'Bob', 'Alice', 11, 0, 'call'),
            ('2023-04-12', 'Gone', 'Tiny', 10, 1, 'call'),
            ('2023-07-12', 'Alice', 'Bob', 3, 1, 'call'),
            ('2023-07-13', 'Alice', 'Bob', 7, 1, 'call'),
            ('2023-07-14', 'Bob', 'Alice', 50, 0, 'call'),
            ('2023-07-15', 'Bob', 'Alice', 50, 1, 'delegatecall')
        ) AS events(day_, sender, recipient, amount, success, kind);

        CREATE TABLE crypto_ethereum.blocks AS
        SELECT block_number AS number, block_timestamp AS timestamp FROM crypto_ethereum.traces;

        CREATE TABLE crypto_ethereum.transactions AS
        SELECT d AS block_timestamp, sender AS from_address, recipient AS to_address,
               ok AS receipt_status, amount * 1000000000000000000::HUGEINT AS value
        FROM generate_series(DATE '2022-06-15', DATE '2023-07-12', INTERVAL 1 DAY) AS dates(d)
        CROSS JOIN (VALUES
            ('Alice', 'BOB', 1, 3), ('Bob', 'Alice', 1, 1),
            ('Alice', '{BEACON}', 1, 32), ('Fail', 'Other', 0, 2)
        ) AS tx(sender, recipient, ok, amount);

        CREATE TABLE goog_blockchain_ethereum_mainnet_us.blocks AS
        SELECT TIMESTAMP '2022-09-15' AS block_timestamp,
               [{{'amount_lossless': '2000000000'}}] AS withdrawals;
    """)


def translate(sql):
    tree = sqlglot.parse_one(sql, read="bigquery")
    # Both public datasets are represented by local schemas only.
    for table in tree.find_all(exp.Table):
        if table.catalog == "bigquery-public-data":
            table.set("catalog", None)
    if isinstance(tree, exp.Create):
        # BigQuery CLUSTER BY describes physical storage only.
        tree.set("properties", None)
    return tree.sql(dialect="duckdb", unsupported_level=sqlglot.ErrorLevel.RAISE)


def equal(actual, expected, context):
    if len(actual) != len(expected):
        raise AssertionError(f"{context}: different row widths")
    for i, (x, y) in enumerate(zip(actual, expected)):
        if not (x == y or (isinstance(y, float) and x is not None
                           and isclose(x, y, rel_tol=1e-9, abs_tol=1e-12))):
            raise AssertionError(f"{context} column {i + 1}: got {x}, expected {y}")


def balances(day):
    """Independent hand calculation for the fixture's changing balances."""
    _, event, end = WINDOWS[day.year]
    before, anchor = day.isoformat() < event, day.isoformat() == end
    fixed = list(range(1, 1002))
    if day.year == 2023:
        # The in-window query includes the reverted 11 ETH call. Tiny's
        # pre-event balance is -8. Step 05 includes it in sums and squares
        # but excludes it from the count. Step 06 keeps only positive values.
        alice = 1999 if before else 2007 if anchor else 2010
        shared = fixed + [3300, alice, 2500 - alice, 10 if before else 2]
        signed = shared + ([-8] if before else [])
        return signed, shared, shared
    # The post-window query excludes reverted and delegate calls. The 2022
    # anchor has Gone=10, Tiny=-8. Only positive balances enter each metric.
    # Step 20 groups Pool by label and retains the two protocol addresses.
    alice = 1990 if before else 2005 if anchor else 2003
    shared = fixed + [alice, 2500 - alice, 10]
    clean = shared + [3300]
    return clean, shared + [2500, 800, 5000, 4000], clean


def hill(tail):
    xmin = min(tail)
    xi = fsum(log(x / xmin) for x in tail) / len(tail)
    return len(tail), xmin, 1 / xi, xi


def calendar(year):
    start, _, end = map(date.fromisoformat, WINDOWS[year])
    return [start + timedelta(days=i) for i in range((end - start).days + 1)]


def check_daily(db, year, exported):
    first, event, last = map(date.fromisoformat, WINDOWS[year])
    period = f"{first:%Y%m%d}_{last:%Y%m%d}"
    panel = db.execute(f"SELECT * FROM eth_work.h2alpha_daily_entity_clean_{period}_v2 "
                       "ORDER BY date").fetchall()
    grid = "h2_kgrid_3dates_v1" if year == 2023 else "h2_kgrid_3dates_20220615_20221215_v1"
    cutoffs = db.execute(f"SELECT * FROM eth_work.{grid} ORDER BY date, tail_pct").fetchall()
    wanted = []
    for day, row, output in zip(calendar(year), panel, exported, strict=True):
        h1, h2, _ = balances(day)
        hhi = fsum(x ** 2 for x in h1) / sum(h1) ** 2
        h2.sort(reverse=True)
        n = len(h2)
        # Per-thousand units avoid floating-point ceiling ambiguities.
        tails = [hill(h2[:ceil(n * p / 1000)]) for p in (100, 50, 10, 5, 1)]
        expected = [day, n, sum(h2), max(h2)] + [x for values in tails for x in values]
        equal(row, expected, f"{year} Hill {day}")
        equal(output, [day, hhi, sum(x > 0 for x in h1), 3, n, tails[1][-1], tails[0][-1]],
              f"{year} export {day}")
        if day in (event - timedelta(days=1), event, last):
            for p in range(1, 151):
                k, xmin, alpha, xi = hill(h2[:ceil(n * p / 1000)])
                wanted.append([day, n, p / 10, k, xmin, max(h2), alpha, xi])
    for row, expected in zip(cutoffs, wanted, strict=True):
        equal(row, expected, f"{year} grid {expected[:3]}")
    print(f"{year}: {len(panel)} days, {len(panel)*5} exact tails, {len(cutoffs)} grid rows")


def check_diagnostic(db, name, sql):
    rows = db.execute(translate(sql)).fetchall()
    year = 2022 if "staking" in name else 2023
    event = date.fromisoformat(WINDOWS[year][1])
    if "hist" in name:
        if "pre_event" in name:
            expected = sum(len(balances(day)[2]) for day in calendar(year) if day < event)
            equal([sum(r[3] for r in rows), {r[1] for r in rows}], [expected, {expected}], name)
        else:
            for period, sign in [("pre_7d", -1), ("post_7d", 1)]:
                expected = sum(len(balances(event + timedelta(days=sign*i))[2]) for i in range(1, 8))
                cumulative = 0
                for label, _, _, count, ccdf_count, ccdf in reversed(rows):
                    if label == period:
                        cumulative += count
                        equal([ccdf_count, ccdf], [cumulative, cumulative / expected], name)
                equal([cumulative], [expected], name)
        return
    # Approximate quantiles differ by engine. Check all calculations conditional
    # on the threshold that the translated query actually returned.
    grid = "daily_cutoff" in name
    pcts = ([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 15] if grid else
            [float(name.split("pct")[0].split("_", 3)[-1].replace("_", "."))])
    if grid and "grid" not in name:
        pcts = [int(name.removesuffix("pct").split("_")[-1])]
    wanted = [(day, pct) for day in calendar(year) for pct in pcts]
    for row, (day, pct) in zip(rows, wanted, strict=True):
        clean = balances(day)[2]
        xmin = row[6 if grid else 5]
        tail = [x for x in clean if x >= xmin]
        share = sum(tail) / sum(clean)
        expected = [day, pct, len(clean), sum(clean)]
        if grid:
            xi = fsum(log(x / xmin) for x in tail) / len(tail)
            expected.extend([max(clean), len(tail), xmin, 1 / xi, xi, share])
        else:
            expected.extend([len(tail), xmin, share, sum(x*x for x in tail) / sum(tail)**2])
        equal(row, expected, f"{name} {day}")


def main():
    with duckdb.connect(":memory:", config={"enable_external_access": False, "threads": 2}) as db:
        fixture(db)
        plan = list(queries())
        numbered = [(key, sql) for key, _, _, sql in plan if key.isdigit()]
        equal([len(numbered)], [28], "numbered files")
        exported = {}
        for name, sql in numbered:
            result = db.execute(translate(sql))
            step = int(name)
            if step in (23, 24):
                equal([column[0] for column in result.description], COLUMNS, name)
                exported[2023 if step == 23 else 2022] = result.fetchall()
        for year in (2023, 2022):
            check_daily(db, year, exported[year])
        series = db.execute("SELECT date, active_addr_cnt, tx_count, deposit_eth, withdrawal_eth, "
                            "net_staking_flow FROM eth_work.h1_placebo_modelready_20220615_20221215 "
                            "ORDER BY date").fetchall()
        for day, row in zip(calendar(2022), series, strict=True):
            withdrawal = 2 if day == date(2022, 9, 15) else 0
            equal(row, [day, 3, 3, 32, withdrawal, 32 - withdrawal], f"Controls {day}")
        # The paper retained counts from an earlier, less restrictive Shanghai
        # export. Its HHI is not the final series in query 05.
        prelim = db.execute("""
            SELECT h.date, h.n_entities, h.total_eth, h.hhi_entity, h.hhi_entity_10000,
                   t.tx_count, s.deposit_eth, s.withdrawal_eth, s.net_staking_flow
            FROM eth_work.hhi_entity_20230112_20230712_export h
            JOIN eth_work.ctrl_tx_count_std_20230112_20230712 t USING (date)
            JOIN eth_work.ctrl_net_staking_flow_20230112_20230712 s USING (date)
            ORDER BY h.date
        """).fetchall()
        for day, row in zip(calendar(2023), prelim, strict=True):
            positive = balances(day)[1] + [5000, 4000]
            hhi = sum(x*x for x in positive) / sum(positive)**2
            equal(row, [day, len(positive), sum(positive), hhi, hhi*10000, 3, 32, 0, 32],
                  f"Preliminary Shanghai control and HHI export {day}")
        diagnostics = [(key, sql) for key, _, _, sql in plan if not key.isdigit()]
        equal([len(diagnostics)], [24], "diagnostic queries including single cutoffs")
        for name, sql in diagnostics:
            check_diagnostic(db, name, sql)
    print("PASS: 28 numbered queries and 12 diagnostics plus 12 generated cutoffs on synthetic data. No cloud queries.")


if __name__ == "__main__":
    main()
