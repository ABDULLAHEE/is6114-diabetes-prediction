// Builds slides/IS6114_Diabetes_Project.pptx from the CSV outputs of run_all.R
// Run from the project root:  node slides/build_slides.js
const fs = require("fs");
const path = require("path");
const pptxgen = require("pptxgenjs");
const { applyTheme } = require(process.env.PPTX_SKILL + "/scripts/apply_theme.js");

// ---------- data from the pipeline ----------
function csv(name) {
  const [head, ...rows] = fs.readFileSync(`outputs/tables/${name}.csv`, "utf8").trim().split("\n");
  const keys = head.split(",").map(k => k.replace(/"/g, ""));
  return rows.map(r => {
    const v = r.split(","); const o = {};
    keys.forEach((k, i) => { const x = (v[i] || "").replace(/"/g, ""); o[k] = isNaN(+x) || x === "" ? x : +x; });
    return o;
  });
}
const miss = csv("wrangling_missing_values");
const bal = csv("eda_class_balance");
const rates = csv("eda_diabetes_rate_by_group");
const gt = csv("stats_group_tests");
const chi = csv("stats_chi_square");
const lr = csv("stats_logistic_regression");
const fit = csv("stats_logistic_fit")[0];
const mcmp = csv("stats_model_comparison");
const tune = csv("ml_rf_tuning_grid");
const test = csv("ml_test_metrics");
const aucci = csv("ml_test_auc_ci");
const imp = csv("ml_rf_variable_importance");
const cvc = csv("ml_cv_auc_comparison");

const rate = g => rates.find(r => r.group === g).rate;
const pct = x => `${Math.round(x * 100)}%`;
const tm = (m, rule) => test.find(t => t.model === m && t.threshold_rule === rule);
const posPct = bal.find(b => b.outcome === "Diabetes").pct;
const nPos = bal.find(b => b.outcome === "Diabetes").n;

// ---------- theme ----------
const THEME = {
  name: "Clinical Contrast",
  headFontFace: "Cambria",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "1B2A41", lt1: "FFFFFF", dk2: "4A5568", lt2: "F2F4F7",
    accent1: "E6550D", accent2: "2C7FB8", accent3: "1B2A41", accent4: "FDD0A2",
    accent5: "C6DBEF", accent6: "8896AB", hlink: "2C7FB8", folHlink: "6B4C9A",
  },
};
const HEX = THEME.colors;

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.33 x 7.5
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "Predicting Diabetes from Routine Clinical Measures";
pres.author = "IS 6114 Group";
const C = pres.SchemeColor;

// ---------- layouts ----------
pres.defineSlideMaster({
  title: "TITLE_DARK",
  background: { color: C.text1 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.8, y: 2.0, w: 11.7, h: 1.6,
        fontSize: 44, bold: true, color: C.background1, valign: "bottom", align: "left", margin: 0 }, text: "" } },
    { placeholder: { options: { name: "body", type: "body", x: 0.8, y: 3.8, w: 11.7, h: 1.6,
        fontSize: 18, color: C.accent5, valign: "top", margin: 0 }, text: "" } },
  ],
});
pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: C.background1 },
  margin: [0.5, 0.6, 0.6, 0.6],
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.1, h: 0.9,
        fontSize: 32, bold: true, color: C.text1, valign: "middle", margin: 0 }, text: "" } },
    { text: { text: "IS 6114 Data Analytics | Diabetes prediction project",
        options: { x: 0.6, y: 7.0, w: 8, h: 0.3, fontSize: 10, color: C.accent6, margin: 0 } } },
  ],
  slideNumber: { x: 12.2, y: 7.0, w: 0.5, h: 0.3, fontSize: 10, color: C.accent6, align: "right" },
});

