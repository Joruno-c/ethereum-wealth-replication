"""Optional source-workbook adapter. The replication run reads the included CSV extracts."""
from pathlib import Path
import argparse
import re

import country_converter as coco
import pandas as pd

YEARS = range(2017, 2026)
MACRO = {"GDP": "gdp_per_capita", "Inflation": "inflation_rate", "Trade": "trade_gdp_ratio",
         "unemployment": "unemployment_rate", "urbanization": "urbanization_rate",
         "Education": "compulsory_edu_years"}
IMF_NAMES = {"Korea": "South Korea", "Russian Federation": "Russia", "Turkiye": "Turkey",
             "Slovak Republic": "Slovakia", "Kyrgyz Republic": "Kyrgyzstan"}
OVERRIDES = {"Congo, Democratic Republic of the": "COD", "Congo, Republic of": "COG",
             "Russian Federation": "RUS"}
EXCLUDE = {prefix + "Russia & Central Asia (" + units + ")"
           for prefix in ("Other ", "") for units in ("MER", "PPP")}
PENSION = "Pension funds' assets to gross domestic product (GDP), (Additional FSI), Percent"


def main(src, out):
    converter = coco.CountryConverter()

    def iso(names, imf=False):
        original = names.astype(str).str.strip()
        matched = original.str.split(",").str[0].str.strip().replace(IMF_NAMES) if imf else original
        codes = converter.convert(names=matched.tolist(), to="ISO3", not_found=None)
        return [OVERRIDES.get(raw, val[0] if imf and isinstance(val, list) else str(val))
                for raw, val in zip(original, codes)]

    def save(frame, name):
        df = frame[frame.iso3.str.len() == 3].sort_values(["iso3", "year"])
        if df.duplicated(["iso3", "year"]).any():
            raise ValueError(f"Duplicate key in {name}")
        df.to_csv(out / (name + ".csv"), index=False, lineterminator="\n")

    out.mkdir(parents=True, exist_ok=True)
    # The archived CA crosswalk is authoritative for spelling and exclusions.
    ca = pd.read_csv(src / "crypto_adoption_index_2020_2025_main.csv")
    save(ca.loc[ca.year.between(2020, 2024), ["iso3", "country", "year", "overall_rank_text"]], "ranks")

    w = pd.read_excel(src / "WGINI.xlsx", sheet_name="Data")
    w = w[w.YEAR.between(2020, 2024) & ~w.COUNTRY.str.strip().isin(EXCLUDE)].copy()
    w["iso3"] = iso(w.COUNTRY)
    w = w.rename(columns={"YEAR": "year", "DATA": "wealth_gini", "COUNTRY": "country"})
    save(w[["iso3", "country", "year", "wealth_gini"]].dropna(), "wealth")

    macro = []
    for file, col in MACRO.items():
        d = pd.read_excel(src / (file + ".xls"))
        d.columns = d.columns.astype(str)
        d["iso3"] = iso(d["Country Name"])
        d = d.melt(id_vars=["iso3"], value_vars=list(map(str, range(2019, 2024))),
                   var_name="year", value_name=col)
        d = d[d.iso3.str.len() == 3]
        macro.append(d.set_index(["iso3", "year"])[col].dropna())
    save(pd.concat(macro, axis=1).reset_index(), "macro")

    def source(file, col, suffix="", wdi=False, frequency="Annual", sheet=0):
        if file == "Pension.csv":
            d = pd.read_csv(src / file, usecols=lambda s: s in ("INDICATOR", "FREQUENCY", "COUNTRY")
                            or s in {str(yr) + suffix for yr in YEARS})
            d = d[d.INDICATOR == PENSION]
        elif file.endswith(".csv"):
            d = pd.read_csv(src / file)
        else:
            d = pd.read_excel(src / file, sheet_name=sheet)
        d.columns = [re.sub(r" \[YR\d+\]$", "", str(c)) for c in d.columns]
        if wdi:
            d = d.dropna(subset=["Country Code"]).rename(columns={"Country Code": "iso3"})
        else:
            d = d[d.FREQUENCY == frequency].dropna(subset=["COUNTRY"]).copy()
            d["iso3"] = iso(d.COUNTRY, imf=True)
        years = [str(y) + suffix for y in YEARS]
        m = d.reindex(columns=["iso3", *years]).melt(id_vars=["iso3"], var_name="year", value_name=col)
        m["year"] = m.year.str[:4].astype(int)
        m[col] = pd.to_numeric(m[col], errors="coerce")
        return m.groupby(["iso3", "year"])[col].mean()

    # Match numerator and denominator series by country-year before the
    # outer join with other indicators, retaining missing annual observations.
    im = source("nim.xlsx", "interest_margin", sheet="im")
    ata = source("nim.xlsx", "average_total_assets", sheet="ata")
    nim_inputs = pd.concat([im, ata], axis=1, join="inner")
    blocks = {
        "FIA": [source("Bank.csv", "branches"), source("ATM.csv", "atm")],
        "FID": [source("Bank credit to private.xlsx", "credit", wdi=True),
                source("Pension.csv", "pension_annual"),
                source("Pension.csv", "pension_q4", "-Q4", frequency="Quarterly")],
        "FIE": [nim_inputs,
                *[source(k + ".xlsx", k) for k in ("spread", "roa", "roe")]],
        "FMD": [source("mc.xls", "market_cap", wdi=True),
                source("Stocks traded to GDP.xlsx", "stocks_traded", wdi=True)],
        "FME": [source("str.xls", "turnover_ratio", wdi=True)]
    }
    for key, series in blocks.items():
        save(pd.concat(series, axis=1).reset_index(), key)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Flat folder of source files listed in README")
    parser.add_argument("destination", type=Path, help="New output directory for comparison")
    args = parser.parse_args()
    main(args.source, args.destination)
