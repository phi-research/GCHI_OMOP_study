# ==============================================================================
# 11_feasibility_counts.R : how much data CPRD GOLD has for each protocol outcome
# ==============================================================================
# Needs:  10_feasibility_codelists.R (feasibility_codelists.rds)
# Makes (counts 1 to 9 hidden in every file; nothing patient-level):
#   11a_feasibility_code_use_snomed.csv  records and people per outcome, overall and by year,
#                                        any setting (GP records mapped to SNOMED; plus hospital
#                                        records if linked)       CodelistGenerator::summariseCodeUse
#   11b_feasibility_code_use_icd10.csv   the same for ICD-10-coded (hospital, HES) records
#   11c_feasibility_cohort_counts.csv    episodes and people per outcome (CohortConstructor
#                                        cohort; overlapping records merged into one episode)
#   11d_feasibility_monthly.csv          episodes and people per outcome by calendar month
#   11e_utilisation_and_deaths.csv       B.9: visits by type, ICU stays and deaths, by year
#   11f_feasibility_summary.csv          ONE ROW PER OUTCOME: people and episodes in any setting,
#                                        people with ICD-10 (hospital) records, first and last
#                                        year with 10 or more records, and a rating
#                                        (no codes / fewer than 10 / 10-99 / 100-999 / 1,000+ people)
# The outcome cohort table (gchi_full_feasibility) is kept until 09_cleanup.R.
# On the full extract this step takes hours (it reads every condition record).
# ==============================================================================
source("00_setup.R")
FEAS_FILE <- file.path(OUTPUT_DIR, "feasibility_codelists.rds")
need_file(FEAS_FILE, "10_feasibility_codelists.R")
s <- start_step("11 feasibility counts")
feas <- readRDS(FEAS_FILE)
cdm <- open_cdm()
hide <- function(x) ifelse(!is.na(x) & x > 0 & x < MIN_CELL_COUNT, NA, x)   # counts 1 to 9 hidden
# Code use: the SNOMED and ICD-10 lists get _snomed / _icd10 suffixes, so 11a and 11b
# (same function, same settings) stay distinct when step 08 combines all results.
with_suffix <- function(cl, sfx) omopgenerics::newCodelist(setNames(unclass(cl), paste0(names(cl), sfx)))

# ---- A. records and people per outcome and year (any setting: SNOMED) -------------------
say("A. code use, any setting (SNOMED)")
cu_sn <- CodelistGenerator::summariseCodeUse(with_suffix(feas$snomed, "_snomed"), cdm, countBy = c("record", "person"),
                                             byConcept = FALSE, byYear = TRUE, bySex = FALSE,
                                             dateRange = c(STUDY_START, STUDY_END))
save_result(cu_sn, "11a_feasibility_code_use_snomed.csv")

# ---- B. the same for ICD-10-coded (hospital) records ----------------------------------------
say("B. code use, ICD-10 source codes (hospital records)")
cu_icd <- CodelistGenerator::summariseCodeUse(with_suffix(feas$icd10, "_icd10"), cdm, countBy = c("record", "person"),
                                              byConcept = FALSE, byYear = TRUE, bySex = FALSE,
                                              useSourceCodes = TRUE, dateRange = c(STUDY_START, STUDY_END))
save_result(cu_icd, "11b_feasibility_code_use_icd10.csv")

# ---- C. episodes per outcome (CohortConstructor) --------------------------------------------
say("C. outcome cohorts (", length(feas$snomed), " outcomes)")
cdm$feasibility <- CohortConstructor::conceptCohort(cdm, conceptSet = feas$snomed, name = "feasibility",
                                                     exit = "event_end_date", overlap = "merge") |>
  CohortConstructor::requireInDateRange(dateRange = c(STUDY_START, STUDY_END), name = "feasibility")
save_result(CohortCharacteristics::summariseCohortCount(cdm$feasibility), "11c_feasibility_cohort_counts.csv")

# ---- D. episodes per outcome by calendar month ------------------------------------------------
say("D. monthly episodes")
monthly <- cdm$feasibility |>
  left_join(omopgenerics::settings(cdm$feasibility) |> select("cohort_definition_id", "cohort_name"),
            by = "cohort_definition_id", copy = TRUE) |>
  mutate(year = as.integer(clock::get_year(.data$cohort_start_date)),
         month = as.integer(clock::get_month(.data$cohort_start_date))) |>
  group_by(.data$cohort_name, .data$year, .data$month) |>
  summarise(episodes = n(), persons = n_distinct(.data$subject_id), .groups = "drop") |>
  collect() |>
  mutate(episodes = hide(as.numeric(.data$episodes)), persons = hide(as.numeric(.data$persons))) |>
  left_join(feas$outcomes[, c("id", "table", "outcome")], by = c("cohort_name" = "id")) |>
  relocate("table", id = "cohort_name", "outcome") |>
  arrange(.data$table, .data$id, .data$year, .data$month)
save_table(monthly, "11d_feasibility_monthly.csv")

# ---- E. B.9 healthcare use and deaths, by year --------------------------------------------------
say("E. visits, ICU and deaths")
visit_names <- c("9202" = "GP / outpatient visit", "9203" = "Emergency department visit",
                 "9201" = "Inpatient visit", "262" = "Emergency room and inpatient visit")
