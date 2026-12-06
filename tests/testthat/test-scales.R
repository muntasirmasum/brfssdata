# brfss_scales: the scale each calculated variable is stored under, per
# year, and how the codebook card reports it. Expected values below are
# the ones the recomputations in data-raw/10_scales_evidence.R found in
# the files, written out by hand.

scale_of <- function(variable, year) {
  hit <- brfss_scales[
    brfss_scales$variable == variable & brfss_scales$year == year,
  ]
  stopifnot(nrow(hit) == 1L)
  hit$divisor
}

test_that("the table carries the scale each file was found to hold", {
  expect_identical(scale_of("_BMI5", 2023L), 100)
  expect_identical(scale_of("WTKG3", 2011L), 100)
  expect_identical(scale_of("PAFREQ1_", 2023L), 1000)
  expect_identical(scale_of("_BMI", 1990L), 10)
  expect_identical(scale_of("_DRNKWK3", 2025L), 100)
})

test_that("a name that changes scale between years is recorded per year", {
  # The reason the table is keyed by year and not by name alone.
  expect_identical(scale_of("_BMI2", 2000L), 10)
  expect_identical(scale_of("_BMI2", 2001L), 10000)
  expect_identical(scale_of("_BMI2", 2002L), 100)
  expect_identical(scale_of("HTM", 2001L), 1)
  expect_identical(scale_of("HTM", 2002L), 100)
  expect_identical(scale_of("_PACKDAY", 2022L), 1)
  expect_identical(scale_of("_PACKDAY", 2024L), 100)
})

test_that("where CDC's codebook and the file disagree the file wins, on record", {
  # The 2005 codebook gives FRUTDAY_ two implied decimals; one serving a
  # day is stored as 10.
  row <- brfss_scales[
    brfss_scales$variable == "FRUTDAY_" & brfss_scales$year == 2005L,
  ]
  expect_identical(row$divisor, 10)
  expect_identical(row$evidence, "data; CDC says otherwise")
  expect_match(row$cdc_quote, "two implied decimal places")
})

test_that("every row is one variable-year with a power-of-ten divisor", {
  expect_identical(
    anyDuplicated(brfss_scales[c("variable", "year")]),
    0L
  )
  expect_true(all(brfss_scales$divisor %in% c(1, 10, 100, 1000, 10000)))
  expect_identical(brfss_scales$divisor, 10^brfss_scales$decimals)
  expect_true(all(nzchar(brfss_scales$unit)))
})

test_that("a row that cites CDC quotes it, and a data-only row does not", {
  cited <- brfss_scales$evidence != "data only"
  expect_true(all(nzchar(brfss_scales$cdc_quote[cited])))
  expect_true(all(nzchar(brfss_scales$cdc_document[cited])))
  expect_true(all(is.na(brfss_scales$cdc_quote[!cited])))
  expect_setequal(
    unique(brfss_scales$evidence),
    c("data and CDC", "data; CDC says otherwise", "data only", "CDC only")
  )
})

# --- the codebook card ------------------------------------------------------

# A variable catalog naming real scaled variables, so the card can find
# them in brfss_scales. Only the catalogs are read; no survey year is.
local_scale_catalog <- function(env = parent.frame()) {
  dir <- local_brfss_cache(2023, catalog = TRUE, env = env)
  rows <- data.frame(
    variable = c(
      "_BMI5",
      "_BMI2",
      "_BMI2",
      "_BMI2",
      "FRUTDAY_",
      "GENHLTH",
      "HTM",
      "HTM"
    ),
    label = c(
      "COMPUTED BODY MASS INDEX",
      "BODY MASS INDEX",
      "BODY MASS INDEX",
      "BODY MASS INDEX",
      "Fruit Servings per day",
      "GENERAL HEALTH",
      "HEIGHT IN METERS",
      "HEIGHT IN METERS"
    ),
    year = c(2023L, 2000L, 2001L, 2002L, 2005L, 2023L, 2001L, 2002L),
    stringsAsFactors = FALSE
  )
  write_fixture_parquet(rows, file.path(dir, "brfss_variables.parquet"))
  write_fixture_manifest(dir, 2023)
  dir
}

card_text <- function(cb) {
  paste(cli::cli_fmt(print(cb)), collapse = "\n")
}

test_that("the card says how a scaled variable is stored", {
  local_scale_catalog()
  suppressMessages(cb <- brfss_codebook("_BMI5", download = FALSE))
  # One scale across all of _BMI5's years, 2011 to 2025.
  expect_identical(unique(cb$scale[[1]]$divisor), 100)
  out <- card_text(cb)
  expect_match(out, "divide by 100")
  expect_match(out, "kg/m^2", fixed = TRUE)
})

