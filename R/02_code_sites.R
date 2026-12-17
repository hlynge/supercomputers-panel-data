# =============================================================================
# 02_code_sites.R — Canonicalise Top500 sites and code each by operator type.
#
# Input:  data/system/top500_entries.rds          (from 01)
#         coding_rules/*.csv                      (hand-maintained rules)
# Output: data/system/sites.csv                   one row per (site, country)
#         data/system/sites_raw.csv               raw site strings, for audit
#
# Pipeline:
#   1. Clean raw site strings (clean_site() in utils.R).
#   2. Collapse by (site_clean, country). Country is kept because identical
#      strings can mean different things in different jurisdictions.
#   3. First-pass category from the site's modal Top500 Segment.
#   4. Rule-based overrides from coding_rules/: hyperscalers, national labs,
#      state-owned enterprises, and hand-review overrides. Each rule is a
#      case-insensitive regex on site_clean, optionally limited to a country.
#      Rules are tried in that file order; the first match wins.
#   5. Flag residual sites where human review would materially help.
#
# Categories: 1_government, 2_public_research, 3_academic, 4_private,
#             5_hyperscaler, 6_state_soe, 7_vendor, 9_unknown
# =============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(stringr)
  library(tidyr)
  library(readr)
})
source("R/utils.R")

top500 <- readRDS("data/system/top500_entries.rds")

# ---------------------------------------------------------------------------
# 1. Site-string cleaning
# ---------------------------------------------------------------------------

top500 <- top500 |>
  mutate(
    site_raw   = site,
    site_clean = clean_site(site)
  )

# ---------------------------------------------------------------------------
# 2. Raw site dump (pre-canonicalisation) — for audit
# ---------------------------------------------------------------------------

sites_raw <- top500 |>
  count(site_raw, country, sort = TRUE) |>
  rename(n_entries = n)

write_csv(sites_raw, "data/system/sites_raw.csv")

# ---------------------------------------------------------------------------
# 3. Collapse to (site_clean, country) with summary columns
# ---------------------------------------------------------------------------

modal <- function(x) {
  x <- x[!is.na(x)]
  if (!length(x)) return(NA_character_)
  tab <- sort(table(x), decreasing = TRUE)
  names(tab)[1]
}

sites <- top500 |>
  group_by(site_clean, country) |>
  summarise(
    n_entries       = n(),
    n_unique_systems = n_distinct(coalesce(as.character(system_id), paste(site_clean, system_name))),
    first_list_year  = min(list_year),
    last_list_year   = max(list_year),
    rmax_sum_tflops  = sum(rmax_tflops, na.rm = TRUE),   # cumulative FLOP-years proxy
    rmax_max_tflops  = max(rmax_tflops, na.rm = TRUE),   # biggest single system
    modal_segment    = modal(segment),
    segment_values   = paste(sort(unique(segment)), collapse = ","),
    segment_consistent = n_distinct(segment) == 1,
    example_raw_site = first(site_raw),
    .groups = "drop"
  ) |>
  arrange(desc(n_entries))

# ---------------------------------------------------------------------------
# 4. First-pass category from modal Segment
# ---------------------------------------------------------------------------

segment_to_category <- c(
  "Academic"   = "3_academic",
  "Research"   = "2_public_research",
  "Government" = "1_government",
  "Classified" = "1_government",
  "Industry"   = "4_private",
  "Vendor"     = "7_vendor",         # keep separate; usually excluded from analyses
  "Others"     = "9_unknown"
)

sites <- sites |>
  mutate(category_auto = unname(segment_to_category[modal_segment]))

# ---------------------------------------------------------------------------
# 5. Rule-based overrides
# ---------------------------------------------------------------------------
# Rule file format: site_pattern, country (optional), category_override, rationale

rule_files <- c("coding_rules/hyperscalers.csv",
                "coding_rules/national_labs.csv",
                "coding_rules/soes.csv",
                "coding_rules/review_overrides.csv")
rule_files <- rule_files[file.exists(rule_files)]
rules <- bind_rows(lapply(rule_files, read_csv, show_col_types = FALSE))

apply_rules <- function(site_clean, country, rules) {
  hit <- character(length(site_clean))
  reason <- character(length(site_clean))
  for (i in seq_along(site_clean)) {
    if (is.na(site_clean[i])) next
    for (r in seq_len(nrow(rules))) {
      country_ok <- is.na(rules$country[r]) ||
                    rules$country[r] == "" ||
                    rules$country[r] == country[i]
      if (country_ok &&
          str_detect(site_clean[i],
                     regex(rules$site_pattern[r], ignore_case = TRUE))) {
        hit[i]    <- rules$category_override[r]
        reason[i] <- rules$rationale[r]
        break
      }
    }
  }
  list(category_rule = hit, rule_reason = reason)
}

rule_hits <- apply_rules(sites$site_clean, sites$country, rules)
sites$category_rule <- ifelse(rule_hits$category_rule == "", NA, rule_hits$category_rule)
sites$rule_reason   <- ifelse(rule_hits$rule_reason   == "", NA, rule_hits$rule_reason)

# ---------------------------------------------------------------------------
# 6. Final category + review flag
# ---------------------------------------------------------------------------
# category_final = rule override if any, else automatic from Segment.
# needs_review flags: Segment "Others"/NA, Segment inconsistent across years
# with no rule, or Vendor-coded sites.

sites <- sites |>
  mutate(
    category_final = coalesce(category_rule, category_auto),
    rule_changed   = !is.na(category_rule) & category_rule != category_auto,
    needs_review   = case_when(
      !is.na(category_rule)                           ~ FALSE,
      modal_segment %in% c("Others", NA)              ~ TRUE,
      !segment_consistent                             ~ TRUE,
      category_auto == "7_vendor"                     ~ TRUE,
      TRUE                                            ~ FALSE
    )
  )

# ---------------------------------------------------------------------------
# 7. Output
# ---------------------------------------------------------------------------

sites_out <- sites |>
  select(site_clean, country, n_entries, n_unique_systems,
         first_list_year, last_list_year,
         rmax_sum_tflops, rmax_max_tflops,
         modal_segment, segment_values, segment_consistent,
         category_auto, category_rule, category_final,
         rule_changed, rule_reason, needs_review,
         example_raw_site)

write_csv(sites_out, "data/system/sites.csv")

cat("\n=== TOP500 SITES ===\n")
cat(sprintf("Unique (site_clean, country): %d\n", nrow(sites_out)))
cat(sprintf("  with rule-based override:   %d\n", sum(!is.na(sites_out$category_rule))))
cat(sprintf("  flagged needs_review:       %d\n", sum(sites_out$needs_review)))
cat("\nCategory distribution (final):\n")
print(table(sites_out$category_final, useNA = "ifany"))
cat("\nSaved: data/system/sites.csv, data/system/sites_raw.csv\n")
