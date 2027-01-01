# ==============================================================================
# 10_feasibility_codelists.R : code lists for the protocol outcome tables B.1 to B.8 and C
# ==============================================================================
# Needs only 00_setup.R. Reads ONLY the OMOP vocabulary tables (no patient data).
#
# INPUT: the outcome definitions in SECTION 1, copied from the protocol tables
#   (B.1 to B.8 and the C.1 negative controls): outcome, tier, ICD-10 codes and the
#   protocol's OMOP concept ID where one is given. Edit them there.
#
# HOW EACH OUTCOME'S CODE LISTS ARE MADE
#   1. ICD-10: every ICD-10 code in the vocabulary that starts with one of the outcome's
#      codes (I21-I22 -> I21, I21.0, ..., I22.9). Block headings such as "I20-I25" are
#      left out. This list finds HOSPITAL records (linked HES, ICD-10 coded).
#   2. SNOMED: the standard SNOMED concepts these ICD-10 codes "Map to", plus all their
#      descendants (CodelistGenerator::getDescendants()), Condition and Observation only.
#      This list finds records in ANY setting; in CPRD GOLD, GP Read codes are mapped to
#      SNOMED, so this is the list that finds GP-recorded cases.
#   3. The protocol's OMOP concept ID is CHECKED, not added: its name, whether it is in
#      the SNOMED list, and how many of its descendants the list does not have. For
#      outcomes marked [TO CONFIRM], the SNOMED concepts the ICD-10 codes map to are
#      given as suggestions.
#
# OUTPUTS (gchi_full_outputs/; no patient data)
#   10a_feasibility_icd10_codes.csv       ICD-10 codes per outcome
#   10b_feasibility_snomed_codes.csv      SNOMED concepts per outcome
#   10c_feasibility_codelist_summary.csv  one row per outcome: number of codes, protocol
#                                         concept check, suggested concept IDs
#   feasibility_codelists.rds             read by 11_feasibility_counts.R
# ==============================================================================
source("00_setup.R")
s <- start_step("10 feasibility code lists")

ICD10_VOCABULARIES <- c("ICD10", "ICD10CM")

# ---- SECTION 1: the protocol outcomes (the INPUT) ------------------------------------
# icd(): ICD-10 codes and ranges as written in the protocol; "I21-I22" = I21 and I22,
# "J44.0-J44.1" = J44.0 and J44.1. Each code also includes all codes below it.
icd <- function(...) {
  x <- toupper(gsub("[[:space:].]", "", unlist(strsplit(c(...), "[,;]"))))
  x <- gsub("\u2013|\u2014", "-", x)                       # en dash / em dash -> hyphen
  unique(unlist(lapply(x[nzchar(x)], function(p) {
    if (!grepl("-", p)) return(p)
    ab <- strsplit(p, "-")[[1]]
    L <- substr(ab[1], 1, 1); w <- nchar(ab[1]) - 1
    paste0(L, formatC(seq(as.integer(substring(ab[1], 2)), as.integer(substring(ab[2], 2))), width = w, flag = "0"))
  })))
}
o <- function(id, table, outcome, tier, icd10_text, codes, protocol_concept_id = NA_integer_)
  data.frame(id = id, table = table, outcome = outcome, tier = tier, icd10_text = icd10_text,
             codes = I(list(codes)), protocol_concept_id = as.integer(protocol_concept_id))

