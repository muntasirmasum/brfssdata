# labels = "haven": haven::labelled columns that keep CDC's numeric codes
# and carry the catalog's value labels, for handing to tools that speak
# that format. The fixture label catalog is described where it is built,
# in write_fixture_labels().

# The haven mode reads the variable catalog as well as the label
# catalog, so every cache here ships both.
local_haven_cache <- function(years, ..., env = parent.frame()) {
  local_brfss_cache(years, catalog = TRUE, ..., env = env)
}

test_that("labels = 'haven' keeps the codes and attaches the value labels", {
  skip_if_not_installed("haven")
  local_haven_cache(2023)
  raw <- read_brfss(2023, vars = "GENHLTH", quiet = TRUE)
  dat <- read_brfss(2023, vars = "GENHLTH", quiet = TRUE, labels = "haven")
  expect_s3_class(dat$GENHLTH, "haven_labelled")
  # The whole point of the mode: nothing about the values changes.
  expect_identical(as.numeric(dat$GENHLTH), raw$GENHLTH)
  expect_identical(
    attr(dat$GENHLTH, "labels"),
    c(
      "Excellent" = 1,
      "Very good" = 2,
      "Good" = 3,
      "Fair" = 4,
      "Poor" = 5,
      "Don't know/Not Sure" = 7,
      "Refused" = 9
    )
  )
})

test_that("a partial map is labelled where a factor has to refuse", {
  # PHYSHLTH's format names only 77, 88, and 99; 1 to 30 are day counts.
  # A factor cannot hold that, so labels = TRUE leaves the column alone.
  # A labelled vector can: the three codes get names and the counts stay
  # numbers.
  skip_if_not_installed("haven")
  local_haven_cache(2023)
  raw <- read_brfss(2023, vars = "PHYSHLTH", quiet = TRUE)
  dat <- read_brfss(2023, vars = "PHYSHLTH", quiet = TRUE, labels = "haven")
  expect_s3_class(dat$PHYSHLTH, "haven_labelled")
  expect_identical(
    attr(dat$PHYSHLTH, "labels"),
    c("Dont know/Not sure" = 77, "None" = 88, "Refused" = 99)
  )
  expect_identical(as.numeric(dat$PHYSHLTH), raw$PHYSHLTH)
})

test_that("two codes that share a label are both labelled, without a note", {
  # factor() would merge the two codes into one level, which is why
  # labels = TRUE refuses DUPLABEL and says so. The codes stay distinct
  # in a labelled vector, so there is nothing to refuse or report.
  skip_if_not_installed("haven")
  local_haven_cache(2023, extra = list("2023" = "DUPLABEL"))
  expect_no_message(
    dat <- read_brfss(2023, vars = "DUPLABEL", quiet = TRUE, labels = "haven"),
    class = "brfssdata_duplicate_label_note"
  )
  expect_identical(attr(dat$DUPLABEL, "labels"), c("Same" = 0, "Same" = 1))
})

test_that("identifier and design columns stay plain numbers", {
  # `_STATE == 6` and the survey design both depend on these being
  # ordinary numeric columns, whatever the labels mode.
  skip_if_not_installed("haven")
  local_haven_cache(2023)
  dat <- read_brfss(2023, quiet = TRUE, labels = "haven")
  for (col in c("_STATE", "_LLCPWT", "_STSTR", "_PSU")) {
    expect_false(inherits(dat[[col]], "haven_labelled"), label = col)
  }
})

# --- what still keeps plain codes -------------------------------------------

# Replace the fixture label catalog and keep the manifest's hash for it
# current, so the read path does not try to refresh it.
replace_labels_catalog <- function(dir, rows, years = 2023) {
  write_fixture_parquet(rows, file.path(dir, "brfss_labels.parquet"))
  write_fixture_manifest(dir, years)
}

test_that("a code with two labels keeps plain codes in the haven mode too", {
  # Shaped like _RFSMOK2 in 2001: code 1 is "YES" in one format and
  # "NO" in another. A labelled vector allows one label per code, and
  # choosing between them could invert the variable.
  skip_if_not_installed("haven")
  dir <- local_haven_cache(
    2023,
    add_cols = list("2023" = list(RISKVAR = c(1, 2)))
  )
  replace_labels_catalog(
    dir,
    data.frame(
      year = 2023L,
      variable = "RISKVAR",
      code = c(1L, 1L, 2L),
      label = c("NO", "YES", "AT RISK"),
      complete = TRUE,
      stringsAsFactors = FALSE
    )
  )
  dat <- read_brfss(2023, vars = "RISKVAR", quiet = TRUE, labels = "haven")
  expect_false(inherits(dat$RISKVAR, "haven_labelled"))
  expect_setequal(dat$RISKVAR, c(1, 2))
})