function contentSlide(section, title, notes) {
  const s = pres.addSlide({ masterName: "CONTENT", sectionTitle: section });
  s.addText(title, { placeholder: "title" });
  if (notes) s.addNotes(notes);
  return s;
}
function txt(s, text, o) { s.addText(text, Object.assign({ isTextBox: true, margin: 0, color: C.text1, fontSize: 16 }, o)); }
function card(s, x, y, w, h, fill, name) {
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.08, fill: { color: fill },
    line: { color: fill }, objectName: name });
}
function stat(s, x, y, w, big, label, bigColor) {
  txt(s, big, { x, y, w, h: 0.95, fontSize: 48, bold: true, color: bigColor || C.accent1, fontFace: THEME.headFontFace });
  txt(s, label, { x, y: y + 0.95, w, h: 0.75, fontSize: 14, color: C.text2, valign: "top" });
}
function bullets(s, items, o) {
  s.addText(items.map((t, i) => ({ text: t, options: { bullet: true, breakLine: i < items.length - 1 } })),
    Object.assign({ isTextBox: true, margin: 0, fontSize: 16, color: C.text1, paraSpaceAfter: 8, valign: "top" }, o));
}
function numberBadge(s, x, y, n, fill) {
  s.addShape(pres.shapes.OVAL, { x, y, w: 0.5, h: 0.5, fill: { color: fill || C.accent1 }, line: { color: fill || C.accent1 } });
  txt(s, String(n), { x, y, w: 0.5, h: 0.5, fontSize: 16, bold: true, color: C.background1, align: "center", valign: "middle" });
}
const chartText = { catAxisLabelFontFace: "+mn-lt", valAxisLabelFontFace: "+mn-lt", dataLabelFontFace: "+mn-lt",
  titleFontFace: "+mn-lt", catAxisLabelColor: HEX.dk2, valAxisLabelColor: HEX.dk2, catAxisLabelFontSize: 12,
  valAxisLabelFontSize: 11, dataLabelFontSize: 12, dataLabelColor: HEX.dk1, titleFontSize: 14, titleColor: HEX.dk1 };
const fig = n => path.resolve(`outputs/figures/${n}.png`);

// ================= 1. Title =================
pres.addSection({ title: "Introduction" });
let s = pres.addSlide({ masterName: "TITLE_DARK", sectionTitle: "Introduction" });
s.addText("Predicting Diabetes from Routine Clinical Measures", { placeholder: "title" });
s.addText([
  { text: "IS 6114 Data Analytics – Course Project | First Semester 2026/2027", options: { breakLine: true } },
  { text: "Abdulmalik Almonif  ·  [Group member 2]  ·  [Group member 3]", options: { color: C.background1 } },
], { placeholder: "body" });
s.addNotes("Introduce the group and the question: can routine clinical measures identify which patients have diabetes, and which measures matter most? About 30 seconds.");

// ================= 2. Problem =================
s = contentSlide("Introduction", "Who should be sent for a diabetes test?",
  "Type 2 diabetes often goes undiagnosed for years. Screening needs a fast, cheap way to flag who needs a full diagnostic test. We used a real clinical dataset to answer two questions: which measures matter, and how well can a model flag diabetic patients. Walk through the three numbers.");
txt(s, "Type 2 diabetes often stays undiagnosed for years. Screening programmes need a cheap way to decide who gets a full diagnostic test.",
  { x: 0.6, y: 1.45, w: 12.1, h: 0.8, fontSize: 18, color: C.text2 });
const st = [["768", "patients in the Pima Indians Diabetes dataset (NIDDK)"],
            [`${posPct}%`, `have diabetes (${nPos} patients): an imbalanced outcome`],
            ["8", "routine measures: glucose, BMI, age, BP, insulin, skin fold, pregnancies, family history"]];
st.forEach((v, i) => { card(s, 0.6 + i * 4.1, 2.6, 3.8, 2.4, C.background2, `stat_card_${i}`); stat(s, 0.85 + i * 4.1, 2.8, 3.3, v[0], v[1]); });
card(s, 0.6, 5.35, 12.1, 1.3, C.text1, "question_card");
txt(s, [{ text: "Research question:  ", options: { bold: true, color: C.accent4 } },
        { text: "Can routine measures identify diabetic patients, and which measures matter most?", options: { color: C.background1 } }],
  { x: 0.9, y: 5.35, w: 11.5, h: 1.3, fontSize: 20, valign: "middle" });

// ================= 3. Dataset =================
s = contentSlide("Introduction", "The dataset: 768 adult Pima women, 9 columns",
  "Source: US National Institute of Diabetes and Digestive and Kidney Diseases, published by Smith et al. 1988, distributed through the UCI repository; we loaded it from the mlbench R package. Exceeds the 100-row, 5-attribute requirement. Why chosen: clear binary outcome, clinically meaningful predictors, and real data-quality problems.");
