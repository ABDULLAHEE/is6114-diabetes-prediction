# =============================================================================
# 04_machine_learning.R  -  Predictive model: will this patient have diabetes?
# Input : data/processed/pima_clean.csv
# Output: outputs/tables/ml_*.csv, outputs/figures/ml_*.png, outputs/models/*.rds
#
# Design
#  - 75/25 stratified train/test split; the test set is touched once, at the end.
#  - Missing values are imputed with training-fold medians INSIDE cross-validation
#    (caret preProcess), so no information leaks from validation/test rows.
#  - Baseline: logistic regression (interpretable, matches Section 4).
#  - Main model: random forest (captures non-linear effects and interactions,
#    such as the age effect found to be non-linear in Section 4).
#  - 10-fold cross-validation repeated 3 times; tuning metric = ROC AUC.
#  - Decision threshold chosen on out-of-fold training predictions (Youden J),
#    never on the test set.
# =============================================================================
source("R/00_setup.R")

pima <- read_csv(PATHS$clean, show_col_types = FALSE)

predictors <- c("pregnancies", "glucose", "blood_pressure", "skin_thickness",
                "insulin", "bmi", "pedigree", "age")
ml_data <- pima |>
  select(all_of(predictors), outcome) |>
  mutate(outcome = factor(if_else(outcome == "Diabetes", "Yes", "No"), levels = c("Yes", "No")))
# caret treats the FIRST level as the positive class -> "Yes" (diabetes)

# ---- 1. Train / test split -------------------------------------------------
set.seed(SEED)
train_idx <- createDataPartition(ml_data$outcome, p = 0.75, list = FALSE)
train <- ml_data[train_idx, ]
test  <- ml_data[-train_idx, ]
split_summary <- bind_rows(
  count(train, outcome) |> mutate(set = "Train"),
  count(test, outcome)  |> mutate(set = "Test")
) |> group_by(set) |> mutate(pct = round(100 * n / sum(n), 1)) |> ungroup()
print(split_summary)
save_tab(split_summary, "ml_split_summary")

# ---- 2. Cross-validation set-up -----------------------------------------
ctrl <- trainControl(method = "repeatedcv", number = 10, repeats = 3,
                     classProbs = TRUE, summaryFunction = twoClassSummary,
                     savePredictions = "final")

# ---- 3. Baseline: logistic regression ------------------------------------
set.seed(SEED)
fit_logit <- train(outcome ~ ., data = train, method = "glm", family = binomial,
                   preProcess = c("medianImpute", "center", "scale"),
                   metric = "ROC", trControl = ctrl, na.action = na.pass)
print(fit_logit)

# ---- 4. Random forest with hyperparameter tuning --------------------------
# mtry (predictors tried at each split) is tuned by caret over 1..8.
# nodesize (minimum leaf size) is tuned with an outer loop over 1, 5, 10, 20.
rf_grid <- expand.grid(mtry = 1:8)
rf_runs <- map(c(1, 5, 10, 20), function(ns) {
  set.seed(SEED)
  fit <- train(outcome ~ ., data = train, method = "rf",
               preProcess = "medianImpute", ntree = 500, nodesize = ns,
               metric = "ROC", tuneGrid = rf_grid, trControl = ctrl, na.action = na.pass)
  fit$results$nodesize <- ns
  fit
})
rf_tuning <- map_dfr(rf_runs, "results") |>
  select(nodesize, mtry, ROC, Sens, Spec, ROCSD) |>
  arrange(desc(ROC))
print(head(rf_tuning, 8))
save_tab(mutate(rf_tuning, across(c(ROC, Sens, Spec, ROCSD), ~ round(.x, 4))), "ml_rf_tuning_grid")

best_ns <- rf_tuning$nodesize[1]
fit_rf <- rf_runs[[which(c(1, 5, 10, 20) == best_ns)]]
cat("Best random forest: nodesize =", best_ns, ", mtry =", fit_rf$bestTune$mtry, "\n")