test_that("na = TRUE clears the missing codes and drops their labels", {
  # A label for a code no row can hold any more would describe nothing.
  skip_if_not_installed("haven")
  local_haven_cache(2023)
  dat <- read_brfss(
    2023,
    vars = "GENHLTH",
    quiet = TRUE,
    labels = "haven",
    na = TRUE
  )
  expect_identical(
    attr(dat$GENHLTH, "labels"),
    c("Excellent" = 1, "Very good" = 2, "Good" = 3, "Fair" = 4, "Poor" = 5)
  )
  expect_true(anyNA(dat$GENHLTH))
  expect_false(any(as.numeric(dat$GENHLTH) %in% c(7, 9)))
})

test_that("wording that changed meaning keeps plain codes and warns", {
  # One labelled column carries one label set for every row, exactly
  # like a factor, so the newest wording would restate older answers.
  skip_if_not_installed("haven")
  local_haven_cache(
    c(2022, 2023),
    extra = list("2022" = "SEMDRIFT", "2023" = "SEMDRIFT")
  )
  expect_warning(
    dat <- read_brfss(
      2022:2023,
      vars = "SEMDRIFT",
      quiet = TRUE,
      labels = "haven"
    ),
    class = "brfssdata_label_drift_warning"
  )
  expect_false(inherits(dat$SEMDRIFT, "haven_labelled"))
})

test_that("a code set that changes across the years keeps plain codes", {
  # DRIFTVAR gains code 2 in 2023. For a partial map a code missing
  # from one year's format may be an ordinary value there, so the
  # later year's label cannot be applied to it.
  skip_if_not_installed("haven")
  local_haven_cache(
    c(2022, 2023),
    extra = list("2022" = "DRIFTVAR", "2023" = "DRIFTVAR")
  )
  dat <- read_brfss(
    2022:2023,
    vars = "DRIFTVAR",
    quiet = TRUE,
    labels = "haven"
  )
  expect_false(inherits(dat$DRIFTVAR, "haven_labelled"))
})

test_that("cosmetic rewording is labelled in the newest year's wording", {
  skip_if_not_installed("haven")
  local_haven_cache(
    c(2022, 2023),
    extra = list("2022" = "COSDRIFT", "2023" = "COSDRIFT")
  )
  dat <- read_brfss(
    2022:2023,
    vars = "COSDRIFT",
    quiet = TRUE,
    labels = "haven"
  )
  expect_identical(
    attr(dat$COSDRIFT, "labels"),
    c("Anytime less than 12 months ago" = 0, "Never" = 1)
  )
})

test_that("a column stored as text is left as it is", {
  # A labelled vector needs labels of its values' own type, and the
  # catalog's codes are numbers. Text here means a file predating the
  # current releases, not something to relabel on the fly.
  skip_if_not_installed("haven")
  local_haven_cache(
    2023,
    add_cols = list("2023" = list(TRAPVAR = c(1, 2, 3))),
    chr_cols = list("2023" = "TRAPVAR")
  )
  dat <- read_brfss(2023, vars = "TRAPVAR", quiet = TRUE, labels = "haven")
  expect_type(dat$TRAPVAR, "character")
  expect_false(inherits(dat$TRAPVAR, "haven_labelled"))
})

# --- variable labels --------------------------------------------------------

# The variable catalog as the hosted asset shapes it: one description
# per variable and year.
replace_variables_catalog <- function(dir, rows, years) {
  write_fixture_parquet(rows, file.path(dir, "brfss_variables.parquet"))
  write_fixture_manifest(dir, years)
}

test_that("a labelled column carries the variable's description", {
  skip_if_not_installed("haven")
  dir <- local_haven_cache(2023)
  replace_variables_catalog(
    dir,
    data.frame(
      variable = "GENHLTH",
      label = "GENERAL HEALTH",
      year = 2023L,
      stringsAsFactors = FALSE
    ),
    years = 2023
  )
  dat <- read_brfss(2023, vars = "GENHLTH", quiet = TRUE, labels = "haven")
  expect_identical(attr(dat$GENHLTH, "label", exact = TRUE), "GENERAL HEALTH")
})

test_that("pooled years take the newest year's description", {
  skip_if_not_installed("haven")
  dir <- local_haven_cache(c(2022, 2023))
  replace_variables_catalog(
    dir,
    data.frame(
      variable = "GENHLTH",
      label = c("General health", "General health status"),
      year = c(2022L, 2023L),
      stringsAsFactors = FALSE
    ),
    years = c(2022, 2023)
  )
  dat <- read_brfss(2022:2023, vars = "GENHLTH", quiet = TRUE, labels = "haven")
  expect_identical(
    attr(dat$GENHLTH, "label", exact = TRUE),
    "General health status"
  )
})

