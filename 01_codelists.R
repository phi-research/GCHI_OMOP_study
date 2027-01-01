# ==============================================================================
# 01_codelists.R : heat-related illness (HRI) code lists from the OMOP vocabulary
# ==============================================================================
# Needs only 00_setup.R (connection and folders). It reads ONLY the OMOP vocabulary
# tables (the medical dictionary), no patient data, so it takes minutes.
#
# INPUTS
#   1. The code definitions in SECTION 1 below (ICD-10 codes from Harduar Morano
#      & Watkins 2017, Table 2; SNOMED search words; words that exclude a concept).
#   2. The OMOP vocabulary tables of the CPRD GOLD CDM:
#        concept               every code, its name, vocabulary and domain
#        concept_synonym       other names of each concept
#        concept_relationship  "Maps to" links, e.g. ICD-10 or Read code -> SNOMED
#        concept_ancestor      parent -> child links (descendants)
#
# HOW THE CODE LISTS ARE MADE (each stage prints how many codes it found)
#   A. ICD-10: every ICD-10 code starting T67, X30 or W92, grouped by Table 2.
#   B. ICD-10 -> SNOMED: the standard SNOMED concept(s) each ICD-10 code "Maps to".
#      This is the narrow list ("_any_setting").
#   C. SNOMED by name: CodelistGenerator::getCandidateCodes() searches SNOMED concept
#      names and synonyms for the search words, keeps standard Condition (and, for
#      external causes, Observation) concepts, and adds all their descendants.
#   D. The SNOMED concepts from B, plus all their descendants
#      (CodelistGenerator::getDescendants()).
#   G. Concepts from a colleague's code list file (HRI_complete_codelist.csv: ICD-10 /
#      ICD-10-CM codes with their OMOP concept IDs), added as exact concepts (no
#      descendants) when the searches above did not find them. "Late effect of
#      injury" (435119), used for every "sequela" code, is left out: it is not heat-specific.
#   E. C + D + G together; concepts whose names contain an excluded word (heat rash,
#      sunburn, ...) are left out; each concept is kept in its most specific group.
#      This is the main list ("_snomed"). In CPRD GOLD, GP Read codes are mapped to
#      these SNOMED concepts, so this list finds GP-recorded cases.
#   F. The Read codes (and ICD-10 codes) that map to each SNOMED concept
#      ("Maps to" in concept_relationship), for clinical review.
#
# OUTPUTS (folder gchi_full_outputs/; no patient data, no counts)
#   1a_icd10_concepts.csv          stage A
#   1b_snomed_candidate_codes.csv  stages C and D, with excluded_by_name (TRUE = left out)
#   1c_codelists.csv               the final lists: one row per list and concept
#   1c_read_codes.csv              stage F (always written, even if empty)
#   codelists.rds                  the lists, read by 02_code_use.R and 03_cohorts.R
# ==============================================================================

source("00_setup.R")
s <- start_step("01 code lists")

# ---- SECTION 1: the code definitions (the INPUT; edit here to change the lists) --
# A. ICD-10 codes, matched on the code START with the dot removed (T67.0 -> "T670")
HRI_ICD10 <- list(
  hri_any               = c("T67", "X30", "W92"),        # the paper's case definition
  heatstroke_sunstroke  = "T670",
  heat_syncope_cramps   = c("T671", "T672"),
  heat_exhaustion       = c("T673", "T674", "T675"),
  heat_other            = c("T676", "T677", "T678", "T679"),
  external_cause_heat   = c("X30", "W92")                # exposure to natural / man-made excessive heat
)
ICD10_VOCABULARIES <- c("ICD10", "ICD10CM")

# C. SNOMED search words for each group (concept names and synonyms)
SNOMED_HRI <- list(
  heatstroke_sunstroke = c("heat stroke", "heatstroke", "sunstroke", "heat hyperpyrexia", "heat pyrexia", "thermoplegia"),
  heat_exhaustion      = c("heat exhaustion", "heat prostration"),
  heat_syncope_cramps  = c("heat syncope", "heat collapse", "heat cramp"),
  heat_other           = c("heat oedema", "heat edema", "heat fatigue", "effects of heat", "effect of heat",
                           "heat illness", "heat injury", "heat stress", "disorder due to heat", "hyperthermia due to heat"),
  external_cause_heat  = c("excessive heat", "excessive natural heat", "man-made heat", "exposure to heat")
)
SNOMED_DOMAINS <- list(external_cause_heat = c("Condition", "Observation"))   # all other groups: Condition only