OUTCOMES <- rbind(
  # B.1 Direct thermal and weather injury (heat-related illness itself: see 01_codelists.R)
  o("b1_heat_related_illness", "B.1", "Heat-related illness (heatstroke, exhaustion, syncope, cramps; natural heat)", "Core", "T67, X30", icd("T67", "X30"), 4322438),
  o("b1_accidental_hypothermia", "B.1", "Accidental hypothermia", "Core", "T68", icd("T68"), 381005),
  o("b1_frostbite", "B.1", "Frostbite", "Core", "T33-T35", icd("T33-T35")),
  o("b1_reduced_temperature_other", "B.1", "Other effects of reduced temperature", "Core", "T69", icd("T69")),
  o("b1_natural_cold_external", "B.1", "Exposure to excessive natural cold (external cause)", "Core", "X31", icd("X31")),
  o("b1_sunburn_uv", "B.1", "Sunburn and UV exposure", "Optional", "L55, X32", icd("L55", "X32")),
  o("b1_lightning", "B.1", "Lightning", "Optional", "T75.0", icd("T75.0")),
  o("b1_drowning", "B.1", "Drowning and non-fatal submersion", "Core", "T75.1, W65-W74, X38, V90-V94, Y21",
    icd("T75.1", "W65-W74", "X38", "V90-V94", "Y21")),
  o("b1_cataclysmic_storm", "B.1", "Cataclysmic storm (external cause)", "Core", "X37", icd("X37")),
  o("b1_flood", "B.1", "Flood (external cause)", "Core", "X38", icd("X38")),
  o("b1_avalanche_landslide", "B.1", "Avalanche, landslide, mudslide (external cause)", "Optional", "X36", icd("X36")),
  o("b1_fall_ice_snow", "B.1", "Fall on ice and snow", "Optional", "W00", icd("W00")),
  o("b1_carbon_monoxide", "B.1", "Carbon monoxide poisoning", "Core", "T58", icd("T58")),
  # B.2 Cardiovascular
  o("b2_acute_mi", "B.2", "Acute myocardial infarction", "Core", "I21-I22", icd("I21-I22"), 4329847),
  o("b2_heart_failure", "B.2", "Heart failure", "Core", "I50", icd("I50"), 316139),
  o("b2_stroke", "B.2", "Stroke, ischaemic and haemorrhagic", "Core", "I60-I64", icd("I60-I64"), 443454),
  o("b2_tia", "B.2", "Transient ischaemic attack", "Core", "G45", icd("G45")),
  o("b2_arrhythmia", "B.2", "Arrhythmia and conduction disorder", "Core", "I47-I49", icd("I47-I49")),
  o("b2_cardiac_arrest", "B.2", "Cardiac arrest", "Core", "I46", icd("I46")),
  o("b2_hypertensive_disease", "B.2", "Hypertensive disease", "Optional", "I10-I15", icd("I10-I15")),
  o("b2_pulmonary_embolism", "B.2", "Pulmonary embolism", "Optional", "I26", icd("I26")),
  o("b2_peripheral_arterial", "B.2", "Peripheral arterial disease", "Optional", "I73-I74", icd("I73-I74")),
  o("b2_circulatory_all", "B.2", "All circulatory disease (broad)", "Broad", "I00-I99", icd("I00-I99")),
  # B.3 Renal and metabolic
  o("b3_aki", "B.3", "Acute kidney injury", "Core", "N17", icd("N17"), 197320),
  o("b3_renal_broad", "B.3", "Renal disease (broad)", "Broad", "N00-N05, N08, N17-N19, N25-N27",
    icd("N00-N05", "N08", "N17-N19", "N25-N27")),
  o("b3_dehydration", "B.3", "Volume depletion and dehydration", "Core", "E86", icd("E86"), 433753),
  o("b3_electrolyte", "B.3", "Electrolyte disorders, including hypo- and hypernatraemia", "Core", "E87", icd("E87")),
  o("b3_kidney_stones", "B.3", "Kidney stones", "Core", "N20", icd("N20"), 319040),
  o("b3_uti", "B.3", "Urinary tract infection", "Core", "N39.0", icd("N39.0")),
  o("b3_septicaemia", "B.3", "Septicaemia", "Optional", "A40-A41", icd("A40-A41")),
  o("b3_rhabdomyolysis", "B.3", "Rhabdomyolysis", "Optional", "M62.8", icd("M62.8")),
  o("b3_diabetic_decompensation", "B.3", "Diabetic decompensation and hypoglycaemia", "Optional",
    "E10-E14 (.0/.1), E16.0-E16.2", c(paste0(rep(icd("E10-E14"), each = 2), c("0", "1")), icd("E16.0-E16.2"))),
  # B.4 Respiratory
  o("b4_asthma", "B.4", "Asthma, including status asthmaticus", "Core", "J45-J46", icd("J45-J46"), 317009),
  o("b4_copd_exacerbation", "B.4", "COPD exacerbation", "Core", "J44.0-J44.1", icd("J44.0-J44.1"), 255573),
  o("b4_allergic_rhinitis", "B.4", "Allergic rhinitis", "Core", "J30", icd("J30"), 4010350),
  o("b4_pneumonia_lrti", "B.4", "Pneumonia and lower respiratory tract infection", "Core", "J12-J18, J20-J22",
    icd("J12-J18", "J20-J22")),
  o("b4_chest_pain_resp_symptoms", "B.4", "Non-cardiac chest pain and respiratory symptoms", "Optional", "R06-R07", icd("R06-R07")),
  o("b4_smoke_inhalation", "B.4", "Smoke inhalation", "Optional", "T59", icd("T59")),
  o("b4_respiratory_all", "B.4", "All respiratory disease (broad)", "Broad", "J00-J99", icd("J00-J99")),
  # B.5 Vector-borne
  o("b5_lyme", "B.5", "Lyme disease", "Core", "A69.2, M01.2, L90.4", icd("A69.2", "M01.2", "L90.4"), 132623),
  o("b5_dengue", "B.5", "Dengue", "Core", "A90-A91, A97", icd("A90-A91", "A97"), 432791),
  o("b5_west_nile", "B.5", "West Nile virus infection", "Core", "A92.3", icd("A92.3")),
  o("b5_chikungunya_zika", "B.5", "Chikungunya, Zika", "Optional", "A92.0, A92.5", icd("A92.0", "A92.5")),
  o("b5_malaria", "B.5", "Malaria", "Core", "B50-B54", icd("B50-B54")),
  o("b5_tick_borne_encephalitis", "B.5", "Tick-borne encephalitis", "Optional", "A84", icd("A84")),
  o("b5_leishmaniasis", "B.5", "Leishmaniasis", "Optional", "B55", icd("B55")),
  # B.6 Water- and food-borne
  o("b6_cholera", "B.6", "Cholera", "Core", "A00", icd("A00")),
  o("b6_salmonella", "B.6", "Salmonella infection", "Core", "A01-A02", icd("A01-A02"), 140888),
  o("b6_shigella_ecoli_campylobacter", "B.6", "Shigellosis, E. coli and Campylobacter infection", "Core", "A03-A04", icd("A03-A04")),
  o("b6_crypto_giardia", "B.6", "Cryptosporidiosis and giardiasis", "Core", "A07.1-A07.2", icd("A07.1-A07.2")),
  o("b6_gastroenteritis_unspecified", "B.6", "Unspecified infectious gastroenteritis and diarrhoea", "Core",
    "A08-A09, K52.9, R19.7", icd("A08-A09", "K52.9", "R19.7"), 4302065),
  o("b6_leptospirosis", "B.6", "Leptospirosis", "Core", "A27", icd("A27")),
  o("b6_vibrio", "B.6", "Non-cholera Vibrio infection", "Optional", "A05.3, A48.8", icd("A05.3", "A48.8")),
  o("b6_hepatitis_a_e", "B.6", "Hepatitis A and E", "Optional", "B15, B17.2", icd("B15", "B17.2")),
  # B.7 Mental health and neurological
  o("b7_mental_all", "B.7", "Any mental or behavioural disorder (broad)", "Broad", "F01-F99", icd("F01-F99")),
  o("b7_anxiety_stress", "B.7", "Anxiety, stress-related and adjustment disorders, including PTSD", "Core", "F41, F43", icd("F41", "F43"), 436070),
  o("b7_mood", "B.7", "Mood disorders, including depression", "Core", "F30-F39", icd("F30-F39"), 435308),
  o("b7_psychosis", "B.7", "Schizophrenia and acute psychosis", "Core", "F20-F29", icd("F20-F29")),
  o("b7_delirium", "B.7", "Delirium", "Core", "F05", icd("F05"), 4162879),
  o("b7_self_harm", "B.7", "Intentional self-harm and suicide", "Core", "X60-X84, R45.8", icd("X60-X84", "R45.8")),
  o("b7_substance_use", "B.7", "Substance use disorders", "Optional", "F10-F19", icd("F10-F19")),
  # B.8 Pregnancy outcomes
  o("b8_pregnancy", "B.8", "Pregnancy (denominator definition)", "Core", "Z32, Z34, Z36, O09-O16, O20-O29, O85-O92, O98-O99",
    icd("Z32", "Z34", "Z36", "O09-O16", "O20-O29", "O85-O92", "O98-O99")),
  o("b8_preterm", "B.8", "Preterm labour and delivery", "Core", "O60 (mother); P07.2-P07.3 (newborn)", icd("O60", "P07.2-P07.3")),
  o("b8_hypertensive_pregnancy", "B.8", "Hypertensive disorders of pregnancy", "Core", "O13-O16", icd("O13-O16")),
  o("b8_stillbirth", "B.8", "Stillbirth", "Optional", "P95, Z37.1", icd("P95", "Z37.1")),
  # C.1 Negative control outcomes
  o("c_epilepsy", "C.1", "Epilepsy (negative control)", "Control", "G40-G41", icd("G40-G41")),
  o("c_appendicitis", "C.1", "Appendicitis (negative control)", "Control", "K35-K37", icd("K35-K37")),
  o("c_long_bone_fracture", "C.1", "Long-bone fracture (negative control, heat only)", "Control", "S42, S52, S72, S82",
    icd("S42", "S52", "S72", "S82"))
)
say("protocol outcomes: ", nrow(OUTCOMES), " (", paste(names(table(OUTCOMES$table)), table(OUTCOMES$table), collapse = ", "), ")")

