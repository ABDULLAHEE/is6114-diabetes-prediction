# =============================================================================
# 02_eda.R  -  Exploratory data analysis and visualisation
# Input : data/processed/pima_clean.csv
# Output: outputs/figures/eda_*.png, outputs/tables/eda_*.csv
# =============================================================================
source("R/00_setup.R")

pima <- read_csv(PATHS$clean, show_col_types = FALSE) |>
  mutate(outcome   = factor(outcome, levels = names(COL_OUTCOME)),
         bmi_class = factor(bmi_class, levels = c("Underweight", "Normal", "Overweight", "Obese")),
         age_group = factor(age_group, levels = c("21-30", "31-40", "41-50", "51+")),
         glucose_band = factor(glucose_band, levels = c("Normal (<140)", "Impaired (140-199)",
                                                        "Diabetic range (200+)")))

numeric_vars <- c("pregnancies", "glucose", "blood_pressure", "skin_thickness",
                  "insulin", "bmi", "pedigree", "age")
var_labels <- c(pregnancies = "Pregnancies", glucose = "Glucose (mg/dL)",
                blood_pressure = "Diastolic BP (mm Hg)", skin_thickness = "Skin fold (mm)",
                insulin = "Insulin (mu U/mL)", bmi = "BMI (kg/m2)",
                pedigree = "Pedigree function", age = "Age (years)")

# ---- 1. Summary statistics ------------------------------------------------
summary_stats <- pima |>
  select(all_of(numeric_vars)) |>
  pivot_longer(everything(), names_to = "variable") |>
  group_by(variable) |>
  summarise(n = sum(!is.na(value)), missing = sum(is.na(value)),
            mean = mean(value, na.rm = TRUE), sd = sd(value, na.rm = TRUE),
            min = min(value, na.rm = TRUE), q1 = quantile(value, .25, na.rm = TRUE),
            median = median(value, na.rm = TRUE), q3 = quantile(value, .75, na.rm = TRUE),
            max = max(value, na.rm = TRUE),
            skewness = e1071::skewness(value, na.rm = TRUE)) |>
  mutate(variable = factor(variable, levels = numeric_vars)) |>
  arrange(variable) |>
  mutate(across(where(is.numeric), ~ round(.x, 2)))
print(summary_stats, width = Inf)
save_tab(summary_stats, "eda_summary_statistics")

by_outcome <- pima |>
  select(outcome, all_of(numeric_vars)) |>
  pivot_longer(-outcome, names_to = "variable") |>
  group_by(variable, outcome) |>
  summarise(mean = mean(value, na.rm = TRUE), sd = sd(value, na.rm = TRUE), .groups = "drop") |>
  mutate(cell = sprintf("%.1f (%.1f)", mean, sd)) |>
  select(variable, outcome, cell) |>
  pivot_wider(names_from = outcome, values_from = cell) |>
  mutate(variable = factor(variable, levels = numeric_vars)) |>
  arrange(variable)
save_tab(by_outcome, "eda_mean_sd_by_outcome")

class_balance <- count(pima, outcome) |> mutate(pct = round(100 * n / sum(n), 1))
print(class_balance)
save_tab(class_balance, "eda_class_balance")

# ---- 2. Missing-value profile --------------------------------------------
miss <- pima |>
  summarise(across(all_of(numeric_vars), ~ mean(is.na(.x)) * 100)) |>
  pivot_longer(everything(), names_to = "variable", values_to = "pct") |>
  mutate(label = var_labels[variable])
p_miss <- ggplot(miss, aes(reorder(label, pct), pct)) +
  geom_col(fill = "#636363") +
  geom_text(aes(label = sprintf("%.1f%%", pct)), hjust = -0.15, size = 3.3) +
  coord_flip() + expand_limits(y = 58) +
  labs(title = "Share of missing values after recoding impossible zeros",
       x = NULL, y = "% of 768 records missing") +
  theme_project()
save_fig(p_miss, "eda_01_missing_values", height = 3.6)

# ---- 3. Histograms (distributions) ---------------------------------------
pima_long <- pima |>
  select(outcome, all_of(numeric_vars)) |>
  pivot_longer(-outcome, names_to = "variable") |>
  filter(!is.na(value)) |>
  mutate(variable = factor(var_labels[variable], levels = var_labels))

p_hist <- ggplot(pima_long, aes(value, fill = outcome)) +
  geom_histogram(bins = 25, alpha = 0.65, position = "identity", colour = NA) +
  facet_wrap(~ variable, scales = "free", ncol = 4) +
  scale_fill_manual(values = COL_OUTCOME, name = NULL) +
  labs(title = "Distribution of each clinical measure by outcome", x = NULL, y = "Count") +
  theme_project()
save_fig(p_hist, "eda_02_histograms", width = 10, height = 5.2)

