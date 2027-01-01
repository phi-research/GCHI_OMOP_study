# ==============================================================================
# 00_setup.R : settings, connection and helpers. Every step sources this first.
# ==============================================================================
# Do not run this on its own: each step (01 to 09) starts with source("00_setup.R").
# Self-contained: no other script is needed. No passwords or server addresses here:
# put these lines in your private ~/.Renviron file (then restart R):
#     DB_HOST=<CPRD database server>
#     DB_USER=<your user name>
#     DB_PASSWORD=<your password>
# If DB_USER / DB_PASSWORD are missing, RStudio asks for them in pop-up boxes.
# ==============================================================================

# ---- SETTINGS ------------------------------------------------------------------
DB_NAME        <- "cdm_gold_202606"     # CPRD GOLD OMOP database
DB_PORT        <- 5432
CDM_SCHEMA     <- "public"              # full extract (17.8 million people); "public_100k" = 100k sample
CDM_NAME       <- "cdm_gold_202606"     # label used in the results
WRITE_SCHEMA   <- "results"             # schema where your login may create tables
WRITE_PREFIX   <- "gchi_full_"          # tables kept between steps start with this; step 09 deletes them
OUTPUT_DIR     <- file.path(getwd(), "gchi_full_outputs")

STUDY_START    <- as.Date("2010-01-01")
STUDY_END      <- as.Date("2026-06-30") # end of the cdm_gold_202606 release
MIN_CELL_COUNT <- 10                    # counts from 1 to 9 are hidden in every output
PRIOR_OBSERVATION_DAYS <- 365           # denominator: days of prior registration needed
OUTCOME_WASHOUT_DAYS   <- 30            # incidence: days after an episode before a new one counts
AGE_GROUPS <- list(c(0, 17), c(18, 64), c(65, 74), c(75, 150))
INCLUDE_MAPPED_COHORT  <- TRUE          # also the narrow cohort (SNOMED mapped from ICD-10, no descendants)

# Region: CPRD GOLD records the region of the GP practice (care_site -> location).
REGION_SOURCE  <- "care_site"           # "care_site", "person" or "auto"
REGION_FIELD   <- "location_source_value"
MAX_REGIONS    <- 30                    # a field with more values is not a region (e.g. towns)

# ---- packages ------------------------------------------------------------------------
pkgs <- c("DBI", "dplyr", "tidyr", "clock", "CDMConnector", "omopgenerics", "CodelistGenerator",
          "CohortConstructor", "PatientProfiles", "CohortCharacteristics", "IncidencePrevalence")
missing_pkgs <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing_pkgs)) stop("Install these packages first (run 00_install_packages.R): ", paste(missing_pkgs, collapse = ", "), call. = FALSE)
suppressPackageStartupMessages(library(dplyr))

dir.create(OUTPUT_DIR, showWarnings = FALSE, recursive = TRUE)
OMOP_DIR <- file.path(OUTPUT_DIR, "omop_format")       # the same results in the standard OMOP format (for step 08)
dir.create(OMOP_DIR, showWarnings = FALSE, recursive = TRUE)

# Files that pass information from one step to the next (no patient data)
CODELIST_FILE <- file.path(OUTPUT_DIR, "codelists.rds")     # step 01 -> steps 02, 03
REGION_FILE   <- file.path(OUTPUT_DIR, "region_source.rds") # step 03 -> step 05
COHORTS_FILE  <- file.path(OUTPUT_DIR, "cohorts_built.txt") # step 03 -> steps 04, 06, 07
REGION <- if (file.exists(REGION_FILE)) readRDS(REGION_FILE) else NULL

say <- function(...) message("[GCHI ", format(Sys.time(), "%H:%M:%S"), "] ", ...)