const vars = [["pregnancies", "Number of pregnancies", "Numeric"], ["glucose", "2-hour OGTT plasma glucose (mg/dL)", "Numeric"],
  ["blood_pressure", "Diastolic blood pressure (mm Hg)", "Numeric"], ["skin_thickness", "Triceps skin fold (mm)", "Numeric"],
  ["insulin", "2-hour serum insulin (mu U/mL)", "Numeric"], ["bmi", "Body mass index (kg/m²)", "Numeric"],
  ["pedigree", "Diabetes pedigree (family history)", "Numeric"], ["age", "Age (years)", "Numeric"],
  ["outcome", "Diabetes diagnosis (WHO criteria)", "Binary target"]];
const hdr = t => ({ text: t, options: { bold: true, color: C.background1, fill: { color: C.text1 } } });
s.addTable([[hdr("Variable"), hdr("Description"), hdr("Type")],
  ...vars.map((r, i) => r.map(c => ({ text: c, options: { fill: { color: i % 2 ? C.background1 : C.background2 },
     bold: r[0] === "outcome", color: C.text1 } })))],
  { x: 0.6, y: 1.5, w: 7.6, colW: [1.9, 4.1, 1.6], fontSize: 13, fontFace: THEME.bodyFontFace, rowH: 0.48,
    border: { type: "none" }, margin: [0.03, 0.1, 0.03, 0.1] });