# ---- SECTION 2: the vocabulary --------------------------------------------------------
cdm <- open_cdm()
roots <- unique(substr(unlist(OUTCOMES$codes), 1, 3))
icd_all <- cdm$concept |>
  filter(.data$vocabulary_id %in% !!ICD10_VOCABULARIES) |>
  mutate(code_nodot = upper(replace(.data$concept_code, ".", ""))) |>
  filter(substr(.data$code_nodot, 1L, 3L) %in% !!roots, !.data$concept_code %like% "%-%") |>
  select("concept_id", "concept_code", "concept_name", "vocabulary_id", "code_nodot") |>
  collect()

# 1. ICD-10 codes per outcome
icd_codes <- bind_rows(lapply(seq_len(nrow(OUTCOMES)), function(i) {
  p <- OUTCOMES$codes[[i]]
  icd_all[Reduce(`|`, lapply(p, function(x) startsWith(icd_all$code_nodot, x))), ] |>
    mutate(id = OUTCOMES$id[i], .before = 1)
}))
save_table(icd_codes |> left_join(OUTCOMES[, c("id", "table", "outcome")], by = "id") |>
             select("table", "id", "outcome", "concept_id", "concept_code", "concept_name", "vocabulary_id"),
           "10a_feasibility_icd10_codes.csv")

