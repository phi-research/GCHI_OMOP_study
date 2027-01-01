# GCHI OMOP study: heat-related illness

R scripts that estimate the **incidence and prevalence of heat-related illness (HRI)** in a
database in the **OMOP Common Data Model** (CDM) format, by age group, sex and region. They also
check whether the database can support the outcomes in the study protocol.

The study was developed on CPRD GOLD (UK primary care) and has been run there successfully
(see [Where it has been run](#where-it-has-been-run)). It does not need CPRD data: it runs on any
OMOP CDM database. You change a few settings to point it at your database
(see [Setup](#setup)) and leave the study-design settings as they are.

The analysis uses the DARWIN EU / OHDSI R packages, one step per script. Each step saves what
the next one needs, so you can run a step, check its output and run the next one later, even
in a new R session or on another day.

> [!IMPORTANT]
> This repository contains code and code lists only, with **no patient data**. The scripts run
> against your own database, inside your own environment. Every output is aggregate, and counts
> from 1 to 9 are hidden.

## Study at a glance

| | |
|---|---|
| **Data** | Any OMOP CDM database with the standard OHDSI vocabularies |
| **Study period** | 1 January 2010 to 30 June 2026, or to the end of your data if that is earlier |
| **Outcome** | Heat-related illness: ICD-10 codes T67, X30 and W92 ([Harduar Morano & Watkins, 2017](https://doi.org/10.1177/0033354917699826)) and the SNOMED concepts they map to. Through the SNOMED list, cases are found whatever coding system they were recorded in (e.g. Read codes in UK primary care), not only ICD-10. |
| **Measures** | Incidence per 100,000 person-years and period prevalence, yearly and monthly |
| **Strata** | Age group (0–17, 18–64, 65–74, 75+), sex, and region where the database records one |
| **Denominator** | People with known sex and year of birth and 365 days of prior observation |
| **Episodes** | Overlapping records are merged into one episode. After an episode, a person is not at risk again for 30 days. |
| **Feasibility** | Record and people counts for the protocol outcomes (tables B.1–B.8, B.9) and negative controls (C.1) |

Step 03 builds up to three HRI cohorts:

- **`hri_snomed`** (main cohort): SNOMED code list with descendants, records in any setting.
- **`hri_icd10`**: records whose source code is ICD-10 or ICD-10-CM, typically hospital data. If your database has none, this cohort is left out automatically.
- **`hri_std`** (narrow cohort): the SNOMED concepts mapped from ICD-10, without descendants.

## Where it has been run

| Database | Database system | Status |
|---|---|---|
| CPRD GOLD (UK primary care), OMOP CDM release `cdm_gold_202606`, full extract (about 17.8 million people) | PostgreSQL | Run successfully |

The defaults in `00_setup.R` are the settings used for this run.

## Repository contents

```text
00_install_packages.R        Install the R packages (run once)
00_setup.R                   Settings, database connection and helpers (every step sources it)
01_codelists.R               HRI code lists from the OMOP vocabulary
02_code_use.R                How often each code is recorded (optional)
03_cohorts.R                 HRI cohorts
04_characteristics.R         Who the cases are
05_denominator.R             Population at risk
06_incidence.R               Incidence rates
07_prevalence.R              Period prevalence
08_combine_results.R         Combine all results and zip them for output checking
09_cleanup.R                 Delete the tables the study created in your database
10_feasibility_codelists.R   Code lists for the protocol outcomes
11_feasibility_counts.R      Counts for the protocol outcomes
run_all_steps.R              Run every step in one go (e.g. as an overnight Background Job)
HRI_complete_codelist.csv    Extra HRI code list (ICD-10 codes with OMOP concept IDs) read by step 01
```

## Requirements

- **R** and **RStudio**. RStudio provides the login pop-ups and Background Jobs.
- **An OMOP CDM database** with:
  - the standard OHDSI vocabulary tables (`concept`, `concept_relationship`, `concept_ancestor`,
    `concept_synonym`), including SNOMED and ICD-10 or ICD-10-CM;
  - read access to the CDM schema, and permission to create tables in a write schema.
- **Database system:** on PostgreSQL the scripts connect for you. On Redshift, SQL Server,
  Snowflake, Databricks or DuckDB you open the connection yourself (see
  [Other database systems](#other-database-systems)).
- **R packages**, installed by `00_install_packages.R`:

  | Package | Min. version | Used for |
  |---|---|---|
  | [CDMConnector](https://cran.r-project.org/package=CDMConnector) | 2.0.0 | Connecting R to the OMOP CDM |
  | [omopgenerics](https://cran.r-project.org/package=omopgenerics) | 1.0.0 | Results format, small-count suppression |
  | [CodelistGenerator](https://cran.r-project.org/package=CodelistGenerator) | 3.4.0 | Code lists, code use |
  | [CohortConstructor](https://cran.r-project.org/package=CohortConstructor) | 0.4.0 | Building cohorts |
  | [PatientProfiles](https://cran.r-project.org/package=PatientProfiles) | 1.3.0 | Age, sex and other patient details |
  | [CohortCharacteristics](https://cran.r-project.org/package=CohortCharacteristics) | 1.0.0 | Describing cohorts |
  | [IncidencePrevalence](https://cran.r-project.org/package=IncidencePrevalence) | 1.0.0 | Denominators, incidence and prevalence |

  Also needed: DBI, dplyr, tidyr, clock, rstudioapi and the driver for your database system.

## Setup

**1. Get the code** onto the machine or server where you will run it:

```bash
git clone https://github.com/phi-research/GCHI_OMOP_study.git
```

You can also download it from GitHub with *Code › Download ZIP*. Keep all the files in one
folder. `HRI_complete_codelist.csv` must stay next to the scripts.

**2. Install the packages.** Set `DBMS` at the top of `00_install_packages.R` to one of
`postgresql`, `redshift`, `sql server`, `snowflake`, `databricks` or `duckdb`, then run it
once. The script prints a version table at the end; keep it in case the study team asks for
your package versions. Installing from source on a Linux server can take 20 to 60 minutes.
If the server has no internet access, ask your IT team to install the packages it lists.

**3. Add your database login** (PostgreSQL only; on other systems see
[Other database systems](#other-database-systems)). Put these lines in your private
`~/.Renviron` file (open it with `file.edit("~/.Renviron")`), then restart R:

```ini
DB_HOST=<database server>
DB_USER=<your user name>
DB_PASSWORD=<your password>
```

If `DB_USER` or `DB_PASSWORD` is missing, RStudio asks for it in a pop-up box. Do not put
credentials in the scripts.

**4. Edit the settings** at the top of `00_setup.R`. Every step reads its settings from there.
The defaults are those of the CPRD GOLD database the study was developed on.

*Change these to match your database:*

| Setting | Default (CPRD GOLD) | Set it to |
|---|---|---|
| `DB_NAME` | `cdm_gold_202606` | Your database name (PostgreSQL connection only) |
| `DB_PORT` | `5432` | Your database port (PostgreSQL connection only) |
| `CDM_SCHEMA` | `public` | The schema that holds your OMOP CDM and vocabulary tables |
| `WRITE_SCHEMA` | `results` | A schema where you can create tables |
| `CDM_NAME` | `cdm_gold_202606` | A short name for your database. It labels every result and names the combined results file, so the study team can tell each partner's results apart. |
| `STUDY_END` | `2026-06-30` | The last date of your data, if that is earlier |
| `REGION_SOURCE`, `REGION_FIELD` | `care_site`, `location_source_value` | Where your database records region (see below) |

*Keep these as they are* unless the study team asks you to change them. They define the study,
so they should be the same in every database:

| Setting | Value | Meaning |
|---|---|---|
| `STUDY_START` | `2010-01-01` | Start of the study period |
| `MIN_CELL_COUNT` | `10` | Counts below this (1–9) are hidden in every output |
| `PRIOR_OBSERVATION_DAYS` | `365` | Days of prior observation needed to enter the denominator |
| `OUTCOME_WASHOUT_DAYS` | `30` | Days after an episode before a new one counts |
| `AGE_GROUPS` | 0–17, 18–64, 65–74, 75+ | Age strata |
| `INCLUDE_MAPPED_COHORT` | `TRUE` | Also build the narrow `hri_std` cohort |
| `WRITE_PREFIX` | `gchi_full_` | Prefix of every table the study creates. Change it only if it clashes with tables you already have. |

**Region.** By default step 03 reads each person's region from the location of their care site
(`care_site` → `location`). In CPRD GOLD, that is the region of the GP practice. If your
database records region somewhere else, set both `REGION_SOURCE` and `REGION_FIELD` to `"auto"`.
Step 03 then tries the person's location and the care site's location, in the fields
`location_source_value`, `state`, `county` and `city`. A field is used only if it has 2 to 30
different values (`MAX_REGIONS`), so towns or postcodes are not mistaken for regions. If no
field qualifies, every step still runs and the results are not split by region.

**5. Set the working directory** to the project folder: in RStudio choose
*Session › Set Working Directory › To Source File Location*, or open the folder as a project.

### Other database systems

`00_setup.R` opens a PostgreSQL connection from the login in your `~/.Renviron`. On any other
database system, or to connect to PostgreSQL another way, open your own DBI connection called
`con` before you run a step. Every step then uses your connection:

```r
con <- DBI::dbConnect(odbc::odbc(), ...)   # your own connection, named con
source("01_codelists.R")
```

A Background Job starts a fresh R session that does not have your connection. If you run
`run_all_steps.R` as a Background Job, put your `con <- ...` line at the top of that file.

## Running the study

### One step at a time (recommended)

Open each script in order and press **Source**. The steps save their hand-offs in two places:

- **Files** in `gchi_full_outputs/`: code lists, region choice, list of built cohorts.
- **Tables** in your write schema: cohorts and the denominator.

So you can stop after any step and continue later.

```mermaid
flowchart LR
    subgraph HRI["Heat-related illness analysis"]
        S01["01 code lists"] --> S02["02 code use (optional)"]
        S01 --> S03["03 cohorts"]
        S03 --> S04["04 characteristics"]
        S03 -- region --> S05["05 denominator"]
        S03 --> S06["06 incidence"]
        S05 --> S06
        S03 --> S07["07 prevalence"]
        S05 --> S07
    end
    subgraph FEAS["Protocol feasibility"]
        S10["10 feasibility code lists"] --> S11["11 feasibility counts"]
    end
    S02 & S03 & S04 & S05 & S06 & S07 & S11 --> S08["08 combine and zip"]
```

| Step | Script | OMOP package(s) | Needs | Writes to `gchi_full_outputs/` |
|---|---|---|---|---|
| 01 | `01_codelists.R` | CodelistGenerator | `HRI_complete_codelist.csv` | `codelists.rds`, `1a_icd10_concepts.csv`, `1b_snomed_candidate_codes.csv`, `1c_codelists.csv`, `1c_read_codes.csv` |
| 02 | `02_code_use.R` | CodelistGenerator | 01 | `1d_code_use_snomed.csv`, `1e_code_use_icd10.csv`. Optional: no later step needs it. |
| 03 | `03_cohorts.R` | CohortConstructor | 01 | Cohort tables (kept in the database), `2a_cohort_counts.csv`, `2b_cohort_attrition.csv` |
| 04 | `04_characteristics.R` | CohortCharacteristics | 03 | `3a_characteristics.csv` |
| 05 | `05_denominator.R` | IncidencePrevalence | 03 (region only) | Denominator table (kept in the database), `4a_denominator_characteristics.csv`, `4g_denominator_counts.csv` |
| 06 | `06_incidence.R` | IncidencePrevalence | 03, 05 | `4b_incidence_yearly.csv`, `4c_incidence_monthly.csv`, `4f_denominator_attrition.csv` |
| 07 | `07_prevalence.R` | IncidencePrevalence | 03, 05 | `4d_prevalence_yearly.csv`, `4e_prevalence_monthly.csv` |
| 08 | `08_combine_results.R` | omopgenerics | Any of the steps above | `results_<CDM_NAME>_all.csv`, plus `gchi_full_outputs.zip` |
| 09 | `09_cleanup.R` | CDMConnector | None | Deletes the tables kept in the database (see [Cleaning up](#cleaning-up)) |
| 10 | `10_feasibility_codelists.R` | CodelistGenerator | None | `10a_feasibility_icd10_codes.csv`, `10b_feasibility_snomed_codes.csv`, `10c_feasibility_codelist_summary.csv`, `feasibility_codelists.rds` |
| 11 | `11_feasibility_counts.R` | CodelistGenerator, CohortConstructor, CohortCharacteristics | 10 | `11a`–`11e` counts, and **`11f_feasibility_summary.csv`**, the feasibility table |

**Run times** depend on the size of your database. On CPRD GOLD (about 17.8 million people),
steps 01 and 10 took minutes because they read only the vocabulary tables. Step 02 took an hour
or more, and step 11 took hours because it reads every condition record. Step 05 builds the
denominator from the whole population, so it is also slow on a large database.
`step_times.csv` records how long each step took.

### All steps in one go

`run_all_steps.R` runs steps 01–07, then 10 and 11, then 08. It is meant to run overnight as
an **RStudio Background Job**, with the working directory set to this folder.

- To leave out steps that have already run, set `SKIP`, e.g. `SKIP <- c("01", "02")`.
- If step 01 or 03 fails, the run stops there. If any other step fails, the error is printed and
  the run continues.

## Code lists

The HRI definitions are in **SECTION 1 of `01_codelists.R`**: ICD-10 codes, SNOMED search words
and exclusion words. They are part of the study design, so do not change them unless the study
team asks you to. Step 01 reads only the OMOP vocabulary tables, no patient data, and builds
the lists in these stages:

1. **ICD-10:** every ICD-10 or ICD-10-CM code starting with T67, X30 or W92, grouped as in
   Harduar Morano & Watkins (2017), Table 2.
2. **ICD-10 → SNOMED:** the standard SNOMED concepts each ICD-10 code maps to. This is the narrow list.
3. **SNOMED by name:** concepts whose names or synonyms match the search words, plus their
   descendants.
4. **Supplementary list:** concepts from `HRI_complete_codelist.csv` that the searches did not
   find, added as exact concepts. "Late effect of injury" (concept 435119) is left out because
   it is not specific to heat.
5. **Exclusions:** concepts whose names contain an exclusion word (heat rash, sunburn, …) are
   removed. This gives the main list.

`1c_read_codes.csv` lists the source codes in your vocabulary (e.g. Read, ICD-10, ICD-10-CM)
that map to each SNOMED concept, for clinical review.

Because the lists are built from your own vocabulary tables, they can differ slightly between
databases with different vocabulary versions. The code-list files (`1a`–`1c`, `10a`–`10c`) are
included in the results so that the study team can compare them.

## Outputs

All outputs are written to `gchi_full_outputs/`, which is created automatically:

| Output | Contents |
|---|---|
| `1a_…csv` to `11f_…csv` | Readable result tables |
| `omop_format/` | The same results in the standard OMOP summarised-result format |
| `results_<CDM_NAME>_all.csv` | Every OMOP-format result in one file (step 08) |
| `step_times.csv` | Start time and duration of each step |
| `*.rds`, `cohorts_built.txt` | Files that pass information between steps (no patient data) |

Step 08 also writes **`gchi_full_outputs.zip`** next to the output folder. It holds the readable
CSVs, the combined results file and `step_times.csv`, ready for output checking.

In the incidence and prevalence files (`4b` to `4e`), each row holds the denominator (people and
person-years), the numerator (outcome count) and the rate.

**Disclosure control:** counts from 1 to 9 are hidden in every output (`MIN_CELL_COUNT`), and
nothing patient-level is written. Do not commit outputs to this repository.

## Sending results to the study team

1. Make sure step 08 has run (`run_all_steps.R` runs it last). It writes `gchi_full_outputs.zip`
   next to the `gchi_full_outputs/` folder.
2. Check the zip under your organisation's output-checking rules before it leaves your
   environment. Counts from 1 to 9 are already hidden, and nothing patient-level is in it.
3. Send the zip to the study team, with the package version table from
   `00_install_packages.R` if they ask for it.
4. When you have finished, run `09_cleanup.R` to delete the study's tables from your database.

## Feasibility of the protocol outcomes (steps 10 and 11)

Steps 10 and 11 do not depend on steps 01 to 07. The outcome definitions are in
**SECTION 1 of `10_feasibility_codelists.R`**, copied from protocol tables B.1 to B.8 and C.1:
outcome, tier, ICD-10 codes and the protocol's OMOP concept ID. Step 10 builds two lists for
each outcome:

- **ICD-10 codes**, which find records coded in ICD-10 or ICD-10-CM, usually hospital data.
- **The SNOMED concepts those codes map to, plus their descendants**, which find records in any
  setting and any coding system mapped to SNOMED (e.g. Read codes in UK primary care).

The protocol's concept ID is checked, not added. Step 10 reports its name, whether the SNOMED
list contains it and how many of its descendants the list is missing. For outcomes marked
`[TO CONFIRM]`, it suggests concept IDs.

Step 11 counts records, people and episodes for each outcome, overall, by year and by month. It
also counts visits, ICU stays and deaths by year (`11e`, table B.9), using the standard OMOP
visit concepts. **`11f_feasibility_summary.csv`** is the one-page answer, with one row per outcome,
rated *no codes*, *fewer than 10*, *10–99*, *100–999* or *1,000+ people*.

## Rerunning and troubleshooting

- **A step fails:** fix the problem and rerun that step. Earlier steps do not need to be rerun.
  Steps 03 and 05 replace their own tables when rerun.
- **`Table(s) ... not found ... run the earlier step that makes them first`:** a step it needs
  has not run yet, or `09_cleanup.R` has deleted its tables.
- **`Install these packages first`:** run `00_install_packages.R`.
- **`Put DB_HOST=<server> in your ~/.Renviron file`:** add your login (Setup, step 3) and restart R.
  On a system other than PostgreSQL, open your own connection `con` first.
- **`No ICD-10-coded records (no linked HES data): hri_icd10 is left out`:** this is expected if
  your database does not use ICD-10 or ICD-10-CM as a source vocabulary. The other cohorts still run.
- **`No usable region field: results will not be split by region`:** see **Region** in
  [Setup](#setup). The study still runs without it.
- **Step 01 finds no ICD-10 codes:** check that the ICD10 or ICD10CM vocabulary is loaded in your
  vocabulary tables.
- **Changed code lists:** rerun from step 01, then steps 03 onward (or step 11 after changing step 10).

## Cleaning up

`09_cleanup.R` deletes every table in the write schema whose name starts with `WRITE_PREFIX`
(`gchi_full_`): the HRI cohorts, the denominator and the feasibility cohort. Run it only when you
have finished. Afterwards, steps 03 and 05 must be rerun before steps 04, 06 or 07 can run again.

## References

- Harduar Morano L, Watkins S. Evaluation of diagnostic codes in morbidity and mortality data
  sources for heat-related illness surveillance. *Public Health Rep.* 2017;132(3):326–335.
  [doi:10.1177/0033354917699826](https://doi.org/10.1177/0033354917699826)

## Learning resources

If you are new to the OMOP CDM or to the R tools used here, work through these roughly in order.

**1. The OMOP CDM and OHDSI**

- [The Book of OHDSI](https://ohdsi.github.io/TheBookOfOhdsi/): start with the chapters
  *The Common Data Model* and *Standardized Vocabularies*, then *Defining Cohorts* and
  *Characterization*.
- [EHDEN Academy](https://academy.ehden.eu/): online courses on the OMOP CDM and the OHDSI tools.
- [OMOP CDM documentation](https://ohdsi.github.io/CommonDataModel/): every table and field, for
  reference.

**2. Concepts and code lists**

- [ATHENA](https://athena.ohdsi.org/): search the OMOP vocabularies, for example to look up a
  concept ID from `1c_codelists.csv` and see its descendants and mappings.

**3. R with databases and the OMOP CDM**

- [R for Data Science (2e)](https://r4ds.hadley.nz/): R and dplyr basics, if you are new to R.
- [Tidy R programming with the OMOP Common Data Model](https://ohdsi.github.io/Tidy-R-programming-with-OMOP/)
  (Burn & Català, 2025): how to work with an OMOP CDM database from R, from creating a CDM
  reference to building and working with cohorts. It uses the same family of packages as this study.
- The package websites, each with worked guides (vignettes):

  | Package | Used in steps |
  |---|---|
  | [CDMConnector](https://darwin-eu.github.io/CDMConnector/) | All (connection to the CDM) |
  | [omopgenerics](https://darwin-eu.github.io/omopgenerics/) | All (results format, small-count suppression) |
  | [CodelistGenerator](https://darwin-eu.github.io/CodelistGenerator/) | 01, 02, 10, 11 |
  | [CohortConstructor](https://ohdsi.github.io/CohortConstructor/) | 03, 11 |
  | [CohortCharacteristics](https://darwin-eu.github.io/CohortCharacteristics/) | 03, 04, 05, 11 |
  | [PatientProfiles](https://darwin-eu.github.io/PatientProfiles/) | Used by the packages above (age, sex, prior observation) |
  | [IncidencePrevalence](https://darwin-eu.github.io/IncidencePrevalence/) | 05, 06, 07 |

**4. Practise without real data**

- CDMConnector can download small synthetic OMOP CDM databases (Eunomia) to practise on. See
  [`eunomiaDir()`](https://darwin-eu.github.io/CDMConnector/reference/eunomiaDir.html) and
  [`exampleDatasets()`](https://darwin-eu.github.io/CDMConnector/reference/exampleDatasets.html).

**5. Getting help**

- [OHDSI Forums](https://forums.ohdsi.org/): questions and answers from the OHDSI community,
  including vocabulary and CDM questions.
- [DARWIN EU](https://www.darwin-eu.org/): the European Medicines Agency's data network, behind
  most of the R packages used here.
- [CPRD](https://www.cprd.com/): the UK data source the study was developed on.
