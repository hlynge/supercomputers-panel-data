# Rebuild everything from scratch. Run from the repository root:
#   Rscript R/run_all.R
for (s in c("R/01_download_top500.R", "R/02_code_sites.R",
            "R/03_system_panel.R",    "R/04_country_year.R")) {
  cat("\n\n########", s, "########\n")
  source(s, local = new.env())
}
