# ==============================================================================
# 05_denominator.R : IncidencePrevalence - the population at risk (denominator)
# ==============================================================================
# Needs:  03_cohorts.R (region_source.rds) - only for the region; nothing else
# Makes:  the denominator cohort table, KEPT for steps 06 and 07 (gchi_full_denominator)
#         4a_denominator_characteristics.csv  the source population (all ages, both sexes)
#         4g_denominator_counts.csv           people in each denominator (age group x sex), by region
# Who is in it: everyone with an observation period in the study period, with known
# sex and year of birth, in the age group, after PRIOR_OBSERVATION_DAYS (365) of prior
# observation. Time starts at the latest of: study start, 1 year after registration,
# reaching the age group; it ends at the earliest of: study end, end of observation
# (leaving the practice, death, last data collection), leaving the age group.
# This is the largest step on the full extract (17.8 million people).
# ==============================================================================
source("00_setup.R")
need_file(REGION_FILE, "03_cohorts.R")
s <- start_step("05 denominator")
cdm <- open_cdm()

cdm <- IncidencePrevalence::generateDenominatorCohortSet(
  cdm, name = "denominator", cohortDateRange = c(STUDY_START, STUDY_END),
  ageGroup = c(list(c(0, 150)), AGE_GROUPS), sex = c("Both", "Male", "Female"),
  daysPriorObservation = PRIOR_OBSERVATION_DAYS, requirementInteractions = FALSE)
cdm$denominator <- add_region(cdm$denominator, cdm, "denominator")
print(omopgenerics::settings(cdm$denominator))

overall_id <- omopgenerics::settings(cdm$denominator) |>
  filter(.data$age_group == "0 to 150", .data$sex == "Both") |> pull("cohort_definition_id")
save_result(CohortCharacteristics::summariseCharacteristics(
  cdm$denominator, cohortId = overall_id, ageGroup = AGE_GROUPS,
  demographics = c("age", "sex", "prior_observation"), otherVariables = "region"),
  "4a_denominator_characteristics.csv")
save_result(CohortCharacteristics::summariseCohortCount(cdm$denominator, strata = list("region")),
            "4g_denominator_counts.csv")
end_step(s)