# ---- connection: reused if already open, otherwise YOUR login -------------------------
if (!exists("con", envir = globalenv()) || !tryCatch(DBI::dbIsValid(con), error = function(e) FALSE)) {
  # Opens a PostgreSQL connection. On another database system (SQL Server, Snowflake, ...),
  # open your own DBI connection called `con` before running a step: it is used instead.
  if (!requireNamespace("RPostgres", quietly = TRUE)) stop("Install RPostgres, or open your own connection `con` first.", call. = FALSE)
  db_host <- Sys.getenv("DB_HOST")
  if (!nzchar(db_host)) stop("Put DB_HOST=<server> in your ~/.Renviron file, then restart R.", call. = FALSE)
  db_user <- Sys.getenv("DB_USER"); db_pass <- Sys.getenv("DB_PASSWORD")
  if (!nzchar(db_user)) db_user <- rstudioapi::showPrompt("CPRD login", "Database user name:")
  if (!nzchar(db_pass)) db_pass <- rstudioapi::askForPassword("Database password:")
  con <- DBI::dbConnect(RPostgres::Postgres(), dbname = DB_NAME, host = db_host, port = DB_PORT,
                        user = db_user, password = db_pass)
  rm(db_pass)
  say("connected to ", DB_NAME, " as ", db_user)
}

# The CDM, with any cohort tables made by earlier steps
open_cdm <- function(cohorts = character()) {
  args <- list(con, cdmSchema = CDM_SCHEMA, writeSchema = c(schema = WRITE_SCHEMA, prefix = WRITE_PREFIX),
               cdmName = CDM_NAME, .softValidation = TRUE)
  cdm <- do.call(CDMConnector::cdmFromCon, args)
  if (length(cohorts)) {
    miss <- setdiff(cohorts, omopgenerics::listSourceTables(cdm))
    if (length(miss)) stop("Table(s) ", paste(miss, collapse = ", "), " not found in ", WRITE_SCHEMA,
                           ": run the earlier step that makes them first.", call. = FALSE)
    cdm <- do.call(CDMConnector::cdmFromCon, c(args, list(cohortTables = cohorts)))
  }
  cdm
}
built_cohorts <- function() {
  if (!file.exists(COHORTS_FILE)) stop("Run 03_cohorts.R first.", call. = FALSE)
  readLines(COHORTS_FILE)
}
need_file <- function(f, step) if (!file.exists(f)) stop("Run ", step, " first (", basename(f), " not found).", call. = FALSE)

# ---- region of each person (the GP practice's region) ---------------------------------
region_link <- function(cdm, src) {                    # person_id -> location_id
  if (src == "person") cdm$person |> select("person_id", "location_id")
  else cdm$person |> select("person_id", "care_site_id") |>
    inner_join(cdm$care_site |> select("care_site_id", "location_id"), by = "care_site_id") |>
    select("person_id", "location_id")
}
# Which location field holds the region? list(source, field), or NULL if none is usable
find_region <- function(cdm) {
  if (!"location" %in% names(cdm)) { say("region: no location table"); return(NULL) }
  fields <- if (REGION_FIELD != "auto") REGION_FIELD else c("location_source_value", "state", "county", "city")
  fields <- intersect(fields, colnames(cdm$location))
  sources <- if (REGION_SOURCE == "auto") c("person", "care_site") else REGION_SOURCE
  for (src in sources) for (f in fields) {
    v <- tryCatch(region_link(cdm, src) |>
                    inner_join(cdm$location |> select("location_id", region = all_of(f)), by = "location_id") |>
                    filter(!is.na(.data$region), .data$region != "") |>
                    summarise(n_regions = n_distinct(.data$region), n_persons = n()) |> collect(),
                  error = function(e) NULL)
    if (is.null(v) || !nrow(v)) next
    say("region: ", src, " location.", f, " has ", v$n_regions, " values for ", v$n_persons, " persons")
    if (v$n_regions >= 2 && v$n_regions <= MAX_REGIONS) return(list(source = src, field = f))
  }
  NULL
}
# Add a "region" column to a table with person_id or subject_id (kept in the database)
add_region <- function(x, cdm, name) {
  id <- if ("subject_id" %in% colnames(x)) "subject_id" else "person_id"
  if (is.null(REGION)) return(x |> mutate(region = "Not available") |> compute(name = name, temporary = FALSE))
  reg <- region_link(cdm, REGION$source) |> rename(pid = "person_id") |>
    inner_join(cdm$location |> select("location_id", region = all_of(REGION$field)), by = "location_id") |>
    select("pid", "region")
  x |> left_join(reg, by = setNames("pid", id)) |>
    mutate(region = coalesce(as.character(.data$region), "Missing")) |>
    compute(name = name, temporary = FALSE)
}

