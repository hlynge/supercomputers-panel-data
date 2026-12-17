# =============================================================================
# 04_country_year.R — Country-year HPC capacity, built from the system panel.
#
# Input:  data/system/system_panel.rds      (from 03)
# Output: data/country-year/hpc_country_year.rds/.csv
#             capacity per country-year, four variants (see below)
#         data/country-year/entry_threshold.rds/.csv
#             Rmax of the 500th system each year (the censoring point)
#         data/country-year/pathway_country_year.rds/.csv
#             capacity per country-year split by operator pathway
#
# Annual snapshot = the November list. Using June as well would double-count
# systems that persist across both lists in a year.
#
# Capacity variants (TFlop/s, Rmax):
#   rmax_all       every system
#   rmax_novendor  excluding vendor demonstration systems (a hardware vendor
#                  benchmarking a machine at its own facility)
#   rmax_nohyper   excluding hyperscaler / cloud operators
#   rmax_core      excluding both
# These two flags are rule-based on the raw site string and independent of
# the operator coding in 02.
#
# Only country-years with at least one system appear; a country-year that is
# absent had zero capacity on the list.
# =============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
  library(countrycode)
})

dir.create("data/country-year", recursive = TRUE, showWarnings = FALSE)
sp <- readRDS("data/system/system_panel.rds")

nov <- sp %>% filter(list_month == 11)
stopifnot(nrow(nov) == n_distinct(nov$list_year) * 500)

# ---- Vendor-demo and hyperscaler flags ----
# Vendor demo: a traditional hardware vendor showcasing a machine at its own
# site -> transient, not capacity procured for national use. NOT the same as
# vertically integrated operators (Microsoft, NVIDIA, Meta, Yandex, Nebius)
# who run their own silicon as production capacity.
hw_vendors <- paste0(
  "cray|silicon graphics|^sgi$|hewlett|^hp$|^hpe$|packard|^ibm |thinking machines|",
  "^intel|^nec$|nec |fujitsu|hitachi|^sun |nihon sun|digital equipment|^dec$|",
  "convex|^ksr$|sequent|meiko|maspar|^atos$|^bull|dell tech|^dell$|siemens|",
  "^sugon$|inspur|lenovo|quadrics|^amd$|penguin|^t-platforms|e4 computer"
)
operators <- "microsoft|azure|nvidia|facebook|meta |yandex|nebius|preferred networks|google|amazon|oracle|apple"

site_l <- tolower(nov$site)
nov$vendor_demo <- grepl(hw_vendors, site_l) & !grepl(operators, site_l)
nov$hyperscaler <- grepl(operators, site_l)

# ---- Country-year capacity ----
dv <- nov %>%
  group_by(country, list_year) %>%
  summarise(
    rmax_all       = sum(rmax_tflops),
    n_all          = n(),
    rmax_novendor  = sum(rmax_tflops[!vendor_demo]),
    rmax_nohyper   = sum(rmax_tflops[!hyperscaler]),
    rmax_core      = sum(rmax_tflops[!vendor_demo & !hyperscaler]),
    n_core         = sum(!vendor_demo & !hyperscaler),
    top_sys        = max(rmax_tflops),
    .groups = "drop"
  ) %>%
  rename(year = list_year)

# ---- Entry threshold per year ----
thr <- nov %>% group_by(list_year) %>%
  summarise(entry_threshold = min(rmax_tflops), .groups = "drop") %>%
  rename(year = list_year)

# ---- Capacity by operator pathway (PFlop/s) ----
pathway_cy <- sp %>%
  filter(pathway %in% c("state_directed", "market_driven", "public_research"),
         list_month == 11) %>%
  group_by(country, list_year, pathway) %>%
  summarise(
    rmax_pflops = sum(rmax_tflops, na.rm = TRUE) / 1000,
    n_systems   = n(),
    .groups     = "drop"
  ) %>%
  pivot_wider(names_from = pathway, values_from = c(rmax_pflops, n_systems),
              values_fill = 0) %>%
  rename(year = list_year) %>%
  mutate(
    rmax_total_decomp = rmax_pflops_state_directed + rmax_pflops_market_driven +
                        rmax_pflops_public_research,
    n_total_decomp    = n_systems_state_directed + n_systems_market_driven +
                        n_systems_public_research,
    share_market = ifelse(rmax_total_decomp > 0, rmax_pflops_market_driven   / rmax_total_decomp, NA),
    share_state  = ifelse(rmax_total_decomp > 0, rmax_pflops_state_directed  / rmax_total_decomp, NA),
    share_public = ifelse(rmax_total_decomp > 0, rmax_pflops_public_research / rmax_total_decomp, NA)
  )

# ---- Save ----
# .rds files keep the exact structure used by the analysis; the .csv files
# add an ISO3 code so the panel can be merged with other country data.
add_iso3 <- function(d) {
  d %>% mutate(iso3 = countrycode(country, "country.name", "iso3c", warn = FALSE),
               .after = country)
}

saveRDS(dv,         "data/country-year/hpc_country_year.rds")
saveRDS(thr,        "data/country-year/entry_threshold.rds")
saveRDS(pathway_cy, "data/country-year/pathway_country_year.rds")
write_csv(add_iso3(dv),         "data/country-year/hpc_country_year.csv")
write_csv(thr,                  "data/country-year/entry_threshold.csv")
write_csv(add_iso3(pathway_cy), "data/country-year/pathway_country_year.csv")

cat("=== COUNTRY-YEAR PANEL ===\n")
cat(sprintf("Rows: %d country-years with capacity; %d countries; %d-%d\n",
            nrow(dv), n_distinct(dv$country), min(dv$year), max(dv$year)))
miss <- unique(dv$country[is.na(countrycode(dv$country, "country.name", "iso3c", warn = FALSE))])
if (length(miss)) cat("No ISO3 code for:", paste(miss, collapse = ", "), "\n")
cat("Saved: data/country-year/{hpc_country_year,entry_threshold,pathway_country_year}.{rds,csv}\n")
