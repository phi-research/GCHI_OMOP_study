# ==============================================================================
# run_all_steps.R : run steps 01 to 08, 10 and 11 one after another (for a Background Job)
# ==============================================================================
# Usually you run the steps one at a time (open the file, press Source). This file
# runs them all in order, e.g. overnight as an RStudio Background Job (working
# directory = this folder). If a step fails, the steps after it are skipped where
# they depend on it; the ones that do not depend on it still run.
# Set SKIP to leave out steps already done, e.g. SKIP <- c("01", "02").
# ==============================================================================
SKIP <- character()

steps <- c("01_codelists.R", "02_code_use.R", "03_cohorts.R", "04_characteristics.R",
           "05_denominator.R", "06_incidence.R", "07_prevalence.R",
           "10_feasibility_codelists.R", "11_feasibility_counts.R", "08_combine_results.R")
for (f in steps) {
  if (substr(f, 1, 2) %in% SKIP) { message("skipping ", f); next }
  ok <- tryCatch({ source(f, echo = FALSE); TRUE },
                 error = function(e) { message("\n!!! ", f, " failed: ", conditionMessage(e), "\n"); FALSE })
  if (!ok && f %in% c("01_codelists.R", "03_cohorts.R")) { message("Stopping: later steps need ", f); break }
}
