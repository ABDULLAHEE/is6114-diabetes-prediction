# =============================================================================
# 01_wrangling.R  -  Data cleaning and transformation
# Input : data/raw/pima_indians_diabetes_raw.csv  (768 rows x 9 columns)
# Output: data/processed/pima_clean.csv + wrangling log tables
# =============================================================================
source("R/00_setup.R")

# ---- 1. Load and inspect ----------------------------------------------------
raw <- read_csv(PATHS$raw, show_col_types = FALSE)
cat("Raw data:", nrow(raw), "rows x", ncol(raw), "columns\n")
glimpse(raw)

# ---- 2. Rename to consistent snake_case -------------------------------------
pima <- raw |>
  rename(pregnancies   = Pregnancies,
         glucose       = Glucose,
         blood_pressure = BloodPressure,
         skin_thickness = SkinThickness,
         insulin       = Insulin,
         bmi           = BMI,
         pedigree      = DiabetesPedigreeFunction,
         age           = Age,
         outcome       = Outcome) |>
  mutate(patient_id = row_number(), .before = 1)

# ---- 3. Duplicates ----------------------------------------------------------
n_dupes <- sum(duplicated(select(pima, -patient_id)))
cat("Duplicate records:", n_dupes, "\n")

# ---- 4. Missing data: zeros that are biologically impossible ----------------
# The source file has no NA values, but 0 is recorded where a measurement was
# not taken. A living adult cannot have 0 glucose, blood pressure, skin-fold
# thickness, insulin or BMI, so these zeros are recoded to NA.
# (0 pregnancies is valid and is kept.)
zero_as_missing <- c("glucose", "blood_pressure", "skin_thickness", "insulin", "bmi")

missing_log <- pima |>
  summarise(across(all_of(zero_as_missing), ~ sum(.x == 0))) |>
  pivot_longer(everything(), names_to = "variable", values_to = "zeros_recoded_to_NA") |>
  mutate(pct_missing = round(100 * zeros_recoded_to_NA / nrow(pima), 1))
print(missing_log)
save_tab(missing_log, "wrangling_missing_values")

pima <- pima |>
  mutate(across(all_of(zero_as_missing), ~ na_if(.x, 0)))

# Rows with missing values in the core clinical variables
cat("Rows with any NA:", sum(!complete.cases(pima)), "\n")
cat("Rows complete on glucose, blood pressure and BMI:",
    sum(complete.cases(select(pima, glucose, blood_pressure, bmi))), "\n")

# ---- 5. Data type conversions ------------------------------------------------
pima <- pima |>
  mutate(
    pregnancies = as.integer(pregnancies),
    glucose     = as.integer(glucose),
    blood_pressure = as.integer(blood_pressure),
    skin_thickness = as.integer(skin_thickness),
    insulin     = as.integer(insulin),
    age         = as.integer(age),
    # 0/1 integer -> labelled factor (needed for chi-square tests and caret)
    outcome     = factor(outcome, levels = c(0, 1),
                         labels = c("No diabetes", "Diabetes"))
  )

# ---- 6. Derived categorical variables ---------------------------------------
pima <- pima |>
  mutate(
    bmi_class   = cut(bmi, breaks = c(0, 18.5, 25, 30, Inf), right = FALSE,
                      labels = c("Underweight", "Normal", "Overweight", "Obese")),
    age_group   = cut(age, breaks = c(20, 30, 40, 50, Inf), right = TRUE,
                      labels = c("21-30", "31-40", "41-50", "51+")),
    glucose_band = cut(glucose, breaks = c(0, 140, 200, Inf), right = FALSE,
                       labels = c("Normal (<140)", "Impaired (140-199)", "Diabetic range (200+)")),
    insulin_missing = factor(if_else(is.na(insulin), "Not measured", "Measured"))
  )

