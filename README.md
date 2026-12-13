# Predicting Diabetes from Routine Clinical Measures

**IS 6114 Data Analytics – Course Project, First Semester 2026/2027**

Group: Abdulmalik Almonif · [Group member 2] · [Group member 3]

## Question

Can routine clinical measures (glucose, BMI, age, blood pressure, family history and others) identify which patients have diabetes, and which measures matter most?

## Dataset

**Pima Indians Diabetes Database** (healthcare), originally from the US National Institute of Diabetes and Digestive and Kidney Diseases (Smith et al., 1988) and distributed through the UCI Machine Learning Repository. The copy used here comes from the `mlbench` R package.

- 768 rows × 9 columns: 8 numeric predictors and 1 binary outcome
- Female patients of Pima Indian heritage, aged 21 or older
- 34.9% of patients have diabetes
- Missing values are recorded as 0 in five columns; they are recoded to `NA` during wrangling

| Variable | Description | Type |
|---|---|---|
| pregnancies | Number of pregnancies | Numeric |
| glucose | 2-hour oral glucose tolerance test plasma glucose (mg/dL) | Numeric |
| blood_pressure | Diastolic blood pressure (mm Hg) | Numeric |
| skin_thickness | Triceps skin fold (mm) | Numeric |
| insulin | 2-hour serum insulin (mu U/mL) | Numeric |
| bmi | Body mass index (kg/m²) | Numeric |
| pedigree | Diabetes pedigree function (family history) | Numeric |
| age | Age (years) | Numeric |
| outcome | Diabetes diagnosis (0 = no, 1 = yes) | Binary target |

## Repository structure

```
data/raw/                  original data file (unchanged)
data/processed/            cleaned data (created by R/01_wrangling.R)
R/00_setup.R               packages, paths, seed, plot theme
R/01_wrangling.R           missing values, type conversion, merging, standardisation, reshaping
R/02_eda.R                 summary statistics and visualisations
R/03_statistics.R          normality, Wilcoxon / t-tests, chi-square, logistic regression
R/04_machine_learning.R    logistic regression vs random forest: split, CV, tuning, evaluation
run_all.R                  runs scripts 01-04 in order
outputs/figures/           all figures (PNG)
outputs/tables/            all result tables (CSV)
report/project_report.Rmd  report source; knit to PDF
report/project_report.pdf  final report
slides/                    presentation (.pptx) and the script that builds it
```

## How to reproduce

1. Install R (4.3 or later) and RStudio.
2. Clone the repository and open `is6114-diabetes-prediction.Rproj` in RStudio.
3. Run:

   ```r
   source("run_all.R")   # about 4 minutes; installs missing packages on first run
   ```

4. Knit `report/project_report.Rmd` to rebuild the PDF (needs a LaTeX distribution, e.g. `tinytex::install_tinytex()`).

Every random step uses seed `2026`, so results are identical on every run. Package versions used are in `outputs/session_info.txt`.

To rebuild the slides (optional): `npm install pptxgenjs` and run `node slides/build_slides.js` from the project root, with `PPTX_SKILL` pointing at a folder that holds `scripts/apply_theme.js`, or edit the .pptx directly.

## Main results

| | Logistic regression | Random forest |
|---|---|---|
| Cross-validated AUC (10-fold × 3) | 0.835 | 0.843 |
| Test AUC (n = 192) | 0.839 | 0.832 |
| Test sensitivity at tuned threshold | 84% | 84% |
| Test specificity at tuned threshold | 61% | 66% |

- Glucose and BMI are the strongest predictors in every analysis. One standard deviation more glucose (about 30 mg/dL) multiplies the odds of diabetes by 2.93.
- Age has a non-linear effect: risk rises to the 41–50 group and then levels off.
- The two models are statistically indistinguishable (DeLong p = 0.63). Logistic regression is recommended for its interpretability.
- Lowering the decision threshold from 0.5 to about 0.25–0.30 raises sensitivity from 64% to 84%, which suits a screening use case.

## Team contributions

| Member | Main responsibility |
|---|---|
| Abdulmalik Almonif | Machine learning, integration, report assembly |
| Abdullah Bin Talib | Data wrangling and EDA |
| Abdullah  albishi | Statistical analysis and presentation |
| Mamdoh Fahad Alenazi | report assembly, final revision |


## References

- Smith, J. W., et al. (1988). Using the ADAP learning algorithm to forecast the onset of diabetes mellitus. *Proc. Annual Symposium on Computer Application in Medical Care*, 261–265.
- Irizarry, R. A. *Introduction to Data Science*. http://rafalab.dfci.harvard.edu/dsbook/
- Kuhn, M. (2008). Building predictive models in R using the caret package. *Journal of Statistical Software*, 28(5).
- Liaw, A., & Wiener, M. (2002). Classification and regression by randomForest. *R News*, 2(3).
- Robin, X., et al. (2011). pROC. *BMC Bioinformatics*, 12, 77.
