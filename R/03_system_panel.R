# =============================================================================
# 03_system_panel.R — The system-level panel: every Top500 entry, coded by
# operator type and pathway.
#
# Input:  data/system/top500_entries.rds   (from 01)
#         data/system/sites.csv            (from 02)
# Output: data/system/system_panel.rds/.csv
#
# Pathways (from category_final):
#   state_directed  = 1_government, 6_state_soe
#   market_driven   = 4_private, 5_hyperscaler
#   public_research = 2_public_research, 3_academic
#   vendor          = 7_vendor
# =============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
})
source("R/utils.R")

systems <- readRDS("data/system/top500_entries.rds")
sites   <- read_csv("data/system/sites.csv", show_col_types = FALSE)

# 1. Harmonise country names
systems <- systems |> mutate(country = recode(country, !!!country_recode))
sites   <- sites   |> mutate(country = recode(country, !!!country_recode))

# 2. Canonical site string (same function used to build sites.csv)
systems <- systems |> mutate(site_clean = clean_site(site))

# 3. Join site coding. After the country recode a (site_clean, country) pair
#    can appear twice (old and new country name); keep the larger.
sites_dedup <- sites |>
  group_by(site_clean, country) |>
  slice_max(n_entries, n = 1, with_ties = FALSE) |>
  ungroup()

systems <- systems |>
  left_join(
    sites_dedup |> select(site_clean, country, category_final, needs_review),
    by = c("site_clean", "country")
  )

# 4. Pathway
systems <- systems |>
  mutate(
    pathway = case_when(
      category_final %in% c("1_government", "6_state_soe")     ~ "state_directed",
      category_final %in% c("4_private", "5_hyperscaler")      ~ "market_driven",
      category_final %in% c("2_public_research", "3_academic") ~ "public_research",
      category_final == "7_vendor"                              ~ "vendor",
      TRUE                                                      ~ NA_character_
    )
  )

saveRDS(systems, "data/system/system_panel.rds")
write_csv(systems, "data/system/system_panel.csv")

cat("=== SYSTEM PANEL ===\n")
cat(sprintf("Entries: %d  (%d lists, %s to %s)\n", nrow(systems),
            n_distinct(systems$list_date), min(systems$list_date), max(systems$list_date)))
cat(sprintf("Coded:   %.1f%%\n", 100 * mean(!is.na(systems$category_final))))
print(systems |> count(pathway) |> mutate(pct = round(100 * n / sum(n), 1)))
cat("Saved: data/system/system_panel.rds, .csv\n")
