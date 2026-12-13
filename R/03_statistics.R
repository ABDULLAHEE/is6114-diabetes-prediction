# =============================================================================
# 03_statistics.R  -  Hypothesis tests and logistic regression
# Input : data/processed/pima_clean.csv
# Output: outputs/tables/stats_*.csv, outputs/figures/stats_*.png
# =============================================================================
source("R/00_setup.R")

pima <- read_csv(PATHS$clean, show_col_types = FALSE) |>
  mutate(outcome   = factor(outcome, levels = names(COL_OUTCOME)),
         age_group = factor(age_group, levels = c("21-30", "31-40", "41-50", "51+")),
         bmi_class = factor(bmi_class, levels = c("Underweight", "Normal", "Overweight", "Obese")))

numeric_vars <- c("pregnancies", "glucose", "blood_pressure", "skin_thickness",
                  "insulin", "bmi", "pedigree", "age")

# ---- 1. Normality check (decides parametric vs non-parametric) ------------
normality <- map_dfr(numeric_vars, function(v) {
  x <- na.omit(pima[[v]])
  tibble(variable = v, shapiro_W = unname(shapiro.test(x)$statistic),
         p_value = shapiro.test(x)$p.value)
}) |> mutate(normal_at_5pct = p_value > 0.05)
print(normality)
save_tab(mutate(normality, across(c(shapiro_W), ~ round(.x, 3)),
                p_value = signif(p_value, 3)), "stats_shapiro_normality")

# ---- 2. Group comparisons: diabetic vs non-diabetic -----------------------
# No variable is normal (Shapiro-Wilk p < 0.05), so the Wilcoxon rank-sum
# test is the primary test. Welch's t-test is reported alongside because
# n > 250 per group makes it robust too; both agree on every variable.
group_tests <- map_dfr(numeric_vars, function(v) {
  d <- pima |> filter(!is.na(.data[[v]]))
  w <- wilcox.test(as.formula(paste(v, "~ outcome")), data = d, exact = FALSE)
  t <- t.test(as.formula(paste(v, "~ outcome")), data = d)
  tibble(variable = v,
         median_no = median(d[[v]][d$outcome == "No diabetes"]),
         median_yes = median(d[[v]][d$outcome == "Diabetes"]),
         wilcoxon_p = w$p.value,
         welch_t = unname(t$statistic), welch_p = t$p.value)
}) |>
  mutate(wilcoxon_p_holm = p.adjust(wilcoxon_p, method = "holm"),
         significant = wilcoxon_p_holm < 0.05)
print(group_tests, width = Inf)
save_tab(group_tests |> mutate(across(c(median_no, median_yes, welch_t), ~ round(.x, 2)),
                               across(ends_with("_p") | ends_with("holm"), ~ signif(.x, 3))),
         "stats_group_tests")

# ---- 3. Chi-square tests of association -----------------------------------
chi <- function(var) {
  tab <- table(pima[[var]], pima$outcome)
  ct <- chisq.test(tab)
  n <- sum(tab); k <- min(dim(tab)) - 1
  tibble(variable = var, chi_sq = unname(ct$statistic), df = unname(ct$parameter),
         p_value = ct$p.value, cramers_v = sqrt(unname(ct$statistic) / (n * k)),
         min_expected = min(ct$expected))
}
# Only 15 patients are underweight (expected count < 5 in one cell), so
# Underweight is merged with Normal to meet the chi-square assumption.
pima <- pima |>
  mutate(bmi_class3 = fct_collapse(bmi_class, "Under/Normal" = c("Underweight", "Normal")))
chi_tests <- bind_rows(chi("age_group"), chi("bmi_class3"))
print(chi_tests)
save_tab(mutate(chi_tests, across(c(chi_sq, cramers_v, min_expected), ~ round(.x, 3)),
                p_value = signif(p_value, 3)), "stats_chi_square")

# ---- 4. Logistic regression ----------------------------------------------
# Predictors: the six variables with < 5% missing. Skin fold (30% missing)
# and insulin (49% missing) are excluded so that the model is fitted on 724
# complete cases instead of ~390. Predictors are z-standardised, so each
# odds ratio is the change in odds per 1 standard deviation.
model_vars <- c("pregnancies_z", "glucose_z", "blood_pressure_z", "bmi_z", "pedigree_z", "age_z")
reg_data <- pima |>
  select(outcome, all_of(model_vars)) |>
  drop_na()
cat("Logistic regression on", nrow(reg_data), "complete cases\n")

logit <- glm(outcome ~ ., data = reg_data, family = binomial)
print(summary(logit))

ci <- suppressMessages(confint.default(logit))
logit_table <- tibble(
  term = names(coef(logit)),
  estimate = coef(logit),
  std_error = summary(logit)$coefficients[, 2],
  z = summary(logit)$coefficients[, 3],
  p_value = summary(logit)$coefficients[, 4],
  odds_ratio = exp(coef(logit)),
  or_low = exp(ci[, 1]), or_high = exp(ci[, 2])
)
save_tab(logit_table |> mutate(across(c(estimate, std_error, z, odds_ratio, or_low, or_high),
                                      ~ round(.x, 3)), p_value = signif(p_value, 3)),
         "stats_logistic_regression")

