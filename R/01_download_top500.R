# =============================================================================
# 01_download_top500.R — Download and harmonise every Top500 list (1993-2026).
#
# Top500 publishes two lists a year (June, November). Column names and units
# change across vintages; this script maps them onto one schema and rescales
# Rmax/Rpeak to TFlop/s. No operator coding happens here.
#
# Output:
#   raw/top500/TOP500_YYYYMM.{xls,xlsx}  downloaded originals (not in git)
#   data/system/top500_entries.rds/.csv  one row per system per list
#
# Requires LibreOffice (soffice) to convert the 1993-2007 .xls files.
# =============================================================================
suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(purrr)
  library(tibble)
  library(fs)
})

START_YEAR <- 1993   # first Top500 list: June 1993
END_YEAR   <- 2026
RAW_DIR    <- "raw/top500"
dir_create(RAW_DIR)
dir_create("data/system")

# LibreOffice is needed to convert the pre-2008 .xls files — they're genuine
# Excel-97/2003 format but libxls (the reader behind readxl) can't open them.
# 2008+ .xls files are readable directly.
SOFFICE <- Sys.which("soffice")
if (!nzchar(SOFFICE)) SOFFICE <- "/opt/homebrew/bin/soffice"
CONVERT_DIR <- "raw/top500/_converted"
dir_create(CONVERT_DIR)
NEEDS_CONVERT_MAX_YEAR <- 2007L    # files <= this year must be converted

# ---------------------------------------------------------------------------
# 1. Download lists (cached on disk)
# ---------------------------------------------------------------------------

lists <- expand.grid(year = START_YEAR:END_YEAR,
                     month = c(6, 11),
                     stringsAsFactors = FALSE) |>
  as_tibble() |>
  arrange(year, month) |>
  mutate(
    ym      = sprintf("%04d%02d", year, month),
    ext     = ifelse(year <= 2019, "xls", "xlsx"),
    url     = sprintf("https://top500.org/lists/top500/%04d/%02d/download/TOP500_%s.%s",
                     year, month, ym, ext),
    local   = file.path(RAW_DIR, sprintf("TOP500_%s.%s", ym, ext))
  )

fetch <- function(url, dest) {
  if (file.exists(dest) && file.info(dest)$size > 10000) return(invisible(dest))
  message("  downloading ", basename(dest), " ...")
  r <- tryCatch(download.file(url, dest, quiet = TRUE, mode = "wb"),
                error = function(e) { message("    FAILED: ", conditionMessage(e)); NA })
  if (!file.exists(dest) || file.info(dest)$size < 10000) {
    message("    WARN: missing or too small (", url, ")")
    if (file.exists(dest)) file.remove(dest)
  }
  invisible(dest)
}

cat("=== Downloading Top500 lists ===\n")
walk2(lists$url, lists$local, fetch)

# Convert pre-2008 .xls → .xlsx via LibreOffice if not already done.
# The converted copies live in raw/top500/_converted/ so re-runs skip
# the expensive conversion step.
convert_if_needed <- function(local_path, year) {
  if (year > NEEDS_CONVERT_MAX_YEAR) return(local_path)  # modern file, use directly
  conv <- file.path(CONVERT_DIR,
                    sub("\\.xls$", ".xlsx", basename(local_path)))
  if (file.exists(conv) && file.info(conv)$size > 5000) return(conv)
  if (!file.exists(local_path)) return(NA_character_)
  message("  converting ", basename(local_path), " via LibreOffice ...")
  system2(SOFFICE,
          args = c("--headless", "--convert-to", "xlsx",
                   "--outdir", CONVERT_DIR, local_path),
          stdout = FALSE, stderr = FALSE)
  if (file.exists(conv) && file.info(conv)$size > 5000) conv else NA_character_
}

cat("\n=== Converting legacy .xls (1993-2007) ===\n")
lists$local_read <- map2_chr(lists$local, lists$year, convert_if_needed)

# ---------------------------------------------------------------------------
# 2. Harmonise column names across vintages
# ---------------------------------------------------------------------------
# Mapping: raw column name  ->  unified name
# Anything not listed is dropped at the unification step.

col_map <- c(
  "Rank"                            = "rank",
  "Previous Rank"                   = "prev_rank",
  "Site"                            = "site",
  "Site ID"                         = "site_id",
  "System ID"                       = "system_id",
  "Name"                            = "system_name",
  "Computer"                        = "computer",
  "Manufacturer"                    = "manufacturer",
  "Country"                         = "country",
  "Year"                            = "install_year",
  "Segment"                         = "segment",
  "Application Area"                = "application_area",
  "Total Cores"                     = "cores",
  "Cores"                           = "cores",
  "Processors"                      = "cores",   # legacy (1993-2007): processor count, not core count
  "Rmax"                            = "rmax_tflops",
  "RMax"                            = "rmax_tflops",
  "Rmax [TFlop/s]"                  = "rmax_tflops",
  "Rpeak"                           = "rpeak_tflops",
  "RPeak"                           = "rpeak_tflops",
  "Rpeak [TFlop/s]"                 = "rpeak_tflops",
  "Power"                           = "power_kw",
  "Power (kW)"                      = "power_kw",
  "Accelerator/Co-Processor"        = "accelerator",
  "Accelerator/Co-Processor Cores"  = "accelerator_cores",
  "Architecture"                    = "architecture",
  "Processor"                       = "processor",
  "Operating System"                = "os",
  "Continent"                       = "continent",
  "Region"                          = "region"
)