# E. a concept whose name contains any of these words is left out
SNOMED_EXCLUDE <- c("rash", "prickly", "miliaria", "sunburn", "burn", "scald", "flush", "intolerance",
                    "malignant hyperthermia", "therapy", "treatment", "heating", "application", "allergy",
                    "urticaria", "photo", "radiation", "wheat", "labile", "stable", "inactivated", "test",
                    "drug-induced", "drug induced", "occupational history", "no history", "family history",
                    "risk of", "at risk", "advice", "education", "assessment", "screening")
# E. a concept found in several groups is kept in the first of these
GROUP_ORDER <- c("heatstroke_sunstroke", "heat_exhaustion", "heat_syncope_cramps", "heat_other", "external_cause_heat")

# Optional: a clinically REVIEWED list (a copy of 1b_snomed_candidate_codes.csv with a
# column include = TRUE/FALSE). "" = make the list from the vocabulary as above.
SNOMED_CODELIST_FILE <- ""

# G. A colleague's complete code list (columns code, OMOP): its OMOP concepts are added
# when missing. "" or a missing file = skip this stage.
EXTRA_CODELIST_FILE <- "HRI_complete_codelist.csv"
EXTRA_DROP_CONCEPTS <- c(435119)        # Late effect of injury: any injury, not heat-specific

# ---- SECTION 2: the vocabulary (getCandidateCodes() keeps small working tables gchi_cl_*) --
cdm <- CDMConnector::cdmFromCon(con, cdmSchema = CDM_SCHEMA, writeSchema = c(schema = WRITE_SCHEMA, prefix = "gchi_cl_"),
                                cdmName = CDM_NAME, .softValidation = TRUE)

# ---- A. ICD-10 codes -------------------------------------------------------------------
icd <- cdm$concept |>
  filter(.data$vocabulary_id %in% !!ICD10_VOCABULARIES) |>
  mutate(code_nodot = upper(replace(.data$concept_code, ".", ""))) |>
  filter(substr(.data$code_nodot, 1L, 3L) %in% c("T67", "X30", "W92")) |>
  filter(!.data$concept_code %like% "%-%") |>   # drop block headings such as "X30-X39" (forces of nature)
  select("concept_id", "concept_code", "concept_name", "vocabulary_id", "domain_id", "code_nodot") |>
  collect() |> arrange(.data$concept_code)
save_table(icd |> select(-"code_nodot"), "1a_icd10_concepts.csv")
icd10_codelist <- list()
for (g in names(HRI_ICD10)) {
  ids <- icd$concept_id[Reduce(`|`, lapply(HRI_ICD10[[g]], function(p) startsWith(icd$code_nodot, p)))]
  if (length(ids)) icd10_codelist[[paste0(g, "_icd10")]] <- as.integer(sort(unique(ids)))
}
say("A. ICD-10 codes found: ", nrow(icd), " (", paste(sort(unique(icd$vocabulary_id)), collapse = ", "), ")")

# ---- B. ICD-10 -> SNOMED ("Maps to"): the narrow list ---------------------------------
maps <- cdm$concept_relationship |>
  filter(.data$relationship_id == "Maps to", is.na(.data$invalid_reason),
         .data$concept_id_1 %in% !!unlist(icd10_codelist)) |>
  select(from = "concept_id_1", to = "concept_id_2") |> collect()
mapped_codelist <- list()
for (g in names(HRI_ICD10)) {
  to <- unique(maps$to[maps$from %in% icd10_codelist[[paste0(g, "_icd10")]]])
  if (length(to)) mapped_codelist[[paste0(g, "_any_setting")]] <- as.integer(sort(to))
}
say("B. SNOMED concepts the ICD-10 codes map to: ", length(unique(maps$to)))