# Model fit
null_model <- glm(outcome ~ 1, data = reg_data, family = binomial)
lr <- anova(null_model, logit, test = "LRT")
fit <- tibble(
  n = nrow(reg_data),
  aic = AIC(logit),
  null_deviance = logit$null.deviance,
  residual_deviance = logit$deviance,
  lr_chisq = lr$Deviance[2], lr_df = lr$Df[2], lr_p = lr$`Pr(>Chi)`[2],
  mcfadden_r2 = 1 - logit$deviance / logit$null.deviance
)
print(fit)
save_tab(mutate(fit, across(where(is.numeric), ~ signif(.x, 4))), "stats_logistic_fit")

# Assumption checks: multicollinearity (VIF) and influential points
vifs <- tibble(term = names(vif(logit)), vif = round(unname(vif(logit)), 2))
print(vifs)
save_tab(vifs, "stats_vif")
cooks <- cooks.distance(logit)
cat("Points with Cook's distance > 4/n:", sum(cooks > 4 / nrow(reg_data)),
    "| max Cook's D:", round(max(cooks), 3), "\n")

# Linearity of the logit: Box-Tidwell style check on the raw scale
bt_data <- pima |>
  select(outcome, glucose, bmi, age, pedigree, blood_pressure, pregnancies) |>
  drop_na() |>
  mutate(preg1 = pregnancies + 1)
bt <- glm(outcome ~ glucose + bmi + age + pedigree + blood_pressure + preg1 +
            I(glucose * log(glucose)) + I(bmi * log(bmi)) + I(age * log(age)) +
            I(pedigree * log(pedigree)) + I(blood_pressure * log(blood_pressure)) +
            I(preg1 * log(preg1)),
          data = bt_data, family = binomial)
bt_terms <- summary(bt)$coefficients
box_tidwell <- tibble(term = rownames(bt_terms), p_value = bt_terms[, 4]) |>
  filter(str_detect(term, "log")) |>
  mutate(term = str_extract(term, "(?<=I\\()[a-z_0-9]+"), p_value = signif(p_value, 3))
print(box_tidwell)
save_tab(box_tidwell, "stats_box_tidwell")

# Age and pedigree fail the linearity check, so a refined model adds
# log(pedigree) and a quadratic age term. It is compared with the main model.
refined_data <- pima |>
  select(outcome, pregnancies_z, glucose_z, blood_pressure_z, bmi_z, log_pedigree, age) |>
  drop_na() |>
  mutate(age_c = (age - mean(age)) / 10)
refined <- glm(outcome ~ pregnancies_z + glucose_z + blood_pressure_z + bmi_z +
                 log_pedigree + age_c + I(age_c^2), data = refined_data, family = binomial)
print(summary(refined))
model_comparison <- tibble(
  model = c("Main (linear terms)", "Refined (log pedigree + age^2)"),
  aic = c(AIC(logit), AIC(refined)),
  mcfadden_r2 = c(1 - logit$deviance / logit$null.deviance,
                  1 - refined$deviance / refined$null.deviance)
) |> mutate(across(where(is.numeric), ~ round(.x, 3)))
print(model_comparison)
save_tab(model_comparison, "stats_model_comparison")
refined_terms <- as_tibble(summary(refined)$coefficients, rownames = "term") |>
  rename(estimate = Estimate, std_error = `Std. Error`, z = `z value`, p_value = `Pr(>|z|)`) |>
  mutate(across(c(estimate, std_error, z), ~ round(.x, 3)), p_value = signif(p_value, 3))
save_tab(refined_terms, "stats_refined_model")

# Odds-ratio forest plot
or_plot_data <- logit_table |>
  filter(term != "(Intercept)") |>
  mutate(label = dplyr::recode(term, pregnancies_z = "Pregnancies", glucose_z = "Glucose",
                        blood_pressure_z = "Diastolic BP", bmi_z = "BMI",
                        pedigree_z = "Pedigree function", age_z = "Age"),
         sig = if_else(p_value < 0.05, "p < 0.05", "not significant"))
p_or <- ggplot(or_plot_data, aes(odds_ratio, reorder(label, odds_ratio), colour = sig)) +
  geom_vline(xintercept = 1, linetype = "dashed", colour = "grey50") +
  geom_errorbarh(aes(xmin = or_low, xmax = or_high), height = 0.2) +
  geom_point(size = 3) +
  geom_text(aes(label = sprintf("%.2f", odds_ratio)), vjust = -1, size = 3.2, show.legend = FALSE) +
  scale_colour_manual(values = c("p < 0.05" = "#E6550D", "not significant" = "grey55"), name = NULL) +
  scale_x_log10() +
  labs(title = "Odds ratios per 1 SD increase (95% CI), logistic regression",
       x = "Odds ratio (log scale)", y = NULL) +
  theme_project()
save_fig(p_or, "stats_01_odds_ratios", height = 4)

# Interpretation helper: what a 1 SD change means in raw units
sd_units <- pima |>
  summarise(across(c(pregnancies, glucose, blood_pressure, bmi, pedigree, age),
                   ~ sd(.x, na.rm = TRUE))) |>
  pivot_longer(everything(), names_to = "variable", values_to = "one_sd") |>
  mutate(one_sd = round(one_sd, 2))
save_tab(sd_units, "stats_sd_units")
print(sd_units)