p_tune <- ggplot(map_dfr(rf_runs, "results"),
                 aes(mtry, ROC, colour = factor(nodesize))) +
  geom_line() + geom_point() +
  scale_x_continuous(breaks = 1:8) +
  labs(title = "Random forest tuning: cross-validated ROC AUC",
       x = "mtry (variables tried per split)", y = "CV ROC AUC (10-fold x 3)",
       colour = "nodesize") +
  theme_project()
save_fig(p_tune, "ml_01_rf_tuning", height = 4)

# ---- 5. Compare models on cross-validation ---------------------------------
resamps <- resamples(list(LogisticRegression = fit_logit, RandomForest = fit_rf))
cv_compare <- summary(resamps)$statistics$ROC |>
  as_tibble(rownames = "model") |>
  select(model, min = Min., median = Median, mean = Mean, max = Max.)
cv_diff <- diff(resamps)
# diff() table: upper triangle = mean difference, lower triangle = p-value
cv_diff_tab <- summary(cv_diff)$table$ROC
cv_compare <- cv_compare |>
  mutate(mean_diff_vs_other = as.numeric(cv_diff_tab[1, 2]),
         paired_t_p = as.numeric(cv_diff_tab[2, 1]))
print(cv_compare)
save_tab(mutate(cv_compare, across(where(is.numeric), ~ round(.x, 4))), "ml_cv_auc_comparison")

# ---- 6. Decision threshold from out-of-fold training predictions -------------
pick_threshold <- function(fit) {
  oof <- fit$pred
  if (!is.null(fit$bestTune) && "mtry" %in% names(fit$bestTune))
    oof <- filter(oof, mtry == fit$bestTune$mtry)
  r <- roc(oof$obs, oof$Yes, levels = c("No", "Yes"), direction = "<", quiet = TRUE)
  as.numeric(coords(r, "best", best.method = "youden", ret = "threshold", transpose = TRUE)[1])
}
thresholds <- c(LogisticRegression = pick_threshold(fit_logit),
                RandomForest = pick_threshold(fit_rf))
print(thresholds)

# ---- 7. Final evaluation on the untouched test set ----------------------
evaluate <- function(fit, name, threshold) {
  prob <- predict(fit, newdata = test, type = "prob", na.action = na.pass)$Yes
  roc_obj <- roc(test$outcome, prob, levels = c("No", "Yes"), direction = "<", quiet = TRUE)
  map_dfr(c(0.5, threshold), function(th) {
    pred <- factor(if_else(prob >= th, "Yes", "No"), levels = c("Yes", "No"))
    cm <- confusionMatrix(pred, test$outcome, positive = "Yes")
    tibble(model = name, threshold = round(th, 3),
           accuracy = cm$overall["Accuracy"], kappa = cm$overall["Kappa"],
           sensitivity = cm$byClass["Sensitivity"], specificity = cm$byClass["Specificity"],
           precision = cm$byClass["Precision"], f1 = cm$byClass["F1"],
           auc = as.numeric(auc(roc_obj)),
           TP = cm$table["Yes", "Yes"], FN = cm$table["No", "Yes"],
           FP = cm$table["Yes", "No"], TN = cm$table["No", "No"])
  }) |> mutate(threshold_rule = c("Default 0.5", "Youden (CV)"))
}
test_results <- bind_rows(
  evaluate(fit_logit, "Logistic regression", thresholds["LogisticRegression"]),
  evaluate(fit_rf, "Random forest", thresholds["RandomForest"])
)
print(test_results, width = Inf)
save_tab(mutate(test_results, across(accuracy:auc, ~ round(.x, 3))), "ml_test_metrics")

