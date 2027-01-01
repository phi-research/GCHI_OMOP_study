# ==============================================================================
# 00_install_packages.R : install the R packages the study needs (run ONCE)
# ==============================================================================
# Run this once on the computer or server where you will run the steps
# (set DBMS below first). Then edit 00_setup.R and run the steps in order.
# Installing from source on a Linux server can take 20 to 60 minutes.
# If your server has no internet access, ask your IT team to install the
# packages listed below (or bring them in through your data environment's
# import route, e.g. an airlock).
# ==============================================================================

# Your database system: the matching driver is installed too.
# One of: "postgresql", "redshift", "sql server", "snowflake", "databricks", "duckdb"
DBMS <- "postgresql"

# The OMOP (DARWIN EU / OHDSI) packages the study uses, with the minimum
# versions it was tested with
study_packages <- c(
  CDMConnector          = "2.0.0",   # connect R to an OMOP CDM database
  omopgenerics          = "1.0.0",   # code lists, cohorts, results format, small-count suppression
  CodelistGenerator     = "3.4.0",   # find SNOMED concepts, code use
  CohortConstructor     = "0.4.0",   # build cohorts from code lists
  PatientProfiles       = "1.3.0",   # age, sex and other patient details
  CohortCharacteristics = "1.0.0",   # describe cohorts
  IncidencePrevalence   = "1.0.0",   # denominators, incidence and prevalence
  DBI = "1.1.0", dplyr = "1.1.0", clock = "0.7.0", rstudioapi = "0.14", tidyr = "1.3.0"
)
drivers <- list("postgresql" = "RPostgres", "redshift" = "RPostgres", "sql server" = "odbc",
                "snowflake" = "odbc", "databricks" = "odbc", "duckdb" = "duckdb")
driver <- drivers[[tolower(DBMS)]]
if (is.null(driver)) stop("DBMS must be one of: ", paste(names(drivers), collapse = ", "))
optional <- character()

need <- c(study_packages, setNames("0.0.0", driver), optional)
installed_ok <- function(p, v) requireNamespace(p, quietly = TRUE) && utils::packageVersion(p) >= v
todo <- names(need)[!mapply(installed_ok, names(need), need)]
if (length(todo)) {
  message("Installing: ", paste(todo, collapse = ", "))
  install.packages(todo, Ncpus = max(1L, parallel::detectCores() - 1L))
} else message("All packages are already installed.")

# Check, and print the versions (send this table with your results if asked)
v <- data.frame(package = names(need), minimum = unname(need),
                installed = vapply(names(need), function(p)
                  if (requireNamespace(p, quietly = TRUE)) as.character(utils::packageVersion(p)) else "MISSING", ""))
v$ok <- v$installed != "MISSING" & mapply(function(i, m) i == "MISSING" || package_version(i) >= m, v$installed, v$minimum)
print(v, row.names = FALSE)
if (!all(v$ok[v$package %in% c(names(study_packages), driver)])) {
  stop("Some packages are missing or too old (ok = FALSE above). Fix these before running the study.", call. = FALSE)
}
message("Done. Next: edit the settings at the top of 00_setup.R, then run the steps in order (01, 02, ...).")
