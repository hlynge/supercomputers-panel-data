# Codebook

Rmax and Rpeak are in **TFlop/s** unless the column name says PFlop/s.

## `data/system/system_panel.csv`

One row per system per list (500 rows × 68 lists).

| Variable | Description |
|---|---|
| `rank` | Rank on this list (1–500) |
| `prev_rank` | Rank on the previous list, where reported |
| `site` | Site as written in the TOP500 list |
| `site_clean` | Canonicalised site name (see `R/utils.R`), the key for operator coding |
| `site_id`, `system_id` | TOP500 identifiers (reported from about 2018 onwards) |
| `system_name`, `computer`, `manufacturer` | System name, model and manufacturer |
| `country` | Host country, harmonised (e.g. "Korea, South" → "South Korea") |
| `region`, `continent` | As reported by TOP500 |
| `install_year` | Year the system was installed |
| `segment` | TOP500 segment: Academic, Research, Government, Classified, Industry, Vendor, Others |
| `application_area` | As reported by TOP500 (sparse) |
| `cores` | Total cores. **1993–2007: processor count, not cores** |
| `accelerator`, `accelerator_cores` | Accelerator / co-processor and its cores (recent lists) |
| `processor`, `architecture`, `os` | As reported by TOP500 |
| `rmax_tflops` | Linpack performance achieved |
| `rpeak_tflops` | Theoretical peak performance |
| `power_kw` | Power draw, where reported |
| `list_year`, `list_month`, `list_date` | Which list (June = 6, November = 11) |
| `category_final` | Operator category (see below) |
| `needs_review` | `TRUE` if the site's category is uncertain |
| `pathway` | `state_directed`, `market_driven`, `public_research` or `vendor` (see below) |

**Operator categories (`category_final`)**

| Code | Meaning | Pathway |
|---|---|---|
| `1_government` | Government and defence (incl. Classified) | state_directed |
| `6_state_soe` | State-owned enterprise | state_directed |
| `4_private` | Private firm | market_driven |
| `5_hyperscaler` | Hyperscaler / cloud operator | market_driven |
| `2_public_research` | National lab or public research centre | public_research |
| `3_academic` | University | public_research |
| `7_vendor` | Hardware vendor's own site | vendor |
| `9_unknown` | Not determinable | – |

## `data/system/sites.csv`

One row per (`site_clean`, `country`), showing how each site's category was reached.

| Variable | Description |
|---|---|
| `n_entries`, `n_unique_systems` | List entries and distinct systems at the site |
| `first_list_year`, `last_list_year` | First and last year on a list |
| `rmax_sum_tflops`, `rmax_max_tflops` | Summed Rmax across all entries; largest single system |
| `modal_segment`, `segment_values`, `segment_consistent` | Most common segment, all segments seen, whether it never changed |
| `category_auto` | Category from the modal segment |
| `category_rule`, `rule_reason` | Category and rationale from `coding_rules/`, if a rule matched |
| `category_final` | Rule category if any, otherwise automatic |
| `rule_changed` | `TRUE` if a rule changed the automatic category |
| `needs_review` | Flag for uncertain cases |
| `example_raw_site` | One raw spelling of the site |

## `data/country-year/hpc_country_year.csv`

Built from the **November** list of each year. Only country-years with at
least one system appear; a missing country-year means zero capacity.

| Variable | Description |
|---|---|
| `country`, `iso3`, `year` | Country, ISO 3166 alpha-3 code, year |
| `rmax_all`, `n_all` | Summed Rmax and number of systems, all systems |
| `rmax_novendor` | Excluding vendor demonstration systems |
| `rmax_nohyper` | Excluding hyperscaler / cloud operators |
| `rmax_core`, `n_core` | Excluding both |
| `top_sys` | Rmax of the country's largest system |

Vendor-demo and hyperscaler flags here come from simple rules on the raw site
name (see `R/04_country_year.R`) and are independent of `category_final`.

## `data/country-year/pathway_country_year.csv`

November list, systems with a `state_directed`, `market_driven` or
`public_research` pathway. Rmax in **PFlop/s**.

| Variable | Description |
|---|---|
| `rmax_pflops_<pathway>`, `n_systems_<pathway>` | Capacity and system count per pathway |
| `rmax_total_decomp`, `n_total_decomp` | Sum over the three pathways |
| `share_market`, `share_state`, `share_public` | Each pathway's share of `rmax_total_decomp` |

## `data/country-year/entry_threshold.csv`

| Variable | Description |
|---|---|
| `year` | Year (November list) |
| `entry_threshold` | Rmax of the 500th system: the minimum needed to appear on the list |
