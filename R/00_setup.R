# =============================================================================
# 00_setup.R  -  Shared packages, paths, seed and plot theme
# IS 6114 Data Analytics Project: Predicting Diabetes Risk (Pima Indians data)
# =============================================================================

required <- c("tidyverse", "caret", "randomForest", "pROC", "car", "gridExtra", "e1071")
missing_pkgs <- required[!vapply(required, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing_pkgs) > 0) install.packages(missing_pkgs, repos = "https://cloud.r-project.org")

suppressPackageStartupMessages({
  library(tidyverse)
  library(caret)
  library(randomForest)
  library(pROC)
  library(car)
})

# All paths are relative to the project root (open the .Rproj or setwd() there)
PATHS <- list(
  raw       = "data/raw/pima_indians_diabetes_raw.csv",
  clean     = "data/processed/pima_clean.csv",
  figures   = "outputs/figures",
  tables    = "outputs/tables",
  models    = "outputs/models"
)
for (p in c(PATHS$figures, PATHS$tables, PATHS$models, "data/processed")) {
  dir.create(p, showWarnings = FALSE, recursive = TRUE)
}

SEED <- 2026   # one seed for every random step, so results are reproducible

# Consistent colours: negative = blue, positive = orange
COL_OUTCOME <- c("No diabetes" = "#2C7FB8", "Diabetes" = "#E6550D")

theme_project <- function() {
  theme_minimal(base_size = 11) +
    theme(plot.title = element_text(face = "bold"),
          panel.grid.minor = element_blank(),
          legend.position = "bottom")
}

save_fig <- function(plot, name, width = 7, height = 4.5) {
  ggsave(file.path(PATHS$figures, paste0(name, ".png")), plot,
         width = width, height = height, dpi = 200, bg = "white")
}

save_tab <- function(df, name) {
  write_csv(df, file.path(PATHS$tables, paste0(name, ".csv")))
}
