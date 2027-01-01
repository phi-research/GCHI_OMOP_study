# ==============================================================================
# 03_cohorts.R : CohortConstructor - heat-related illness cohorts
# ==============================================================================
# Needs:  01_codelists.R (codelists.rds)
# Makes:  cohort tables in the write schema, KEPT for steps 04, 06 and 07:
#           gchi_full_hri_snomed  any setting (GP or hospital), SNOMED list with descendants (main)
#           gchi_full_hri_icd10   ICD-10-coded records (only if linked HES data exist)
#           gchi_full_hri_std     narrow: SNOMED mapped from ICD-10, no descendants
#         region_source.rds, cohorts_built.txt (for the later steps)
#         2a_cohort_counts.csv     records and people per cohort, overall and by region
#         2b_cohort_attrition.csv  how each cohort was built, step by step
# An episode starts on the date of a heat-illness record; overlapping records are merged.
# ==============================================================================
source("00_setup.R")
need_file(CODELIST_FILE, "01_codelists.R")
s <- start_step("03 cohorts")
codelists <- readRDS(CODELIST_FILE)
cdm <- open_cdm()

# region of each person: the GP practice's region (care_site -> location)
REGION <- find_region(cdm)
saveRDS(REGION, REGION_FILE)
if (is.null(REGION)) message("No usable region field: results will not be split by region.")

build <- function(cdm, name, codelist, source_codes = FALSE) {
  cdm[[name]] <- CohortConstructor::conceptCohort(cdm, conceptSet = codelist, name = name,
                                                  useSourceFields = source_codes,
                                                  exit = "event_end_date", overlap = "merge") |>
    CohortConstructor::requireInDateRange(dateRange = c(STUDY_START, STUDY_END), name = name)
  cdm[[name]] <- add_region(cdm[[name]], cdm, name)
  message("  ", name, ": ", sum(omopgenerics::cohortCount(cdm[[name]])$number_records), " records in total")
  cdm
}
cohorts <- character()
cdm <- build(cdm, "hri_snomed", codelists$snomed); cohorts <- c(cohorts, "hri_snomed")

if (length(codelists$icd10)) {
  cdm <- build(cdm, "hri_icd10", codelists$icd10, source_codes = TRUE)
  if (sum(omopgenerics::cohortCount(cdm$hri_icd10)$number_records) > 0) cohorts <- c(cohorts, "hri_icd10")
  else message("  No ICD-10-coded records (no linked HES data): hri_icd10 is left out of the later steps.")
}
if (isTRUE(INCLUDE_MAPPED_COHORT) && length(codelists$mapped)) {
  cdm <- build(cdm, "hri_std", codelists$mapped); cohorts <- c(cohorts, "hri_std")
}
writeLines(cohorts, COHORTS_FILE)

# counts and attrition (CohortCharacteristics)
save_result(omopgenerics::bind(lapply(cohorts, function(ch)
  CohortCharacteristics::summariseCohortCount(cdm[[ch]], strata = list("region")))), "2a_cohort_counts.csv")
save_result(omopgenerics::bind(lapply(cohorts, function(ch)
  CohortCharacteristics::summariseCohortAttrition(cdm[[ch]]))), "2b_cohort_attrition.csv")
end_step(s)