visits <- cdm$visit_occurrence |>
  filter(.data$visit_concept_id %in% !!as.integer(names(visit_names)),
         .data$visit_start_date >= !!STUDY_START, .data$visit_start_date <= !!STUDY_END) |>
  mutate(year = as.integer(clock::get_year(.data$visit_start_date))) |>
  group_by(.data$visit_concept_id, .data$year) |>
  summarise(records = n(), persons = n_distinct(.data$person_id), .groups = "drop") |> collect() |>
  mutate(measure = unname(visit_names[as.character(.data$visit_concept_id)])) |> select(-"visit_concept_id")
icu <- if ("visit_detail" %in% names(cdm)) cdm$visit_detail |>
  filter(.data$visit_detail_concept_id == 32037L,
         .data$visit_detail_start_date >= !!STUDY_START, .data$visit_detail_start_date <= !!STUDY_END) |>
  mutate(year = as.integer(clock::get_year(.data$visit_detail_start_date))) |>
  group_by(.data$year) |> summarise(records = n(), persons = n_distinct(.data$person_id), .groups = "drop") |>
  collect() |> mutate(measure = "ICU admission (visit_detail 32037)") else NULL
deaths <- cdm$death |>
  filter(.data$death_date >= !!STUDY_START, .data$death_date <= !!STUDY_END) |>
  mutate(year = as.integer(clock::get_year(.data$death_date))) |>
  group_by(.data$year) |> summarise(records = n(), persons = n_distinct(.data$person_id), .groups = "drop") |>
  collect() |> mutate(measure = "Death (all causes)")
util <- bind_rows(visits, icu, deaths) |>
  mutate(records = hide(as.numeric(.data$records)), persons = hide(as.numeric(.data$persons))) |>
  relocate("measure", "year") |> arrange(.data$measure, .data$year)
save_table(util, "11e_utilisation_and_deaths.csv")

# ---- F. the feasibility table: one row per outcome --------------------------------------------
num <- function(x) suppressWarnings(as.numeric(x))
overall_use <- function(cu, prefix) {
  if (is.null(cu) || !nrow(cu)) return(tibble(id = character()))
  t <- omopgenerics::tidy(omopgenerics::suppress(cu, minCellCount = MIN_CELL_COUNT))
  t$codelist_name <- sub("_(snomed|icd10)$", "", t$codelist_name)   # back to the outcome id
  yr <- if ("year" %in% names(t)) t$year else "overall"
  tot <- t[yr == "overall" & t$variable_name == "overall", c("codelist_name", "record_count", "person_count")]
  yrs <- t[yr != "overall" & num(t$record_count) > 0 & t$variable_name == "overall", c("codelist_name")]
  yrs$year <- num(yr[yr != "overall" & num(t$record_count) > 0 & t$variable_name == "overall"])
  rng <- yrs |> group_by(.data$codelist_name) |> summarise(first = min(.data$year), last = max(.data$year), .groups = "drop")
  out <- tot |> left_join(rng, by = "codelist_name")
  names(out) <- c("id", paste0(prefix, c("_records", "_persons", "_first_year_10plus", "_last_year_10plus")))
  out
}
cc <- omopgenerics::tidy(omopgenerics::suppress(CohortCharacteristics::summariseCohortCount(cdm$feasibility),
                                                 minCellCount = MIN_CELL_COUNT))
cc <- cc |> filter(.data$variable_name %in% c("Number records", "Number subjects")) |>
  mutate(variable_name = ifelse(.data$variable_name == "Number records", "any_setting_episodes", "any_setting_people"),
         count = num(.data$count)) |>
  select(id = "cohort_name", "variable_name", "count") |>
  tidyr::pivot_wider(names_from = "variable_name", values_from = "count")
codes_summary <- read.csv(file.path(OUTPUT_DIR, "10c_feasibility_codelist_summary.csv"), stringsAsFactors = FALSE)
summary_tbl <- feas$outcomes[, c("table", "id", "outcome", "tier", "icd10_text")] |>
  left_join(codes_summary[, c("id", "n_icd10_codes", "n_snomed_concepts")], by = "id") |>
  left_join(overall_use(cu_sn, "any_setting") |> select(-any_of("any_setting_persons")), by = "id") |>   # people: from the cohort below
  left_join(cc, by = "id") |>
  left_join(overall_use(cu_icd, "hospital_icd10"), by = "id") |>
  mutate(feasible_in_gp_data = dplyr::case_when(
    n_snomed_concepts %in% 0 ~ "no codes",
    is.na(.data$any_setting_people) ~ "fewer than 10 people",
    .data$any_setting_people < 100 ~ "very few (10-99 people)",
    .data$any_setting_people < 1000 ~ "limited (100-999 people)",
    TRUE ~ "yes (1,000+ people)"))
save_table(summary_tbl, "11f_feasibility_summary.csv")
print(dplyr::as_tibble(summary_tbl[, intersect(c("table", "outcome", "any_setting_people", "hospital_icd10_persons", "feasible_in_gp_data"), names(summary_tbl))]), n = 100)
end_step(s)