card(s, 8.6, 1.5, 4.1, 4.85, C.background2, "why_card");
txt(s, "Why this dataset", { x: 8.9, y: 1.7, w: 3.6, h: 0.45, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
bullets(s, ["Clear yes/no outcome", "Cheap, routine predictors", "Enough rows for CV and a test set",
  "Real quality issues: zeros hiding missing values"], { x: 8.9, y: 2.3, w: 3.6, h: 3.8, fontSize: 16 });

// ================= 4. Wrangling =================
pres.addSection({ title: "Data wrangling and EDA" });
s = contentSlide("Data wrangling and EDA", "Wrangling: 652 hidden missing values found",
  "The file has no NA values, but zeros are recorded where a measurement was not taken. Zero glucose or blood pressure is impossible, so we recoded these to NA. Insulin is missing for almost half the patients. Then: type conversion, WHO BMI and OGTT reference tables merged on derived categories, z-score standardisation, outlier flags, filtering and reshaping. Imputation is done later, inside cross-validation, to avoid leakage.");
const steps = [["Recode", "Impossible zeros to NA in 5 measures"], ["Convert", "Integers; 0/1 outcome to labelled factor"],
  ["Derive + merge", "BMI class, age group, glucose band; join WHO and OGTT reference tables"],
  ["Standardise", "z-scores for all 8 measures; log(pedigree)"], ["Subset + reshape", "Complete-case subset (724); long/wide pivots"]];
steps.forEach((v, i) => {
  const y = 1.5 + i * 1.0;
  numberBadge(s, 0.6, y + 0.1, i + 1, C.accent2);
  txt(s, v[0], { x: 1.3, y, w: 5, h: 0.35, fontSize: 17, bold: true });
  txt(s, v[1], { x: 1.3, y: y + 0.36, w: 5.2, h: 0.5, fontSize: 14, color: C.text2, valign: "top" });
});
s.addChart(pres.charts.BAR, [{ name: "% missing", labels: miss.map(m => m.variable.replace("_", " ")),
  values: miss.map(m => m.pct_missing) }], Object.assign({
  x: 6.9, y: 1.4, w: 5.8, h: 4.6, barDir: "bar", chartColors: [HEX.accent6], showValue: true,
  dataLabelPosition: "outEnd", dataLabelFormatCode: '0.0"%"', showTitle: true, title: "% of records missing after recoding zeros",
  valAxisHidden: true, valGridLine: { style: "none" }, catGridLine: { style: "none" }, showLegend: false,
  valAxisMaxVal: 60, catAxisOrientation: "maxMin" }, chartText));
txt(s, "Imputation (training-fold medians) happens inside cross-validation, so no test data leaks into training.",
  { x: 6.9, y: 6.15, w: 5.8, h: 0.6, fontSize: 14, italic: true, color: C.text2 });

// ================= 5. EDA distributions =================
s = contentSlide("Data wrangling and EDA", "Diabetic patients score higher on every measure",
  "Box plots by outcome. The largest gap is glucose: median 140 vs 107. BMI and age also separate the groups. Insulin, pedigree and age are right-skewed, which is why we used non-parametric tests. 14 patients report 13 or more pregnancies and 3 have insulin above 600: extreme but possible, so flagged and kept.");
s.addImage({ path: fig("eda_03_boxplots"), x: 0.6, y: 1.4, w: 8.4, h: 8.4 * 1040 / 2000 });
card(s, 9.35, 1.4, 3.35, 4.4, C.background2, "eda_takeaways");
stat(s, 9.6, 1.55, 2.9, "140", "median glucose (mg/dL) in diabetic patients, vs 107 in others");
bullets(s, ["BMI: 34.3 vs 30.1", "Age: 36 vs 27 years", "Insulin, pedigree, age are right-skewed"],
  { x: 9.6, y: 3.5, w: 2.9, h: 2.2, fontSize: 15 });

// ================= 6. EDA prevalence =================
s = contentSlide("Data wrangling and EDA", "Risk climbs with BMI and glucose; age peaks at 41–50",
  `Using the categories we merged in. Obese patients: ${rate("Obese")}% have diabetes vs ${rate("Normal")}% at normal BMI. Glucose 140-199: ${rate("Impaired (140-199)")}% vs ${rate("Normal (<140)")}%. Age rises then drops after 50, a non-linear pattern that shows up again in the regression.`);
const chartOpts = (title, color) => Object.assign({ barDir: "col", chartColors: [color], showValue: true,
  dataLabelPosition: "outEnd", dataLabelFormatCode: '0"%"', showTitle: true, title, valAxisHidden: true,
  valAxisMaxVal: 80, valGridLine: { style: "none" }, catGridLine: { style: "none" }, showLegend: false }, chartText);
const groupChart = (dim, keep) => { const r = rates.filter(x => x.dimension === dim && (!keep || keep.includes(x.group)));
  return [{ name: "% with diabetes", labels: r.map(x => x.group), values: r.map(x => x.rate) }]; };
s.addChart(pres.charts.BAR, groupChart("BMI class (WHO)", ["Normal", "Overweight", "Obese"]),
  Object.assign({ x: 0.6, y: 1.45, w: 4.0, h: 4.3 }, chartOpts("BMI class (WHO)", HEX.accent1)));
s.addChart(pres.charts.BAR, groupChart("Glucose band (OGTT)"),
  Object.assign({ x: 4.75, y: 1.45, w: 3.8, h: 4.3 }, chartOpts("2-hour glucose band", HEX.accent1)));
s.addChart(pres.charts.BAR, groupChart("Age group"),
  Object.assign({ x: 8.7, y: 1.45, w: 4.0, h: 4.3 }, chartOpts("Age group", HEX.accent2)));
txt(s, "% of patients with diabetes in each group. Underweight (n = 4) not shown.",
  { x: 0.6, y: 5.85, w: 12.1, h: 0.4, fontSize: 12, color: C.text2 });
txt(s, [{ text: "Obese patients have 6.7× the prevalence of normal-weight patients", options: { bold: true } }],
  { x: 0.6, y: 6.25, w: 12.1, h: 0.5, fontSize: 17 });

// ================= 7. Statistical tests =================
pres.addSection({ title: "Statistical analysis" });
s = contentSlide("Statistical analysis", "All 8 measures differ significantly by outcome",
  "Shapiro-Wilk rejected normality for every variable, so we used the Wilcoxon rank-sum test, with Holm correction for 8 tests, and Welch t-tests as a check. All significant. Chi-square: age group and BMI class are both associated with diabetes, Cramer's V about 0.31; underweight was merged with normal because its expected count was below 5.");
const order = ["glucose", "bmi", "age", "insulin", "skin_thickness", "pregnancies", "blood_pressure", "pedigree"];
const fmtP = p => p < 0.001 ? "< 0.001" : p.toFixed(3);
s.addTable([[hdr("Measure"), hdr("Median: no diabetes"), hdr("Median: diabetes"), hdr("Wilcoxon p (Holm)")],
  ...order.map((v, i) => { const g = gt.find(x => x.variable === v);
    return [v.replace("_", " "), String(g.median_no), String(g.median_yes), fmtP(g.wilcoxon_p_holm)].map(c => ({ text: c,
      options: { fill: { color: i % 2 ? C.background1 : C.background2 }, color: C.text1 } })); })],
  { x: 0.6, y: 1.5, w: 7.8, colW: [2.0, 2.0, 1.9, 1.9], fontSize: 14, fontFace: THEME.bodyFontFace, rowH: 0.5,
    border: { type: "none" }, align: "left", margin: [0.03, 0.1, 0.03, 0.1] });
card(s, 8.8, 1.5, 3.9, 4.5, C.background2, "chi_card");
txt(s, "Chi-square tests", { x: 9.1, y: 1.7, w: 3.4, h: 0.45, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
chi.forEach((c, i) => {
  const lab = c.variable === "age_group" ? "Age group × diabetes" : "BMI class × diabetes";
  txt(s, lab, { x: 9.1, y: 2.4 + i * 1.6, w: 3.4, h: 0.4, fontSize: 15, bold: true });
  txt(s, `χ² = ${c.chi_sq.toFixed(1)}, df = ${c.df}, p < 0.001\nCramér's V = ${c.cramers_v.toFixed(2)}`,
    { x: 9.1, y: 2.8 + i * 1.6, w: 3.4, h: 0.8, fontSize: 15, color: C.text2, valign: "top" });
});
txt(s, "Normality rejected for all 8 measures (Shapiro–Wilk), so rank-based tests were used.",
  { x: 0.6, y: 6.2, w: 12.1, h: 0.45, fontSize: 14, italic: true, color: C.text2 });

// ================= 8. Logistic regression =================
const lab = { pregnancies_z: "Pregnancies", glucose_z: "Glucose", blood_pressure_z: "Diastolic BP", bmi_z: "BMI",
  pedigree_z: "Pedigree", age_z: "Age" };
const lrTerms = lr.filter(r => r.term !== "(Intercept)").sort((a, b) => b.odds_ratio - a.odds_ratio);
const orG = lr.find(r => r.term === "glucose_z");
s = contentSlide("Statistical analysis", "Glucose nearly triples the odds of diabetes",
  `Logistic regression on ${fit.n} complete cases, predictors standardised so each odds ratio is per 1 SD. Glucose OR ${orG.odds_ratio} per 30 mg/dL. BMI 1.88 per 7 kg/m2. Pregnancies and pedigree significant; age and blood pressure not, once the others are included. Likelihood ratio chi-square ${fit.lr_chisq}, p < 0.001; McFadden R2 ${fit.mcfadden_r2}. VIFs all below 1.6.`);
s.addChart(pres.charts.BAR, [{ name: "Odds ratio per 1 SD", labels: lrTerms.map(r => lab[r.term]),
  values: lrTerms.map(r => r.odds_ratio) }], Object.assign({
  x: 0.6, y: 1.4, w: 7.4, h: 4.9, barDir: "bar", catAxisOrientation: "maxMin", showValue: true,
  dataLabelPosition: "outEnd", dataLabelFormatCode: "0.00", showTitle: true,
  title: "Odds ratio per 1 SD increase (1.0 = no effect)", valAxisMinVal: 0, valAxisMaxVal: 3.5,
  chartColors: lrTerms.map(r => r.p_value < 0.05 ? HEX.accent1 : HEX.accent6),
  valGridLine: { color: "E2E8F0", size: 0.5 }, catGridLine: { style: "none" }, showLegend: false }, chartText));
txt(s, "Orange = significant (p < 0.05); grey = not significant",
  { x: 0.6, y: 6.35, w: 7.4, h: 0.4, fontSize: 12, color: C.text2 });
card(s, 8.4, 1.4, 4.3, 5.3, C.background2, "lr_fit_card");
stat(s, 8.7, 1.55, 3.8, `${orG.odds_ratio.toFixed(2)}×`, "odds per +30 mg/dL glucose (95% CI 2.36–3.63)");
bullets(s, ["BMI: 1.88× per +7 kg/m²", `Model fit: McFadden R² = ${fit.mcfadden_r2}`,
  "Likelihood-ratio test p < 0.001", "No multicollinearity (all VIF < 1.6)"], { x: 8.7, y: 3.55, w: 3.8, h: 3.0, fontSize: 15 });

// ================= 9. Assumption check =================
s = contentSlide("Statistical analysis", "Age's effect is curved, not linear",
  `Box-Tidwell test flagged age and pedigree as non-linear in the logit. Refined model: log pedigree plus a quadratic age term. AIC drops from ${mcmp[0].aic} to ${mcmp[1].aic}. Pregnancies then loses significance: it was mostly standing in for age. Glucose and BMI stay strong.`);
const cols = [["Main model", "Linear terms", mcmp[0].aic, mcmp[0].mcfadden_r2, C.accent6],
              ["Refined model", "log(pedigree) + age²", mcmp[1].aic, mcmp[1].mcfadden_r2, C.accent1]];
cols.forEach((c, i) => {
  const x = 0.6 + i * 4.2;
  card(s, x, 1.5, 3.9, 3.6, C.background2, `model_card_${i}`);
  txt(s, c[0], { x: x + 0.3, y: 1.7, w: 3.3, h: 0.45, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
  txt(s, c[1], { x: x + 0.3, y: 2.15, w: 3.3, h: 0.4, fontSize: 14, color: C.text2 });
  stat(s, x + 0.3, 2.7, 3.3, String(c[2].toFixed(1)), `AIC (lower is better) · R² = ${c[3]}`, c[4]);
});
card(s, 9.0, 1.5, 3.7, 3.6, C.text1, "assumption_card");
txt(s, "What changed", { x: 9.3, y: 1.7, w: 3.2, h: 0.45, fontSize: 20, bold: true, color: C.background1, fontFace: THEME.headFontFace });
bullets(s, ["Risk rises with age, then levels off", "Pregnancies no longer significant (p = 0.20)", "Glucose and BMI unchanged"],
  { x: 9.3, y: 2.3, w: 3.2, h: 2.6, fontSize: 15, color: C.background1 });
txt(s, "Checks passed: VIF < 1.6 · max Cook's distance 0.057 · linearity holds for glucose, BMI, BP, pregnancies",
  { x: 0.6, y: 5.5, w: 12.1, h: 0.5, fontSize: 15, color: C.text2 });

// ================= 10. ML approach =================
pres.addSection({ title: "Machine learning" });
const best = tune[0];
s = contentSlide("Machine learning", "Two models, tuned with repeated cross-validation",
  `Logistic regression as an interpretable baseline; random forest because it captures non-linear effects such as the age curve, needs no scaling and gives variable importance. 75/25 stratified split, test set touched once. 10-fold CV repeated 3 times, AUC as the metric. Tuned mtry 1 to 8 and nodesize 1, 5, 10, 20. Best: mtry ${best.mtry}, nodesize ${best.nodesize}, CV AUC ${best.ROC.toFixed(3)}. Threshold chosen on out-of-fold training predictions with Youden's J.`);
const flow = [["Split", "75/25 stratified\n576 train · 192 test"], ["Impute", "Training-fold medians inside CV"],
  ["Cross-validate", "10-fold × 3 repeats\nmetric: ROC AUC"], ["Tune", "mtry 1–8 × nodesize\n1, 5, 10, 20"],
  ["Threshold", "Youden J on out-of-fold predictions"]];
flow.forEach((f, i) => {
  const x = 0.6 + i * 2.5;
  card(s, x, 1.5, 2.25, 1.9, i === 3 ? C.accent1 : C.background2, `flow_${i}`);
  const fc = i === 3 ? C.background1 : C.text1;
  txt(s, f[0], { x: x + 0.15, y: 1.6, w: 1.95, h: 0.45, fontSize: 17, bold: true, color: fc });
  txt(s, f[1], { x: x + 0.15, y: 2.1, w: 1.95, h: 1.2, fontSize: 13, color: i === 3 ? C.background1 : C.text2, valign: "top" });
  if (i < 4) s.addShape(pres.shapes.CHEVRON, { x: x + 2.29, y: 2.3, w: 0.17, h: 0.3,
    fill: { color: C.accent6 }, line: { color: C.accent6 }, flipH: false });
});
s.addImage({ path: fig("ml_01_rf_tuning"), x: 0.6, y: 3.7, w: 5.6, h: 5.6 * 800 / 1400 });
card(s, 6.6, 3.7, 6.1, 3.0, C.background2, "algo_card");
txt(s, "Why random forest?", { x: 6.9, y: 3.85, w: 5.6, h: 0.45, fontSize: 18, bold: true, fontFace: THEME.headFontFace });
bullets(s, ["Captures non-linear effects (the age curve) and interactions", "No scaling needed; robust to correlated predictors",
  `Best setting: mtry = ${best.mtry}, nodesize = ${best.nodesize} (CV AUC ${best.ROC.toFixed(3)})`],
  { x: 6.9, y: 4.4, w: 5.6, h: 2.2, fontSize: 15 });

// ================= 11. ML results =================
const lrD = tm("Logistic regression", "Default 0.5"), lrY = tm("Logistic regression", "Youden (CV)");
const rfD = tm("Random forest", "Default 0.5"), rfY = tm("Random forest", "Youden (CV)");
s = contentSlide("Machine learning", "Both models reach AUC ≈ 0.84 on unseen patients",
  `Test set of 192 patients. Logistic regression AUC ${aucci[0].auc}, random forest ${aucci[1].auc}. DeLong test p = ${aucci[0].delong_p_difference}: no significant difference. In cross-validation, random forest was slightly higher but not significantly (paired t p = ${cvc[0].paired_t_p.toFixed(2)}). Glucose dominates importance, then BMI and age.`);
s.addImage({ path: fig("ml_02_roc_curves"), x: 0.6, y: 1.35, w: 5.2, h: 5.2 });
const mrow = (name, r) => [name, r.threshold_rule.replace(" (CV)", ""), pct(r.accuracy), pct(r.sensitivity), pct(r.specificity), r.auc.toFixed(3)];
s.addTable([[hdr("Model"), hdr("Threshold"), hdr("Accuracy"), hdr("Sensitivity"), hdr("Specificity"), hdr("AUC")],
  ...[mrow("Logistic", lrD), mrow("Logistic", lrY), mrow("Random forest", rfD), mrow("Random forest", rfY)].map((r, i) =>
    r.map(c => ({ text: c, options: { fill: { color: i % 2 ? C.background1 : C.background2 }, color: C.text1 } })))],
  { x: 6.2, y: 1.5, w: 6.5, colW: [1.55, 1.15, 1.0, 1.0, 1.0, 0.8], fontSize: 13, fontFace: THEME.bodyFontFace,
    rowH: 0.48, border: { type: "none" }, margin: [0.03, 0.08, 0.03, 0.08] });
const impTop = imp.slice(0, 5);
s.addChart(pres.charts.BAR, [{ name: "Importance", labels: impTop.map(r => r.variable), values: impTop.map(r => r.importance) }],
  Object.assign({ x: 6.2, y: 4.15, w: 6.5, h: 2.6, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.accent1],
    showValue: true, dataLabelPosition: "outEnd", dataLabelFormatCode: "0", showTitle: true,
    title: "Random forest variable importance (top 5, scaled 0–100)", valAxisHidden: true, valAxisMaxVal: 115,
    valGridLine: { style: "none" }, catGridLine: { style: "none" }, showLegend: false }, chartText));

// ================= 12. Threshold =================
s = contentSlide("Machine learning", "Lowering the threshold catches 84% of cases",
  `At the default 0.5 cut-off both models miss ${lrD.FN} of 67 diabetic patients. Choosing the threshold by Youden's J on training predictions raises sensitivity to ${pct(rfY.sensitivity)}: ${rfY.TP} of 67 found. The cost is more false alarms, which only trigger a confirmatory test. Random forest gives fewer false alarms at that setting: ${rfY.FP} vs ${lrY.FP}.`);
const tcol = [["Default threshold 0.5 (logistic)", lrD, C.accent6], [`Youden threshold (RF ${rfY.threshold.toFixed(2)})`, rfY, C.accent1]];
tcol.forEach((t, i) => {
  const x = 0.6 + i * 4.3;
  card(s, x, 1.5, 4.0, 4.0, C.background2, `threshold_${i}`);
  txt(s, t[0], { x: x + 0.3, y: 1.7, w: 3.5, h: 0.45, fontSize: 18, bold: true, fontFace: THEME.headFontFace });
  stat(s, x + 0.3, 2.3, 3.5, pct(t[1].sensitivity), `sensitivity: ${t[1].TP} of 67 diabetic patients found`, t[2]);
  txt(s, `Specificity ${pct(t[1].specificity)} · ${t[1].FP} false alarms`, { x: x + 0.3, y: 4.4, w: 3.5, h: 0.8, fontSize: 15, color: C.text2 });
});
card(s, 9.2, 1.5, 3.5, 4.0, C.text1, "why_threshold");
txt(s, "Why trade accuracy for sensitivity?", { x: 9.45, y: 1.7, w: 3.0, h: 0.9, fontSize: 18, bold: true, color: C.background1, fontFace: THEME.headFontFace });
txt(s, "A missed diabetic patient goes untreated. A false alarm only costs one confirmatory test.",
  { x: 9.45, y: 2.75, w: 3.0, h: 2.4, fontSize: 16, color: C.background1, valign: "top" });
txt(s, "The threshold was set on training data only; the test set was used once for these numbers.",
  { x: 0.6, y: 5.85, w: 12.1, h: 0.45, fontSize: 14, italic: true, color: C.text2 });

// ================= 13. Findings & recommendations =================
pres.addSection({ title: "Conclusion" });
s = contentSlide("Conclusion", "Findings and recommendations",
  "Summarise: glucose and BMI dominate; age matters non-linearly; family history adds information; a simple model matches a complex one; the threshold matters more than the algorithm. Recommendations for a screening programme.");
const finds = ["Glucose and BMI are the main risk factors in every method",
  "Age matters, but its effect levels off after the 40s",
  "Logistic regression matches random forest (AUC ≈ 0.84)",
  "The threshold choice matters more than the algorithm"];
txt(s, "Findings", { x: 0.6, y: 1.45, w: 5.8, h: 0.45, fontSize: 22, bold: true, fontFace: THEME.headFontFace });
finds.forEach((f, i) => { numberBadge(s, 0.6, 2.05 + i * 1.05, i + 1, C.accent2);
  txt(s, f, { x: 1.3, y: 2.0 + i * 1.05, w: 5.1, h: 0.65, fontSize: 16, valign: "middle" }); });
card(s, 6.9, 1.45, 5.8, 5.2, C.background2, "recs_card");
txt(s, "Recommendations", { x: 7.2, y: 1.6, w: 5.2, h: 0.45, fontSize: 22, bold: true, fontFace: THEME.headFontFace });
bullets(s, ["Use logistic regression (with log pedigree and age²) for screening: as accurate and explainable",
  "Set the cut-off near 0.25–0.30 to catch ~84% of cases",
  "Prioritise glucose and BMI measurement",
  "Target weight management in prevention"], { x: 7.2, y: 2.2, w: 5.2, h: 4.3, fontSize: 16 });

// ================= 14. Limitations + Q&A =================
s = pres.addSlide({ masterName: "TITLE_DARK", sectionTitle: "Conclusion" });
s.addText("Questions?", { placeholder: "title" });
s.addText([
  { text: "Limitations: glucose is part of the diagnosis itself · adult Pima women only · simple median imputation · 192-patient test set", options: { breakLine: true } },
  { text: "Future work: external validation · multiple imputation · calibrated gradient boosting · longitudinal data", options: { breakLine: true } },
  { text: " ", options: { breakLine: true } },
  { text: "Code, data and report: github.com/[username]/is6114-diabetes-prediction", options: { color: C.background1, bold: true } },
], { placeholder: "body" });
s.addNotes("Close with limitations and future work, then take questions. Likely questions: why not drop insulin entirely; why random forest did not win; is glucose circular; how would you deploy it. Answers: insulin kept for ML with leakage-safe imputation; on 768 rows a flexible model has little to gain; yes, glucose partly defines the outcome, so a future-risk model needs longitudinal data; as a screening score with a sensitivity-first threshold.");

(async () => {
  const out = "slides/IS6114_Diabetes_Project.pptx";
  await pres.writeFile({ fileName: out });
  await applyTheme(out, THEME);
  console.log("wrote", out);
})();
