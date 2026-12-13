# =============================================================================
# run_all.R  -  Reproduce the whole project from the raw CSV
# Run from the project root:  Rscript run_all.R   (about 4 minutes)
# =============================================================================
scripts <- c("R/01_wrangling.R", "R/02_eda.R", "R/03_statistics.R", "R/04_machine_learning.R")
for (s in scripts) {
  message("\n=== Running ", s, " ===")
  source(s, echo = FALSE, local = new.env())
}
message("\nAll steps complete. Figures: outputs/figures | Tables: outputs/tables")