# ---- 7. Merging: join reference tables --------------------------------------
# WHO BMI reference table and an OGTT glucose reference table are joined on
# the derived keys, adding clinical descriptions used in reports and plots.
bmi_reference <- tibble(
  bmi_class = factor(c("Underweight", "Normal", "Overweight", "Obese"),
                     levels = levels(pima$bmi_class)),
  bmi_range = c("< 18.5", "18.5 - 24.9", "25.0 - 29.9", ">= 30.0"),
  who_risk  = c("Increased (nutritional)", "Average", "Increased", "High")
)
glucose_reference <- tibble(
  glucose_band = factor(levels(pima$glucose_band), levels = levels(pima$glucose_band)),
  ogtt_interpretation = c("Normal glucose tolerance",
                          "Impaired glucose tolerance (pre-diabetes)",
                          "Consistent with diabetes")
)

n_before <- nrow(pima)
pima <- pima |>
  left_join(bmi_reference, by = "bmi_class") |>
  left_join(glucose_reference, by = "glucose_band")
stopifnot(nrow(pima) == n_before)   # joins must not add or drop rows

# ---- 8. Standardise numeric variables (z-scores) -----------------------------
# Standardised copies (suffix _z) put all predictors on one scale, so
# regression coefficients become "per 1 SD" effects and are comparable.
numeric_vars <- c("pregnancies", "glucose", "blood_pressure", "skin_thickness",
                  "insulin", "bmi", "pedigree", "age")
pima <- pima |>
  mutate(across(all_of(numeric_vars),
                ~ as.numeric(scale(.x)), .names = "{.col}_z"))

# Pedigree is strongly right-skewed: add a log transform for modelling checks
pima <- pima |> mutate(log_pedigree = log(pedigree))

# ---- 9. Outlier flags (kept, not deleted) -----------------------------------
# Values beyond 1.5 x IQR are flagged. They are plausible clinical values,
# so they stay in the data; the flag is used in EDA.
iqr_flag <- function(x) {
  q <- quantile(x, c(.25, .75), na.rm = TRUE); i <- q[2] - q[1]
  !is.na(x) & (x < q[1] - 1.5 * i | x > q[2] + 1.5 * i)
}
outlier_log <- pima |>
  summarise(across(all_of(numeric_vars), ~ sum(iqr_flag(.x)))) |>
  pivot_longer(everything(), names_to = "variable", values_to = "iqr_outliers")
print(outlier_log)
save_tab(outlier_log, "wrangling_outliers")

# ---- 10. Filtering / subsetting examples used downstream --------------------
analysis_vars <- c("pregnancies", "glucose", "blood_pressure", "bmi", "pedigree", "age")
complete_core <- pima |> filter(if_all(all_of(analysis_vars), ~ !is.na(.x)))
cat("Complete-case subset for regression:", nrow(complete_core), "rows\n")

# ---- 11. Reshaping: wide -> long for faceted plots, long -> wide summary ----
pima_long <- pima |>
  select(patient_id, outcome, all_of(numeric_vars)) |>
  pivot_longer(all_of(numeric_vars), names_to = "variable", values_to = "value")

median_by_outcome <- pima_long |>
  group_by(variable, outcome) |>
  summarise(median = median(value, na.rm = TRUE), .groups = "drop") |>
  pivot_wider(names_from = outcome, values_from = median)
print(median_by_outcome)
save_tab(median_by_outcome, "wrangling_median_by_outcome_wide")

# ---- 12. Save --------------------------------------------------------------
write_csv(pima, PATHS$clean)
write_csv(pima_long, "data/processed/pima_long.csv")

wrangling_summary <- tibble(
  step = c("Raw rows", "Duplicates found", "Zeros recoded to NA (total cells)",
           "Rows complete on core predictors", "Final columns"),
  value = c(nrow(raw), n_dupes, sum(missing_log$zeros_recoded_to_NA),
            nrow(complete_core), ncol(pima))
)
save_tab(wrangling_summary, "wrangling_summary")
cat("Saved", PATHS$clean, "-", nrow(pima), "rows x", ncol(pima), "columns\n")
