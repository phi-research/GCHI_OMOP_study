# ==============================================================================
# 06_incidence.R : IncidencePrevalence - incidence rates
# ==============================================================================
# Needs:  03_cohorts.R (the outcome cohorts = numerator) and 05_denominator.R (denominator)
# Makes:  4b_incidence_yearly.csv       by year and overall, by age group, sex and region
#         4c_incidence_monthly.csv      by month, all ages and both sexes
#         4f_denominator_attrition.csv  who was left out of the denominator, and why
# Each row: denominator_count (people), person_years (time at risk), outcome_count
# (new episodes = numerator), and incidence_100000_pys = outcome_count / person_years x 100,000.
# After an episode a person is not at risk again for OUTCOME_WASHOUT_DAYS (30); repeat episodes count.
# ==============================================================================
source("00_setup.R")
cohorts <- built_cohorts()
s <- start_step("06 incidence")
cdm <- open_cdm(c(cohorts, "denominator"))
overall_id <- omopgenerics::settings(cdm$denominator) |>
  filter(.data$age_group == "0 to 150", .data$sex == "Both") |> pull("cohort_definition_id")
strata <- if (!is.null(REGION) && "region" %in% colnames(cdm$denominator)) list("region") else list()

inc_year <- omopgenerics::bind(lapply(cohorts, function(ch) {
  message("  yearly incidence: ", ch, " (", format(Sys.time(), "%H:%M"), ")")
  IncidencePrevalence::estimateIncidence(
    cdm, denominatorTable = "denominator", outcomeTable = ch, interval = c("years", "overall"),
    completeDatabaseIntervals = TRUE, outcomeWashout = OUTCOME_WASHOUT_DAYS, repeatedEvents = TRUE, strata = strata)
}))
save_ip(inc_year, "4b_incidence_yearly.csv", attrition_file = "4f_denominator_attrition.csv")

inc_month <- omopgenerics::bind(lapply(cohorts, function(ch) {
  message("  monthly incidence: ", ch, " (", format(Sys.time(), "%H:%M"), ")")
  IncidencePrevalence::estimateIncidence(
    cdm, denominatorTable = "denominator", outcomeTable = ch, denominatorCohortId = overall_id,
    interval = "months", completeDatabaseIntervals = TRUE, outcomeWashout = OUTCOME_WASHOUT_DAYS, repeatedEvents = TRUE)
}))
save_ip(inc_month, "4c_incidence_monthly.csv")
# Plot in RStudio (needs ggplot2):  IncidencePrevalence::plotIncidence(inc_month)
end_step(s)