test_that("the card lists every scale a name was stored under", {
  local_scale_catalog()
  suppressMessages(cb <- brfss_codebook("_BMI2", download = FALSE))
  expect_identical(cb$scale[[1]]$year, 2000:2002)
  out <- card_text(cb)
  expect_match(out, "2000: divide by 10\\b")
  expect_match(out, "2001: divide by 10000")
  expect_match(out, "2002: divide by 100\\b")
})

test_that("years narrows the scale rows like it narrows the labels", {
  local_scale_catalog()
  suppressMessages(
    cb <- brfss_codebook("_BMI2", years = 2001, download = FALSE)
  )
  expect_identical(cb$scale[[1]]$divisor, 10000)
})

test_that("the card says so when the years asked for hold true units", {
  local_scale_catalog()
  suppressMessages(
    cb <- brfss_codebook("HTM", years = 2001, download = FALSE)
  )
  # HTM is meters in 2001 and hundredths of a meter in 2002.
  expect_identical(cb$scale[[1]]$divisor, 1)
  out <- card_text(cb)
  expect_match(out, "Stored unscaled, in m.", fixed = TRUE)
  expect_no_match(out, "divide by")
})

test_that("an unscaled year is listed beside the scaled ones", {
  local_scale_catalog()
  suppressMessages(cb <- brfss_codebook("HTM", download = FALSE))
  expect_identical(cb$scale[[1]]$divisor, c(1, 100))
  out <- card_text(cb)
  expect_match(out, "2001: stored unscaled")
  expect_match(out, "2002: divide by 100\\b")
})

test_that("the card warns when CDC's codebook states a different scale", {
  local_scale_catalog()
  suppressMessages(cb <- brfss_codebook("FRUTDAY_", download = FALSE))
  out <- card_text(cb)
  expect_match(out, "divide by 10\\b")
  expect_match(out, "CDC's codebook")
})

test_that("a variable with no scale entry gets no scale line", {
  local_scale_catalog()
  suppressMessages(cb <- brfss_codebook("GENHLTH", download = FALSE))
  expect_identical(nrow(cb$scale[[1]]), 0L)
  expect_no_match(card_text(cb), "divide by")
})

# --- brfss_vars() -----------------------------------------------------------

test_that("brfss_vars() reports how a scaled variable is stored", {
  local_scale_catalog()
  res <- brfss_vars("_BMI5", download = FALSE)
  expect_named(res, c("variable", "label", "years", "scale"))
  expect_identical(res$scale, "divide by 100, kg/m^2")
})

test_that("a variable with no scale entry has no scale in brfss_vars()", {
  local_scale_catalog()
  res <- brfss_vars("GENHLTH", download = FALSE)
  expect_identical(res$scale, NA_character_)
})

test_that("brfss_vars() lists every scale a name was stored under", {
  local_scale_catalog()
  res <- brfss_vars("_BMI2", download = FALSE)
  expect_identical(
    res$scale,
    "2000: divide by 10; 2001: divide by 10000; 2002: divide by 100, kg/m^2"
  )
})

test_that("years narrows the scale brfss_vars() reports", {
  local_scale_catalog()
  # HTM is meters in 2001 and hundredths of a meter in 2002.
  one <- brfss_vars("HTM", years = 2001, download = FALSE)
  expect_identical(one$scale, "stored unscaled, m")
  both <- brfss_vars("HTM", download = FALSE)
  expect_identical(
    both$scale,
    "2001: stored unscaled; 2002: divide by 100, m"
  )
})

test_that("brfss_vars() lines the scales up with their variables", {
  local_scale_catalog()
  res <- brfss_vars(download = FALSE)
  expect_identical(
    res$scale[match(c("GENHLTH", "_BMI5", "FRUTDAY_"), res$variable)],
    c(NA, "divide by 100, kg/m^2", "divide by 10, servings per day")
  )
})

test_that("years the table does not cover leave the scale empty", {
  # brfss_scales starts in 1987.
  expect_identical(
    summarize_scales(c("_BMI5", "GENHLTH"), years = 1985L),
    c(NA_character_, NA_character_)
  )
})

test_that("an empty search still returns the scale column", {
  local_scale_catalog()
  suppressMessages(res <- brfss_vars("zzzzqq", download = FALSE))
  expect_identical(nrow(res), 0L)
  expect_named(res, c("variable", "label", "years", "scale"))
  expect_type(res$scale, "character")
})
