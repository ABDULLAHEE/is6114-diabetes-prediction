#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# git_setup.sh - create the project's Git history and push it to GitHub.
#
# Before running:
#   1. Create an EMPTY public repository on GitHub named is6114-diabetes-prediction
#      (no README, no .gitignore).
#   2. Make sure Git knows who you are:
#        git config --global user.name  "Your Name"
#        git config --global user.email "you@example.com"
#
# Run from the project folder:
#   bash git_setup.sh https://github.com/ABDULLAHEE/is6114-diabetes-prediction.git
#

# -----------------------------------------------------------------------------
set -e
REMOTE="$1"
if [ -z "$REMOTE" ]; then
  echo "Usage: bash git_setup.sh https://github.com/ABDULLAHEE/is6114-diabetes-prediction.git"
  exit 1
fi
if [ -d .git ]; then
  echo "A .git folder already exists here. Remove it first if you want a fresh history."
  exit 1
fi

git init -b main
git add README.md .gitignore is6114-diabetes-prediction.Rproj data/raw
git commit -m "Add project structure, README and raw Pima Indians Diabetes data"

git add R/00_setup.R R/01_wrangling.R data/processed outputs/tables/wrangling_*.csv
git commit -m "Data wrangling: recode impossible zeros, convert types, merge reference tables, standardise"

git add R/02_eda.R outputs/figures/eda_*.png outputs/tables/eda_*.csv
git commit -m "Exploratory data analysis: summary statistics and visualisations"

git add R/03_statistics.R outputs/figures/stats_*.png outputs/tables/stats_*.csv
git commit -m "Statistical analysis: Wilcoxon/t-tests, chi-square, logistic regression with assumption checks"

git add R/04_machine_learning.R run_all.R outputs/figures/ml_*.png outputs/tables/ml_*.csv outputs/session_info.txt
git commit -m "Machine learning: logistic regression vs tuned random forest with repeated CV"

git add report slides
git commit -m "Add final report (PDF) and presentation slides"

git add -A
git diff --cached --quiet || git commit -m "Add remaining project files"

git remote add origin "$REMOTE"
git push -u origin main
echo "Done. Put this link in the report and slides: ${REMOTE%.git}"
