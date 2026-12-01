#' BRFSS reporting jurisdictions: FIPS codes, names, and Census regions
#'
#' Every jurisdiction that appears in the BRFSS `_STATE` value-label
#' maps: the 50 states, the District of Columbia, and the participating
#' territories (American Samoa, Guam, Palau, Puerto Rico, Virgin
#' Islands). `fips` matches the `_STATE` column in the data, so this
#' table joins directly onto any extract, and it is what the `states`
#' argument of [read_brfss()] and [brfss_design()] accepts names and
#' postal abbreviations from.
#'
#' @format A tibble with 56 rows and 5 columns:
#' \describe{
#'   \item{fips}{Census state FIPS code (integer), as in `_STATE`.}
#'   \item{name}{Jurisdiction name, e.g. `"Texas"`.}
#'   \item{abbr}{Two-letter postal abbreviation, e.g. `"TX"`.}
#'   \item{region}{Census region (`Northeast`, `Midwest`, `South`,
#'     `West`); `NA` for territories, which the Census regions do not
#'     cover.}
#'   \item{division}{Census division, e.g. `"West South Central"`;
#'     `NA` for territories.}
#' }
#' @source Census state FIPS codes (FIPS PUB 5-2) and Census regions
#'   and divisions; jurisdiction list cross-checked against CDC's
#'   `_STATE` format maps. Not every jurisdiction participates every
#'   year; see the `datasets` article for how reporting areas changed.
#' @examples
#' brfss_states
#' @seealso The `states` argument of [read_brfss()] and
#'   [brfss_design()]; the *Merging BRFSS with external data* article.
"brfss_states"

#' The 2000 projected U.S. standard population
#'
#' The year-2000 projected U.S. population (Census P25-1130) used for
#' direct age standardization, in the two groupings BRFSS work needs:
#' `set = "age19"` is NCHS's 19 standard five-year age groups (all
#' ages), and `set = "adult6"` is the adult population collapsed to
#' BRFSS's `_AGE_G` groups (18-24, 25-34, 35-44, 45-54, 55-64, 65+).
#'
#' `adult6` is the 2000 standard cut to `_AGE_G`, not a published
#' distribution in its own right: it is a finer partition of the ones
#' that are. Klein and Schoenborn's distribution #9, which BRFSS uses,
#' has five groups with 45-64 combined (18-24 .128810, 25-34 .182648,
#' 35-44 .219077, 45-64 .299194, 65+ .170271), and CDC's own guide to
#' direct age adjustment of BRFSS data specifies three (18-44 .530535,
#' 45-64 .299194, 65+ .170271). To reproduce a CDC table adjusted with
#' either, sum the corresponding `adult6` rows: 45-54 and 55-64 give the
#' 45-64 weight, and the first three give the 18-44 weight, each within
#' four units of the last digit CDC prints (the sums are 0.5305366 and
#' 0.2991955 against .530535 and .299194, since these rows are the 2000
#' projection re-aggregated rather than CDC's rounded figures copied).
#' The difference is far below anything an estimate shows. Adjusting
#' with six groups
#' instead is a defensible choice, and a different one, so say which you
#' used.
#'
#' @format A tibble with 25 rows and 6 columns:
#' \describe{
#'   \item{set}{`"age19"` or `"adult6"`; use one set at a time.}
#'   \item{age_group}{Label, e.g. `"18-24"`, `"85+"`.}
#'   \item{age_min,age_max}{Group bounds in years; `age_max` is `NA`
#'     for the open-ended top group.}
#'   \item{std_pop}{Standard population count.}
#'   \item{std_weight}{`std_pop` normalized within the set (each set
#'     sums to 1).}
#' }
#' Rows run in ascending age order within each set, so the `adult6`
#' rows are in `_AGE_G` code order (1 through 6), which is the order
#' `survey::svystandardize()` expects for its `population` argument
#' (it matches that vector to the levels of `by` by position, without
#' checking names).
#' @source Aggregated from SEER's single-age rendering of the Census
#'   P25-1130 year-2000 projected population,
#'   <https://seer.cancer.gov/stdpopulations/>. Anchors verified
#'   against the published tables: under-1 3,794,901; 85+ 4,259,173;
#'   the two adult groups Klein & Schoenborn publish unsplit carry
#'   their weights (18-24 = 0.12881, 65+ = 0.17027). Klein RJ,
#'   Schoenborn CA. *Age adjustment using the 2000 projected U.S.
#'   population.* Healthy People 2010 Statistical Notes No. 20.
#'   Hyattsville, MD: NCHS; 2001.
#' @examples
#' brfss_std_pop_2000
#' @seealso The *Age-adjusted prevalence* article for the
#'   `survey::svystandardize()` workflow this table feeds.
"brfss_std_pop_2000"