# ---- 4. Box plots by outcome ---------------------------------------------
p_box <- ggplot(pima_long, aes(outcome, value, fill = outcome)) +
  geom_boxplot(outlier.alpha = 0.4, width = 0.6) +
  facet_wrap(~ variable, scales = "free_y", ncol = 4) +
  scale_fill_manual(values = COL_OUTCOME, guide = "none") +
  labs(title = "Diabetic patients are higher on every measure, most clearly glucose",
       x = NULL, y = NULL) +
  theme_project()
save_fig(p_box, "eda_03_boxplots", width = 10, height = 5.2)

# ---- 5. Correlation heatmap ----------------------------------------------
cor_mat <- cor(select(pima, all_of(numeric_vars)), use = "pairwise.complete.obs")
cor_df <- as.data.frame(as.table(cor_mat)) |>
  rename(x = Var1, y = Var2, r = Freq) |>
  mutate(x = factor(var_labels[as.character(x)], levels = var_labels),
         y = factor(var_labels[as.character(y)], levels = rev(var_labels)))
p_cor <- ggplot(cor_df, aes(x, y, fill = r)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = sprintf("%.2f", r)), size = 3) +
  scale_fill_gradient2(low = "#2C7FB8", mid = "white", high = "#E6550D", limits = c(-1, 1)) +
  labs(title = "Pairwise correlations (pairwise complete observations)", x = NULL, y = NULL) +
  theme_project() + theme(axis.text.x = element_text(angle = 35, hjust = 1),
                          legend.position = "right")
save_fig(p_cor, "eda_04_correlation_heatmap", width = 7.5, height = 6)
save_tab(as_tibble(round(cor_mat, 3), rownames = "variable"), "eda_correlation_matrix")

# ---- 6. Scatter: glucose vs BMI ------------------------------------------
p_scatter <- pima |>
  filter(!is.na(glucose), !is.na(bmi)) |>
  ggplot(aes(glucose, bmi, colour = outcome)) +
  geom_point(alpha = 0.6, size = 1.6) +
  geom_vline(xintercept = 140, linetype = "dashed", colour = "grey40") +
  annotate("text", x = 143, y = 64, label = "140 mg/dL\n(OGTT impaired)", hjust = 0, size = 3) +
  scale_colour_manual(values = COL_OUTCOME, name = NULL) +
  labs(title = "High glucose and high BMI together mark most diabetic cases",
       x = "2-hour glucose (mg/dL)", y = "BMI (kg/m2)") +
  theme_project()
save_fig(p_scatter, "eda_05_scatter_glucose_bmi")

# ---- 7. Diabetes rate by group (uses the merged reference categories) -----
rate_by <- function(df, var) {
  df |> filter(!is.na({{ var }})) |>
    group_by(group = {{ var }}) |>
    summarise(n = n(), rate = mean(outcome == "Diabetes") * 100, .groups = "drop")
}
rates <- bind_rows(
  rate_by(pima, age_group)    |> mutate(dimension = "Age group"),
  rate_by(pima, bmi_class)    |> mutate(dimension = "BMI class (WHO)"),
  rate_by(pima, glucose_band) |> mutate(dimension = "Glucose band (OGTT)")
) |> mutate(group = fct_inorder(as.character(group)))
save_tab(mutate(rates, rate = round(rate, 1)), "eda_diabetes_rate_by_group")

p_rates <- ggplot(rates, aes(group, rate)) +
  geom_col(fill = "#E6550D", width = 0.65) +
  geom_text(aes(label = sprintf("%.0f%%\n(n=%d)", rate, n)), vjust = -0.2, size = 2.9) +
  facet_wrap(~ dimension, scales = "free_x") +
  scale_y_continuous(limits = c(0, 115), breaks = seq(0, 100, 25)) +
  labs(title = "Diabetes prevalence rises with age, BMI class and glucose band",
       x = NULL, y = "% with diabetes") +
  theme_project() + theme(axis.text.x = element_text(angle = 20, hjust = 1))
save_fig(p_rates, "eda_06_prevalence_by_group", width = 10, height = 4.6)

# ---- 8. Anomalies worth noting -------------------------------------------
anomalies <- tibble(
  check = c("Pregnancies >= 13", "Insulin > 600", "Pedigree > 2.0",
            "Diastolic BP < 40", "Skin fold > 80 mm", "BMI > 55"),
  records = c(sum(pima$pregnancies >= 13), sum(pima$insulin > 600, na.rm = TRUE),
              sum(pima$pedigree > 2), sum(pima$blood_pressure < 40, na.rm = TRUE),
              sum(pima$skin_thickness > 80, na.rm = TRUE), sum(pima$bmi > 55, na.rm = TRUE))
)
print(anomalies)
save_tab(anomalies, "eda_anomalies")

cat("EDA complete:", length(list.files(PATHS$figures, "^eda_")), "figures saved\n")
