# Shared helpers for the pipeline. Sourced by the numbered scripts.

suppressPackageStartupMessages({
  library(stringr)
})

# Canonicalise a raw Top500 site string: normalise whitespace, strip
# org-chart prefixes that carry no identifying content (DOE/SC/, CEA/, ...),
# and drop trailing ", City" noise. Used both to build the site list (02) and
# to join site coding back onto system entries (03), so it must stay identical
# in both places — hence one definition here.
clean_site <- function(x) {
  x |>
    str_replace_all("\\s+", " ") |>
    str_trim() |>
    str_remove("^DOE/SC/") |>
    str_remove("^DOE/NNSA/") |>
    str_remove("^DOE/") |>
    str_remove("^NSF/") |>
    str_remove("^NASA/") |>
    str_remove("^DoD/") |>
    str_remove("^CEA/") |>
    str_remove("^GENCI-") |>
    str_remove("^HLRS/") |>
    str_replace_all(",\\s*,", ",") |>
    str_replace_all("\\s+", " ") |>
    str_trim() |>
    str_remove("\\s*,\\s*[A-Z][a-zA-Z ]+$")
}

# Top500 country names -> the naming convention used downstream
# (matches countrycode::countrycode(..., "country.name") for these cases).
country_recode <- c(
  "Korea, South"    = "South Korea",
  "Czech Republic"  = "Czechia",
  "Slovak Republic" = "Slovakia",
  "Saudia Arabia"   = "Saudi Arabia",
  "Hong Kong"       = "Hong Kong SAR China"
)