#' How CDC stores its calculated variables: implied decimals by year
#'
#' CDC stores some calculated variables as whole numbers with implied
#' decimals: a stored 2704 in `_BMI5` is a body mass index of 27.04.
#' Nothing in the files says so, and the scale is not a property of the
#' name. `_BMI2` is stored times 10 in 2000, times 10,000 in 2001, and
#' times 100 in 2002. `HTM` and `WTKG` hold true meters and kilograms
#' in 2001 and hundredths from 2002. `_PACKDAY` holds true packs in
#' 2022 and hundredths in 2024. This table gives the divisor for each
#' variable and year, the unit the result is in, and the evidence
#' behind it.
#'
#' The package never rescales anything: [read_brfss()] returns the file
#' as CDC published it. Divide yourself, after removing the special
#' codes (see Details).
#'
#' @details
#' Every divisor was found in the data. Each variable was recomputed in
#' natural units from the raw answers in the same year's file (reported
#' weight and height for body mass index, drinking days and drinks per
#' occasion for weekly drinks) and compared with the stored column,
#' whose ratio to the recomputed value sits at 1, 10, 100, 1000, or
#' 10,000. CDC's own statement, from that variable's codebook entry or
#' from the SAS code in a calculated-variables document, is quoted
#' beside it. `evidence` says how the two relate:
#'
#' * `"data and CDC"`: recomputed, and CDC's document states the same
#'   scale.
#' * `"data; CDC says otherwise"`: recomputed, and CDC's document states
#'   a different scale. The divisor follows the file. CDC's 2005
#'   codebook gives the 2002 to 2009 fruit and vegetable servings two
#'   implied decimals, and one serving a day is stored as 10.
#' * `"data only"`: recomputed, with no CDC statement found. CDC's site
#'   carries no documents for some early years.
#' * `"CDC only"`: the activity MET values, which cannot be recomputed
#'   without CDC's activity table.
#'
#' The quoted document is one from the run of years the variable kept
#' that scale, not necessarily the row's own year.
#'
#' A variable with no row here is not thereby certified unscaled. The
#' table covers the calculated variables found to carry implied
#' decimals in at least one year, in every year they exist, and it
#' gives no valid ranges. CDC's special codes sit above the valid range
#' in stored units and have to go before any division. `na = TRUE`
#' clears the ones the label catalog knows, such as 99900 in
#' `_DRNKWK2`, and cannot clear the ones it does not, such as 99900 in
#' `MAXVO21_` and 99000 in `PAFREQ1_`.
#'
#' @format A tibble with 284 rows and 9 columns:
#' \describe{
#'   \item{variable}{CDC variable name.}
#'   \item{year}{Survey year.}
#'   \item{divisor}{What to divide the stored value by: 1, 10, 100,
#'     1000, or 10000.}
#'   \item{decimals}{The same fact as a count of implied decimals.}
#'   \item{unit}{Unit of the value after dividing.}
#'   \item{evidence}{How the divisor is supported; see Details.}
#'   \item{cdc_quote}{CDC's wording, verbatim apart from collapsed
#'     white space; `NA` when none was found.}
#'   \item{cdc_document}{The CDC document the quote is from.}
#'   \item{note}{Anything a reader should know about the row; mostly
#'     `NA`.}
#' }
#'
#' @source The data evidence is computed by
#'   `data-raw/10_scales_evidence.R` in the package repository, over
#'   the hosted survey years. CDC's wording
#'   from the BRFSS codebooks and "Calculated Variables in Data Files"
#'   documents for 1998 to 2024,
#'   <https://www.cdc.gov/brfss/annual_data/annual_data.htm>, retrieved
#'   through the Internet Archive.
#'
#' @examples
#' # Every scale the name _BMI2 was stored under
#' brfss_scales[
#'   brfss_scales$variable == "_BMI2",
#'   c("year", "divisor", "unit", "evidence")
#' ]
#' @seealso [brfss_codebook()], which reports the scale on each
#'   variable's card.
"brfss_scales"
