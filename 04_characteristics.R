# ==============================================================================
# 04_characteristics.R : CohortCharacteristics - who the cases are
# ==============================================================================
# Needs:  03_cohorts.R (the cohort tables)
# Makes:  3a_characteristics.csv  age, age group, sex, prior observation, calendar
#         date and region at the start of each episode, overall and by region
# ==============================================================================
source("00_setup.R")
cohorts <- built_cohorts()
s <- start_step("04 characteristics")
cdm <- open_cdm(cohorts)

chars <- omopgenerics::bind(lapply(cohorts, function(ch) {
  message("  ", ch)
  CohortCharacteristics::summariseCharacteristics(
    cdm[[ch]], strata = list("region"), ageGroup = AGE_GROUPS,
    demographics = c("age", "sex", "prior_observation", "cohort_start_date"), otherVariables = "region")
}))
save_result(chars, "3a_characteristics.csv")
# As a formatted table in RStudio (needs the gt package):
# CohortCharacteristics::tableCharacteristics(chars)
end_step(s)