# ---- timing: one line per step in step_times.csv -----------------------------------
start_step <- function(name) { say("==== ", name, " started ===="); list(name = name, t0 = Sys.time()) }
end_step <- function(s) {
  mins <- round(as.numeric(difftime(Sys.time(), s$t0, units = "mins")), 1)
  f <- file.path(OUTPUT_DIR, "step_times.csv")
  write.table(data.frame(step = s$name, started = format(s$t0, "%Y-%m-%d %H:%M:%S"), minutes = mins),
              f, sep = ",", row.names = FALSE, col.names = !file.exists(f), append = file.exists(f))
  say("==== ", s$name, " finished in ", mins, " minutes ====")
}

# ---- saving: readable CSV + standard OMOP format, small counts hidden ---------------
save_omop <- function(x, file) {
  omopgenerics::exportSummarisedResult(x, minCellCount = MIN_CELL_COUNT, path = OMOP_DIR,
                                       fileName = sub("\\.csv$", "_omop.csv", file))
}
save_result <- function(x, file) {
  if (is.null(x) || !nrow(x)) { say("(empty) ", file); return(invisible(NULL)) }
  save_omop(x, file)
  tidy <- omopgenerics::tidy(omopgenerics::suppress(x, minCellCount = MIN_CELL_COUNT))
  write.csv(tidy, file.path(OUTPUT_DIR, file), row.names = FALSE, na = "")
  say("wrote ", file, " (", nrow(tidy), " rows)")
  invisible(tidy)
}
# Incidence / prevalence: one row per period with the denominator, the numerator and
# the rate; the denominator attrition (who was left out, and why) in a separate file.
save_ip <- function(x, file, attrition_file = NULL) {
  if (is.null(x) || !nrow(x)) { say("(empty) ", file); return(invisible(NULL)) }
  save_omop(x, file)
  t <- omopgenerics::tidy(omopgenerics::suppress(x, minCellCount = MIN_CELL_COUNT))
  est <- intersect(c("denominator_count", "outcome_count", "person_days", "person_years",
                     "incidence_100000_pys", "incidence_100000_pys_95CI_lower", "incidence_100000_pys_95CI_upper",
                     "prevalence", "prevalence_95CI_lower", "prevalence_95CI_upper"), names(t))
  rates <- t |> filter(.data$variable_name %in% c("Denominator", "Outcome")) |>
    select(-any_of(c("variable_name", "variable_level", "count", "reason", "reason_id"))) |>
    group_by(across(-all_of(est))) |>
    summarise(across(all_of(est), ~ dplyr::first(stats::na.omit(.x))), .groups = "drop") |>
    relocate(any_of(c("outcome_cohort_name", "region", "denominator_age_group", "denominator_sex",
                      "incidence_start_date", "incidence_end_date", "prevalence_start_date", "prevalence_end_date")),
             all_of(est), .after = "cdm_name")
  write.csv(rates, file.path(OUTPUT_DIR, file), row.names = FALSE, na = "")
  say("wrote ", file, " (", nrow(rates), " rows)")
  if (!is.null(attrition_file)) {
    att <- t |> filter(!.data$variable_name %in% c("Denominator", "Outcome")) |>
      select(any_of(c("cdm_name", "outcome_cohort_name", "denominator_age_group", "denominator_sex", "region",
                      "reason_id", "reason", "variable_name", "count"))) |>
      tidyr::pivot_wider(names_from = "variable_name", values_from = "count")
    write.csv(att, file.path(OUTPUT_DIR, attrition_file), row.names = FALSE, na = "")
    say("wrote ", attrition_file, " (", nrow(att), " rows)")
  }
  invisible(rates)
}
save_table <- function(df, file) {      # tables with no patient counts (code lists)
  write.csv(df, file.path(OUTPUT_DIR, file), row.names = FALSE, na = "")
  say("wrote ", file, " (", nrow(df), " rows)")
}
say("setup: ", DB_NAME, ".", CDM_SCHEMA, " -> results in ", OUTPUT_DIR)