# ---- C. SNOMED concepts found by name, with descendants (getCandidateCodes) ---------------
cand <- list()
for (g in names(SNOMED_HRI)) {
  dom <- if (!is.null(SNOMED_DOMAINS[[g]])) SNOMED_DOMAINS[[g]] else "Condition"
  x <- CodelistGenerator::getCandidateCodes(cdm, keywords = SNOMED_HRI[[g]], exclude = SNOMED_EXCLUDE,
                                            domains = dom, standardConcept = "Standard",
                                            searchInSynonyms = TRUE, includeDescendants = TRUE)
  if (nrow(x)) cand[[g]] <- dplyr::as_tibble(x) |>
    transmute(group = g, found_by = "name search", concept_id = as.integer(.data$concept_id))
  say("C. ", g, ": ", nrow(x), " SNOMED concepts found by name (with descendants)")
}

# ---- D. the mapped SNOMED concepts from B, with descendants (getDescendants) -------------
for (g in setdiff(names(HRI_ICD10), "hri_any")) {
  to <- mapped_codelist[[paste0(g, "_any_setting")]]
  if (!length(to)) next
  d <- CodelistGenerator::getDescendants(cdm, conceptId = to)
  cand[[paste0(g, "_mapped")]] <- tibble(group = g, found_by = "mapped from ICD-10",
                                         concept_id = unique(c(to, as.integer(d$concept_id))))
  say("D. ", g, ": ", length(unique(c(to, d$concept_id))), " SNOMED concepts mapped from ICD-10 (with descendants)")
}

# ---- G. concepts from the colleague's code list file (exact concepts, no descendants) ----------
if (nzchar(EXTRA_CODELIST_FILE) && file.exists(EXTRA_CODELIST_FILE)) {
  ex <- read.csv(EXTRA_CODELIST_FILE, stringsAsFactors = FALSE, check.names = FALSE)
  ex$code_nodot <- toupper(gsub("[^A-Za-z0-9]", "", ex$code))
  # group: the most specific Table 2 group the code starts with (T67 itself -> heat_other)
  ex$group <- vapply(ex$code_nodot, function(cd) {
    hit <- GROUP_ORDER[vapply(GROUP_ORDER, function(g) any(startsWith(cd, HRI_ICD10[[g]])), logical(1))]
    if (length(hit)) hit[1] else "heat_other"
  }, "")
  ids <- lapply(ex$OMOP, function(x) as.integer(regmatches(x, gregexpr("[0-9]+", x))[[1]]))
  ex_long <- tibble(group = rep(ex$group, lengths(ids)), concept_id = unlist(ids)) |> distinct()
  dropped <- ex_long |> filter(.data$concept_id %in% EXTRA_DROP_CONCEPTS)
  ex_long <- ex_long |> filter(!.data$concept_id %in% EXTRA_DROP_CONCEPTS)
  in_vocab <- cdm$concept |> filter(.data$concept_id %in% !!unique(ex_long$concept_id)) |> pull("concept_id")
  already <- unique(bind_rows(cand)$concept_id)
  cand[["file"]] <- ex_long |> filter(.data$concept_id %in% in_vocab) |> mutate(found_by = "colleague code list file")
  say("G. ", EXTRA_CODELIST_FILE, ": ", nrow(ex), " codes -> ", n_distinct(ex_long$concept_id), " OMOP concepts (",
      n_distinct(dropped$concept_id), " left out as not heat-specific); ",
      sum(!unique(ex_long$concept_id) %in% in_vocab), " not in this vocabulary; ",
      sum(!unique(cand$file$concept_id) %in% already), " new (not found by the searches)")
} else say("G. no colleague code list file (", EXTRA_CODELIST_FILE, "): skipped")

# ---- E. combine, exclude by name, one group per concept -----------------------------------
candidates <- bind_rows(cand) |>
  left_join(cdm$concept |> filter(.data$concept_id %in% !!unique(bind_rows(cand)$concept_id)) |>
              select("concept_id", "concept_code", "concept_name", "domain_id", "vocabulary_id", "standard_concept") |>
              collect(), by = "concept_id") |>
  filter(.data$standard_concept %in% "S", .data$domain_id %in% c("Condition", "Observation")) |>
  mutate(excluded_by_name = grepl(paste(tolower(SNOMED_EXCLUDE), collapse = "|"), tolower(.data$concept_name))) |>
  arrange(match(.data$group, GROUP_ORDER), .data$concept_name)