test_that("a column with no value labels still gets its description", {
  # A continuous variable has nothing in the label catalog, and tools
  # that read labelled data still expect to be told what it is.
  skip_if_not_installed("haven")
  dir <- local_haven_cache(
    2023,
    add_cols = list("2023" = list(HEIGHTVAR = c(160, 175)))
  )
  replace_variables_catalog(
    dir,
    data.frame(
      variable = "HEIGHTVAR",
      label = "REPORTED HEIGHT IN CENTIMETERS",
      year = 2023L,
      stringsAsFactors = FALSE
    ),
    years = 2023
  )
  dat <- read_brfss(2023, vars = "HEIGHTVAR", quiet = TRUE, labels = "haven")
  expect_false(inherits(dat$HEIGHTVAR, "haven_labelled"))
  expect_identical(
    attr(dat$HEIGHTVAR, "label", exact = TRUE),
    "REPORTED HEIGHT IN CENTIMETERS"
  )
  expect_setequal(dat$HEIGHTVAR, c(160, 175))
})

test_that("identifier and design columns get no description either", {
  # They are excluded from every labeling path, and a stray attribute on
  # a weight would ride into whatever is computed from it.
  skip_if_not_installed("haven")
  dir <- local_haven_cache(2023)
  replace_variables_catalog(
    dir,
    data.frame(
      variable = c("_STATE", "_LLCPWT", "GENHLTH"),
      label = c("STATE FIPS CODE", "FINAL WEIGHT", "GENERAL HEALTH"),
      year = 2023L,
      stringsAsFactors = FALSE
    ),
    years = 2023
  )
  dat <- read_brfss(2023, quiet = TRUE, labels = "haven")
  expect_null(attr(dat[["_STATE"]], "label", exact = TRUE))
  expect_null(attr(dat[["_LLCPWT"]], "label", exact = TRUE))
  expect_identical(attr(dat$GENHLTH, "label", exact = TRUE), "GENERAL HEALTH")
})

test_that("a description the catalog leaves blank adds nothing", {
  skip_if_not_installed("haven")
  dir <- local_haven_cache(2023)
  replace_variables_catalog(
    dir,
    data.frame(
      variable = "GENHLTH",
      label = NA_character_,
      year = 2023L,
      stringsAsFactors = FALSE
    ),
    years = 2023
  )
  dat <- read_brfss(2023, vars = "GENHLTH", quiet = TRUE, labels = "haven")
  expect_null(attr(dat$GENHLTH, "label", exact = TRUE))
})

test_that("the other labels modes add no descriptions", {
  dir <- local_haven_cache(2023)
  replace_variables_catalog(
    dir,
    data.frame(
      variable = "GENHLTH",
      label = "GENERAL HEALTH",
      year = 2023L,
      stringsAsFactors = FALSE
    ),
    years = 2023
  )
  dat <- read_brfss(2023, vars = "GENHLTH", quiet = TRUE, labels = TRUE)
  expect_null(attr(dat$GENHLTH, "label", exact = TRUE))
})

# --- designs, and the missing-package case ----------------------------------

test_that("a design can carry labelled columns and still estimate", {
  skip_if_not_installed("haven")
  local_haven_cache(2023)
  des <- brfss_design(2023, vars = "GENHLTH", labels = "haven", quiet = TRUE)
  v <- des$variables
  expect_s3_class(v$GENHLTH, "haven_labelled")
  est <- srvyr::summarize(des, m = srvyr::survey_mean(GENHLTH, na.rm = TRUE))
  expect_equal(
    est$m,
    stats::weighted.mean(as.numeric(v$GENHLTH), v$brfss_wt, na.rm = TRUE)
  )
  # What the design is built on stays bare.
  for (col in c("brfss_wt", "brfss_psu", "brfss_strata", "_LLCPWT")) {
    expect_false(inherits(v[[col]], "haven_labelled"), label = col)
    expect_null(attr(v[[col]], "label", exact = TRUE), label = col)
  }
})

test_that("the haven mode says so when haven is not installed", {
  # A manifest-only cache: nothing can be read, so the refusal has to
  # come from the argument check, before any year is fetched.
  local_brfss_manifest(2023)
  local_mocked_bindings(has_haven = function() FALSE)
  expect_error(
    read_brfss(2023, vars = "GENHLTH", quiet = TRUE, labels = "haven"),
    class = "brfssdata_haven_required"
  )
  expect_error(
    brfss_design(2023, vars = "GENHLTH", quiet = TRUE, labels = "haven"),
    class = "brfssdata_haven_required"
  )
})
