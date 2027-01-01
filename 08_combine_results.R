# ==============================================================================
# 08_combine_results.R : all results in one file, and a zip for output checking
# ==============================================================================
# Needs:  any of steps 02 to 07 (it combines whatever is there)
# Makes:  results_<CDM_NAME>_all.csv   every result in the standard OMOP format
#         gchi_full_outputs.zip        the readable CSVs, the combined file and step_times.csv
# Everything is already suppressed (counts 1 to 9 hidden); nothing patient-level.
# ==============================================================================
source("00_setup.R")
s <- start_step("08 combine results")
files <- list.files(OMOP_DIR, pattern = "_omop\\.csv$", full.names = TRUE)
if (!length(files)) stop("No results yet: run steps 02 to 07 first.", call. = FALSE)
message("Combining: ", paste(basename(files), collapse = ", "))
# Each file's results are labelled with the file they came from (settings column
# source_file), so results from different steps are never merged or dropped as duplicates.
read_one <- function(f) {
  x <- omopgenerics::importSummarisedResult(f)
  omopgenerics::newSummarisedResult(dplyr::as_tibble(x),
    settings = omopgenerics::settings(x) |> dplyr::mutate(source_file = basename(f)))
}
res <- omopgenerics::bind(lapply(files, read_one))
omopgenerics::exportSummarisedResult(res, minCellCount = MIN_CELL_COUNT, path = OUTPUT_DIR,
                                     fileName = paste0("results_", CDM_NAME, "_all.csv"))

keep <- list.files(OUTPUT_DIR, pattern = "\\.csv$", full.names = TRUE)
zf <- file.path(dirname(OUTPUT_DIR), "gchi_full_outputs.zip")
if (file.exists(zf)) file.remove(zf)
utils::zip(zf, keep, flags = "-j -q")
message("Zip for output checking: ", zf)
end_step(s)