# AUC confidence intervals and DeLong test between the two models
prob_logit <- predict(fit_logit, test, type = "prob", na.action = na.pass)$Yes
prob_rf    <- predict(fit_rf, test, type = "prob", na.action = na.pass)$Yes
roc_logit <- roc(test$outcome, prob_logit, levels = c("No", "Yes"), direction = "<", quiet = TRUE)
roc_rf    <- roc(test$outcome, prob_rf, levels = c("No", "Yes"), direction = "<", quiet = TRUE)
delong <- roc.test(roc_logit, roc_rf, method = "delong")
auc_ci <- tibble(
  model = c("Logistic regression", "Random forest"),
  auc = c(auc(roc_logit), auc(roc_rf)),
  ci_low = c(ci.auc(roc_logit)[1], ci.auc(roc_rf)[1]),
  ci_high = c(ci.auc(roc_logit)[3], ci.auc(roc_rf)[3]),
  delong_p_difference = delong$p.value
) |> mutate(across(where(is.numeric), ~ round(.x, 3)))
print(auc_ci)
save_tab(auc_ci, "ml_test_auc_ci")

# ---- 8. Figures -------------------------------------------------------------
roc_df <- bind_rows(
  tibble(model = sprintf("Logistic regression (AUC %.3f)", auc(roc_logit)),
         fpr = 1 - roc_logit$specificities, tpr = roc_logit$sensitivities),
  tibble(model = sprintf("Random forest (AUC %.3f)", auc(roc_rf)),
         fpr = 1 - roc_rf$specificities, tpr = roc_rf$sensitivities)
)
p_roc <- ggplot(roc_df, aes(fpr, tpr, colour = model)) +
  geom_abline(linetype = "dashed", colour = "grey60") +
  geom_path(linewidth = 1) +
  scale_colour_manual(values = c("#2C7FB8", "#E6550D"), name = NULL) +
  coord_equal() +
  labs(title = "ROC curves on the held-out test set (n = 192)",
       x = "False positive rate (1 - specificity)", y = "True positive rate (sensitivity)") +
  theme_project() + theme(legend.position = c(0.65, 0.15))
save_fig(p_roc, "ml_02_roc_curves", width = 6, height = 6)

imp <- varImp(fit_rf, scale = TRUE)$importance |>
  as_tibble(rownames = "variable") |>
  rename(importance = Overall) |>
  arrange(desc(importance))
save_tab(mutate(imp, importance = round(importance, 1)), "ml_rf_variable_importance")
p_imp <- ggplot(imp, aes(importance, reorder(variable, importance))) +
  geom_col(fill = "#E6550D", width = 0.65) +
  geom_text(aes(label = round(importance)), hjust = -0.2, size = 3.3) +
  expand_limits(x = 110) +
  labs(title = "Random forest variable importance (scaled 0-100)", x = "Importance", y = NULL) +
  theme_project()
save_fig(p_imp, "ml_03_variable_importance", height = 4)

cm_plot_data <- test_results |>
  filter(threshold_rule == "Youden (CV)") |>
  select(model, TP, FN, FP, TN) |>
  pivot_longer(-model, names_to = "cell", values_to = "n") |>
  mutate(actual = if_else(cell %in% c("TP", "FN"), "Diabetes", "No diabetes"),
         predicted = if_else(cell %in% c("TP", "FP"), "Diabetes", "No diabetes"),
         correct = cell %in% c("TP", "TN"))
p_cm <- ggplot(cm_plot_data, aes(predicted, actual, fill = correct)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = paste0(cell, "\n", n)), size = 4.5) +
  facet_wrap(~ model) +
  scale_fill_manual(values = c("TRUE" = "#C7E9C0", "FALSE" = "#FDD0A2"), guide = "none") +
  labs(title = "Test-set confusion matrices (Youden threshold)",
       x = "Predicted", y = "Actual") +
  theme_project()
save_fig(p_cm, "ml_04_confusion_matrices", width = 8, height = 3.8)

# ---- 9. Save models --------------------------------------------------------
saveRDS(fit_logit, file.path(PATHS$models, "logistic_regression.rds"))
saveRDS(fit_rf, file.path(PATHS$models, "random_forest.rds"))
writeLines(capture.output(sessionInfo()), "outputs/session_info.txt")
cat("Machine learning complete.\n")
