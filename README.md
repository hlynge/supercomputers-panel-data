# Supercomputers Panel Data

Two linked panels of national supercomputing (HPC) capacity, built from every
[TOP500](https://top500.org) list published since June 1993:

| Panel | Unit | Rows | Coverage |
|---|---|---|---|
| **System-level** | one system on one list | 34,000 | 68 lists, June 1993 – November 2026 |
| **Country-year** | one country in one year | 1,030 | 58 countries, 1993 – 2026 |

The system-level panel codes every entry by **who operates it**: government,
public research lab, university, private firm, hyperscaler / cloud operator,
state-owned enterprise or hardware vendor. The country-year panel adds up the
November list by country, with variants that exclude vendor demonstration
machines and hyperscalers.

The analysis that uses this data lives in
[hlynge/supercomputers-analysis](https://github.com/hlynge/supercomputers-analysis).

## Files

```
data/system/system_panel.csv            every TOP500 entry with operator category and pathway
data/system/sites.csv                   one row per (site, country): coding and how it was reached
data/system/sites_raw.csv               raw site strings, for audit
data/country-year/hpc_country_year.csv  capacity per country-year (four variants)
data/country-year/pathway_country_year.csv  capacity per country-year by operator pathway
data/country-year/entry_threshold.csv   Rmax of the 500th system each year
coding_rules/                           hand-maintained rules for operator coding
R/                                      the pipeline that builds all of the above
```

Each `.csv` has an `.rds` twin with identical content for R users (the
country-year `.csv` files also carry an `iso3` column for merging with other
country data). Variables are documented in [CODEBOOK.md](CODEBOOK.md).

## Rebuilding

```bash
Rscript R/run_all.R
```

This downloads the TOP500 lists into `raw/` (about 70 files), harmonises them,
codes the sites and builds both panels. Requirements: R with `readxl`, `dplyr`,
`tidyr`, `purrr`, `readr`, `stringr`, `tibble`, `fs`, `countrycode`, and
LibreOffice (`soffice`) to convert the 1993–2007 `.xls` files.

| Script | Does |
|---|---|
| `01_download_top500.R` | downloads every list, maps changing column names onto one schema, rescales Rmax/Rpeak to TFlop/s |
| `02_code_sites.R` | cleans site names, assigns a category from the TOP500 *Segment*, then applies the rules in `coding_rules/` |
| `03_system_panel.R` | joins the site coding back onto every entry and assigns a pathway |
| `04_country_year.R` | aggregates the November list to country-years |

## Operator coding

Each site starts with a category from its most common TOP500 *Segment*
(Academic, Research, Government, Industry, Vendor). The rules in
`coding_rules/` then override this where the Segment is misleading: a Chinese
state telecom listed as "Industry" becomes a state-owned enterprise, for
example, and Google, Microsoft or AWS become hyperscalers. Rules are regular
expressions on the cleaned site name, optionally limited to one country. The
first rule that matches wins, in the order: hyperscalers, national labs,
state-owned enterprises, hand-review overrides. 95 small sites remain flagged
`needs_review`.

## Citation

Please cite this dataset (see [CITATION.cff](CITATION.cff)) and credit
TOP500.org as the source of the underlying lists.

## License

Data and coding rules: [CC BY 4.0](LICENSE) · Code in `R/`: [MIT](LICENSE-CODE) ·
Underlying list records © TOP500.org (no licence stated; please credit TOP500.org).