# 2. SNOMED: what the ICD-10 codes map to, with descendants
maps <- cdm$concept_relationship |>
  filter(.data$relationship_id == "Maps to", is.na(.data$invalid_reason),
         .data$concept_id_1 %in% !!unique(icd_codes$concept_id)) |>
  select(icd_concept_id = "concept_id_1", concept_id = "concept_id_2") |> collect()
std_info <- function(ids) cdm$concept |> filter(.data$concept_id %in% !!unique(ids)) |>
  select("concept_id", "concept_name", "domain_id", "vocabulary_id", "standard_concept") |> collect()
snomed <- bind_rows(lapply(OUTCOMES$id, function(id) {
  mapped <- unique(maps$concept_id[maps$icd_concept_id %in% icd_codes$concept_id[icd_codes$id == id]])
  if (!length(mapped)) return(NULL)
  d <- CodelistGenerator::getDescendants(cdm, conceptId = as.integer(mapped))
  tibble(id = id, concept_id = unique(c(as.integer(mapped), as.integer(d$concept_id))),
         found_by = ifelse(concept_id %in% mapped, "mapped from ICD-10", "descendant"))
}))
snomed <- snomed |> left_join(std_info(snomed$concept_id), by = "concept_id") |>
  filter(.data$standard_concept %in% "S", .data$domain_id %in% c("Condition", "Observation"))
