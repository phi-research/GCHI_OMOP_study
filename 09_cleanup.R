# ==============================================================================
# 09_cleanup.R : delete the cohort tables kept between steps
# ==============================================================================
# Run ONLY when you have finished with steps 03 to 07: afterwards they have to be
# rebuilt (03 and 05) before 04, 06 or 07 can run again. It deletes only tables
# whose names start with WRITE_PREFIX ("gchi_full_") in your write schema.
# ==============================================================================
source("00_setup.R")
cdm <- open_cdm()
tabs <- omopgenerics::listSourceTables(cdm)
if (!length(tabs)) {
  message("Nothing to delete.")
} else {
  message("Deleting from ", WRITE_SCHEMA, ": ", paste0(WRITE_PREFIX, tabs, collapse = ", "))
  CDMConnector::dropSourceTable(cdm, dplyr::everything())
  if (file.exists(COHORTS_FILE)) file.remove(COHORTS_FILE)
  message("Done.")
}