save_table(candidates, "1b_snomed_candidate_codes.csv")
say("E. candidates: ", n_distinct(candidates$concept_id), " concepts, of which ",
    n_distinct(candidates$concept_id[candidates$excluded_by_name]), " left out by an excluded word")

keep <- if (nzchar(SNOMED_CODELIST_FILE)) {
  r <- read.csv(SNOMED_CODELIST_FILE, stringsAsFactors = FALSE)
  say("E. using the reviewed list ", SNOMED_CODELIST_FILE)
  if ("include" %in% names(r)) r[toupper(as.character(r$include)) %in% c("TRUE", "T", "1", "YES", "Y"), ]
  else r[!as.logical(r$excluded_by_name), ]
} else candidates |> filter(!.data$excluded_by_name)
if (!"found_by" %in% names(keep)) keep$found_by <- ""
# one group per concept: the searches (C, D) decide; the colleague's file (G) only for concepts they did not find
keep <- keep |> arrange(.data$concept_id, .data$found_by == "colleague code list file", match(.data$group, GROUP_ORDER)) |>
  distinct(.data$concept_id, .keep_all = TRUE)
snomed_codelist <- c(list(hri_any = sort(unique(keep$concept_id))), lapply(split(keep$concept_id, keep$group), sort))
names(snomed_codelist) <- paste0(names(snomed_codelist), "_snomed")
say("E. final SNOMED list: ", length(snomed_codelist$hri_any_snomed), " concepts in ",
    length(snomed_codelist) - 1, " groups")

codelists <- list(snomed = omopgenerics::newCodelist(lapply(snomed_codelist, as.integer)),
                  icd10  = omopgenerics::newCodelist(icd10_codelist),
                  mapped = omopgenerics::newCodelist(mapped_codelist))
saveRDS(codelists, CODELIST_FILE)

names_lookup <- cdm$concept |> filter(.data$concept_id %in% !!unique(unlist(codelists))) |>
  select("concept_id", "concept_code", "concept_name", "vocabulary_id") |> collect()
long <- function(cl, type) bind_rows(lapply(names(cl), function(n) tibble(list = type, codelist_name = n, concept_id = cl[[n]])))
save_table(bind_rows(long(codelists$snomed, "SNOMED (main)"), long(codelists$icd10, "ICD-10 source codes"),
                     long(codelists$mapped, "SNOMED mapped from ICD-10 (narrow)")) |>
             left_join(names_lookup, by = "concept_id"), "1c_codelists.csv")

# ---- F. the Read and ICD-10 codes behind each SNOMED concept ("Maps to") -------------------
snomed_ids <- unique(unlist(codelists$snomed))
read_codes <- cdm$concept_relationship |>
  filter(.data$relationship_id == "Maps to", is.na(.data$invalid_reason), .data$concept_id_2 %in% !!snomed_ids,
         .data$concept_id_1 != .data$concept_id_2) |>
  select(source_concept_id = "concept_id_1", snomed_concept_id = "concept_id_2") |>
  inner_join(cdm$concept |> select(source_concept_id = "concept_id", source_code = "concept_code",
                                   source_name = "concept_name", source_vocabulary = "vocabulary_id"),
             by = "source_concept_id") |>
  collect() |>
  left_join(names_lookup |> select(snomed_concept_id = "concept_id", snomed_name = "concept_name"), by = "snomed_concept_id") |>
  left_join(keep |> select(snomed_concept_id = "concept_id", "group"), by = "snomed_concept_id") |>
  relocate("group", "snomed_concept_id", "snomed_name") |>
  arrange(.data$group, .data$snomed_name, .data$source_vocabulary, .data$source_code)
save_table(read_codes, "1c_read_codes.csv")
say("F. source codes mapping to the SNOMED list: ", nrow(read_codes), " (",
    paste(names(table(read_codes$source_vocabulary)), table(read_codes$source_vocabulary), collapse = ", "), ")")

try(CDMConnector::dropSourceTable(cdm, dplyr::everything()), silent = TRUE)   # the working tables (gchi_cl_*)
print(codelists$snomed)
end_step(s)