save_table(snomed |> left_join(OUTCOMES[, c("id", "table", "outcome")], by = "id") |>
             select("table", "id", "outcome", "concept_id", "concept_name", "domain_id", "vocabulary_id", "found_by"),
           "10b_feasibility_snomed_codes.csv")

# 3. check the protocol concept IDs; suggestions for [TO CONFIRM]
pc <- OUTCOMES$protocol_concept_id[!is.na(OUTCOMES$protocol_concept_id)]
pc_info <- std_info(pc)
summary_tbl <- bind_rows(lapply(seq_len(nrow(OUTCOMES)), function(i) {
  id <- OUTCOMES$id[i]; p <- OUTCOMES$protocol_concept_id[i]
  sn <- snomed$concept_id[snomed$id == id]
  top <- snomed |> filter(.data$id == !!id, .data$found_by == "mapped from ICD-10") |> distinct(.data$concept_id, .data$concept_name)
  check <- if (is.na(p)) list(name = NA, standard = NA, in_list = NA, desc_missing = NA) else {
    inf <- pc_info[pc_info$concept_id == p, ]
    dd <- tryCatch(CodelistGenerator::getDescendants(cdm, conceptId = p)$concept_id, error = function(e) p)
    list(name = if (nrow(inf)) inf$concept_name else "NOT IN VOCABULARY",
         standard = if (nrow(inf)) inf$standard_concept %in% "S" else NA,
         in_list = p %in% sn, desc_missing = sum(!unique(dd) %in% sn))
  }
  tibble(table = OUTCOMES$table[i], id = id, outcome = OUTCOMES$outcome[i], tier = OUTCOMES$tier[i],
         icd10_protocol = OUTCOMES$icd10_text[i],
         n_icd10_codes = sum(icd_codes$id == id), n_snomed_concepts = length(unique(sn)),
         protocol_concept_id = p, protocol_concept_name = check$name, protocol_concept_standard = check$standard,
         protocol_concept_in_snomed_list = check$in_list,
         protocol_descendants_not_in_list = check$desc_missing,
         suggested_concepts = paste0(head(top$concept_id, 8), " ", head(top$concept_name, 8), collapse = "; "),
         note = paste(c(if (sum(icd_codes$id == id) == 0) "no ICD-10 code found in this vocabulary",
                        if (length(sn) == 0) "no SNOMED concept: nothing to count in GP data"), collapse = "; "))
}))
save_table(summary_tbl, "10c_feasibility_codelist_summary.csv")

# the code lists for step 11 (outcomes without codes are left out)
keep_nonempty <- function(x) x[lengths(x) > 0]
icd_cl <- keep_nonempty(lapply(setNames(OUTCOMES$id, OUTCOMES$id), function(id) as.integer(sort(unique(icd_codes$concept_id[icd_codes$id == id])))))
sn_cl  <- keep_nonempty(lapply(setNames(OUTCOMES$id, OUTCOMES$id), function(id) as.integer(sort(unique(snomed$concept_id[snomed$id == id])))))
saveRDS(list(outcomes = OUTCOMES[, setdiff(names(OUTCOMES), "codes")],
             icd10 = omopgenerics::newCodelist(icd_cl), snomed = omopgenerics::newCodelist(sn_cl)),
        file.path(OUTPUT_DIR, "feasibility_codelists.rds"))
say("ICD-10 lists: ", length(icd_cl), " outcomes; SNOMED lists: ", length(sn_cl), " outcomes; ",
    sum(summary_tbl$n_snomed_concepts == 0), " outcomes have no SNOMED concept")
end_step(s)
