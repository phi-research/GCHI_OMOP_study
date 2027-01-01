# ==============================================================================
# 07_prevalence.R : IncidencePrevalence - period prevalence
# ==============================================================================
# Needs:  03_cohorts.R and 05_denominator.R
# Makes:  4d_prevalence_yearly.csv   by year and overall, by age group, sex and region
#         4e_prevalence_monthly.csv  by month, all ages and both sexes
# Each row: denominator_count (people in the denominator on at least one day of the
# period), outcome_count (of them, people with an episode at any time in the period),
# prevalence = outcome_count / denominator_count (a proportion).
# ==============================================================================
source("00_setup.R")
cohorts <- built_cohorts()
s <- start_step("07 prevalence")
cdm <- open_cdm(c(cohorts, "denominator"))
overall_id <- omopgenerics::settings(cdm$denominator) |>
  filter(.data$age_group == "0 to 150", .data$sex == "Both") |> pull("cohort_definition_id")
strata <- if (!is.null(REGION) && "region" %in% colnames(cdm$denominator)) list("region") else list()

prev_year <- omopgenerics::bind(lapply(cohorts, function(ch) {
  message("  yearly prevalence: ", ch, " (", format(Sys.time(), "%H:%M"), ")")
  IncidencePrevalence::estimatePeriodPrevalence(
    cdm, denominatorTable = "denominator", outcomeTable = ch, interval = c("years", "overall"),
    completeDatabaseIntervals = TRUE, fullContribution = FALSE, strata = strata)
}))
save_ip(prev_year, "4d_prevalence_yearly.csv")

prev_month <- omopgenerics::bind(lapply(cohorts, function(ch) {
  message("  monthly prevalence: ", ch, " (", format(Sys.time(), "%H:%M"), ")")
  IncidencePrevalence::estimatePeriodPrevalence(
    cdm, denominatorTable = "denominator", outcomeTable = ch, denominatorCohortId = overall_id,
    interval = "months", completeDatabaseIntervals = TRUE, fullContribution = FALSE)
}))
save_ip(prev_month, "4e_prevalence_monthly.csv")
# Plot in RStudio (needs ggplot2):  IncidencePrevalence::plotPrevalence(prev_year)
end_step(s)
