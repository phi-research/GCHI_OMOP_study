# ==============================================================================
# 02_code_use.R : CodelistGenerator - how often each code is recorded
# ==============================================================================
# Needs:  01_codelists.R (codelists.rds)
# Makes:  1d_code_use_snomed.csv   records and people per SNOMED code, by year and sex
#         1e_code_use_icd10.csv    the same for the ICD-10 source codes (HES only)
# Optional for the later steps: nothing else depends on it. It scans the whole
# condition and observation tables, so on the full extract it can take an hour or more.
# ==============================================================================
source("00_setup.R")
need_file(CODELIST_FILE, "01_codelists.R")
s <- start_step("02 code use")
codelists <- readRDS(CODELIST_FILE)
cdm <- open_cdm()

code_use_snomed <- CodelistGenerator::summariseCodeUse(codelists$snomed, cdm, countBy = c("record", "person"),
                                                       byConcept = TRUE, byYear = TRUE, bySex = TRUE,
                                                       dateRange = c(STUDY_START, STUDY_END))
save_result(code_use_snomed, "1d_code_use_snomed.csv")

if (length(codelists$icd10)) {
  code_use_icd10 <- CodelistGenerator::summariseCodeUse(codelists$icd10, cdm, countBy = c("record", "person"),
                                                        byConcept = TRUE, byYear = TRUE, bySex = TRUE,
                                                        useSourceCodes = TRUE, dateRange = c(STUDY_START, STUDY_END))
  save_result(code_use_icd10, "1e_code_use_icd10.csv")
}
end_step(s)