read_one <- function(path, year, month) {
  if (!file.exists(path)) return(NULL)
  df <- tryCatch(read_excel(path), error = function(e) {
    message("  READ FAILED: ", path, " - ", conditionMessage(e)); NULL
  })
  if (is.null(df) || nrow(df) == 0) return(NULL)

  # Detect Rmax/Rpeak units BEFORE renaming. Headers like "Rmax" / "RMax"
  # (no unit annotation) store values in GFlop/s; "Rmax [TFlop/s]" is
  # already in TFlop/s. 2010-2016 are GFlop/s, 2017+ are TFlop/s, but we
  # key off the header not the year so mixed vintages are handled too.
  rmax_raw_header  <- grep("^R[Mm]ax",  names(df), value = TRUE)[1]
  rpeak_raw_header <- grep("^R[Pp]eak", names(df), value = TRUE)[1]
  rmax_in_gflops   <- !is.na(rmax_raw_header)  && !grepl("TFlop", rmax_raw_header)
  rpeak_in_gflops  <- !is.na(rpeak_raw_header) && !grepl("TFlop", rpeak_raw_header)

  # Keep columns we recognise, rename to unified schema
  keep <- intersect(names(df), names(col_map))
  df   <- df[, keep, drop = FALSE]
  names(df) <- unname(col_map[keep])

  # Some vintages have both "Rmax" and "Rmax [TFlop/s]" both mapped to
  # rmax_tflops; dedupe by keeping first
  df <- df[, !duplicated(names(df)), drop = FALSE]

  # Rescale legacy GFlop/s columns to TFlop/s
  if (rmax_in_gflops && "rmax_tflops" %in% names(df)) {
    df$rmax_tflops <- suppressWarnings(as.numeric(df$rmax_tflops)) / 1000
  }
  if (rpeak_in_gflops && "rpeak_tflops" %in% names(df)) {
    df$rpeak_tflops <- suppressWarnings(as.numeric(df$rpeak_tflops)) / 1000
  }

  df$list_year  <- year
  df$list_month <- month
  df$list_date  <- as.Date(sprintf("%04d-%02d-01", year, month))
  df
}

cat("\n=== Parsing lists ===\n")
all_lists <- pmap(list(lists$local_read, lists$year, lists$month), read_one)
names(all_lists) <- lists$ym

# Drop any NULLs from failed fetches
all_lists <- compact(all_lists)

# ---------------------------------------------------------------------------
# 3. Bind into one long panel
# ---------------------------------------------------------------------------

top500 <- bind_rows(all_lists)

# Coerce types
top500 <- top500 |>
  mutate(
    rank         = as.integer(rank),
    prev_rank    = suppressWarnings(as.integer(prev_rank)),
    install_year = suppressWarnings(as.integer(install_year)),
    rmax_tflops  = suppressWarnings(as.numeric(rmax_tflops)),
    rpeak_tflops = suppressWarnings(as.numeric(rpeak_tflops)),
    cores        = suppressWarnings(as.numeric(cores)),
    site_id      = suppressWarnings(as.integer(site_id)),
    system_id    = suppressWarnings(as.integer(system_id)),
    # normalise whitespace in key free-text fields
    site         = trimws(site),
    country      = trimws(country),
    segment      = trimws(segment),
    manufacturer = trimws(manufacturer)
  )

# (Rmax / Rpeak unit harmonisation is handled per-file in read_one() based
# on the source column header; nothing to do here.)

# ---------------------------------------------------------------------------
# 4. Save
# ---------------------------------------------------------------------------

saveRDS(top500, "data/system/top500_entries.rds")
write.csv(top500, "data/system/top500_entries.csv", row.names = FALSE)

# ---------------------------------------------------------------------------
# 5. Summary
# ---------------------------------------------------------------------------

cat("\n=== TOP500 SYSTEMS DATASET ===\n")
cat(sprintf("Lists fetched:     %d of %d expected\n",
            length(all_lists), nrow(lists)))
cat(sprintf("Total rows:        %d (system-list entries)\n", nrow(top500)))
cat(sprintf("Unique (site,country,system_name): %d\n",
            n_distinct(paste(top500$site, top500$country, top500$system_name))))
cat(sprintf("Unique sites:      %d\n", n_distinct(top500$site)))
cat(sprintf("Unique (site,country): %d\n",
            n_distinct(paste(top500$site, top500$country))))
cat(sprintf("Coverage years:    %d–%d\n",
            min(top500$list_year), max(top500$list_year)))
cat("\nRows per list (should be 500 for each):\n")
print(table(top500$list_year, top500$list_month))

cat("\nSegment values by year (pooled across June/November):\n")
seg_tab <- top500 |>
  count(list_year, segment) |>
  tidyr::pivot_wider(names_from = segment, values_from = n, values_fill = 0)
print(seg_tab)

cat("\nSaved: data/system/top500_entries.rds, .csv\n")
