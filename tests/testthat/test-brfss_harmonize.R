# brfss_harmonize() and the harmonize argument of brfss_design():
# coalescing the generations of a rename family into one column, and
# refusing when the crosswalk says the definition changed.

# Four families over 2021-2023, one per situation the function has to
# tell apart:
#   pool   POOLA -> POOLB -> POOLC, every link comparable
#   brk    BRKA -> BRKB is not comparable, BRKB -> BRKC is
#   unrev  UNRA -> UNRB was never reviewed (comparable is NA)
#   gap    GAPA (2021) and GAPB (2023); nothing was asked in 2022
#   fruit  FRUITOLD (2022) -> FRUITVAR (2023); FRUITVAR is in the label
#          fixture, with code 9 a missing-type answer
write_harmonize_crosswalk <- function(dir) {
  fam <- function(concept, variable, year, comparable, note = "") {
    data.frame(
      concept = concept,
      variable = variable,
      year = as.integer(year),
      generation = seq_along(variable),
      status = "verified",
      comparable = comparable,
      note = note,
      stringsAsFactors = FALSE
    )
  }
  xwalk <- rbind(
    fam("pool", c("POOLA", "POOLB", "POOLC"), 2021:2023, c(NA, TRUE, TRUE)),
    fam(
      "brk",
      c("BRKA", "BRKB", "BRKC"),
      2021:2023,
      c(NA, FALSE, TRUE),
      note = c("", "The recall period changed from 30 days to 12 months.", "")
    ),
    fam(
      "unrev",
      c("UNRA", "UNRB"),
      2022:2023,
      c(NA, NA),
      note = c("", "The wording change could not be confirmed.")
    ),
    fam("gap", c("GAPA", "GAPB"), c(2021, 2023), c(NA, TRUE)),
    fam("fruit", c("FRUITOLD", "FRUITVAR"), 2022:2023, c(NA, TRUE))
  )
  write_fixture_parquet(xwalk, file.path(dir, "brfss_crosswalk.parquet"))
}

# The standard fixture cache with the crosswalk above in place of the
# two-generation default. The manifest is rewritten afterwards so it
# describes the crosswalk actually on disk.
local_harmonize_cache <- function(
  years = 2023,
  add_cols = list(),
  env = parent.frame()
) {
  dir <- local_brfss_cache(
    years,
    crosswalk = FALSE,
    add_cols = add_cols,
    env = env
  )
  write_harmonize_crosswalk(dir)
  write_fixture_manifest(dir, years)
  dir
}

# Two respondents per year, each generation holding data only in the
# year the crosswalk gives it, as a pooled read_brfss() returns them.
pool_frame <- function() {
  tibble::tibble(
    year = c(2021L, 2021L, 2022L, 2022L, 2023L, 2023L),
    POOLA = c(1, 2, NA, NA, NA, NA),
    POOLB = c(NA, NA, 3, 4, NA, NA),
    POOLC = c(NA, NA, NA, NA, 5, 6)
  )
}

test_that("generations are coalesced into a column named for the concept", {
  local_harmonize_cache()
  out <- brfss_harmonize(pool_frame(), "pool", download = FALSE, quiet = TRUE)
  expect_identical(out$pool, c(1, 2, 3, 4, 5, 6))
})

test_that("the original generation columns are kept unchanged", {
  local_harmonize_cache()
  dat <- pool_frame()
  out <- brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE)
  expect_identical(out[names(dat)], dat)
  expect_identical(names(out), c(names(dat), "pool"))
})

test_that("a concept can be named by any member variable, in any case", {
  local_harmonize_cache()
  by_concept <- brfss_harmonize(
    pool_frame(),
    "pool",
    download = FALSE,
    quiet = TRUE
  )
  by_member <- brfss_harmonize(
    pool_frame(),
    "poolb",
    download = FALSE,
    quiet = TRUE
  )
  expect_identical(by_member, by_concept)
})

# --- comparability verdicts -------------------------------------------------

# One respondent per year for the family with a break between its first
# two generations.
brk_frame <- function() {
  tibble::tibble(
    year = c(2021L, 2022L, 2023L),
    BRKA = c(1, NA, NA),
    BRKB = c(NA, 2, NA),
    BRKC = c(NA, NA, 3)
  )
}

test_that("a span crossing a not-comparable link is refused", {
  local_harmonize_cache()
  err <- expect_error(
    brfss_harmonize(brk_frame(), "brk", download = FALSE, quiet = TRUE),
    class = "brfssdata_comparability_error"
  )
  # The refusal has to say which rename broke and why, or the user
  # cannot decide which side of it to keep.
  expect_match(conditionMessage(err), "BRKA")
  expect_match(conditionMessage(err), "BRKB")
  expect_match(conditionMessage(err), "30 days to 12 months")
})

test_that("the same family pools when the years stay past the break", {
  local_harmonize_cache()
  dat <- brk_frame()
  dat <- dat[dat$year >= 2022, ]
  out <- brfss_harmonize(dat, "brk", download = FALSE, quiet = TRUE)
  expect_identical(out$brk, c(2, 3))
})

test_that("a break between two generations the years skip still refuses", {
  # 2021 and 2023 need BRKA and BRKC only, and BRKC's own verdict is
  # TRUE, but that verdict compares it with BRKB. The chain from BRKA
  # to BRKC passes through the broken BRKA -> BRKB link.
  local_harmonize_cache()
  dat <- brk_frame()
  dat <- dat[dat$year != 2022, ]
  expect_error(
    brfss_harmonize(dat, "brk", download = FALSE, quiet = TRUE),
    class = "brfssdata_comparability_error"
  )
})

test_that("force = TRUE coalesces across a break and warns", {
  local_harmonize_cache()
  expect_warning(
    out <- brfss_harmonize(
      brk_frame(),
      "brk",
      force = TRUE,
      download = FALSE,
      quiet = TRUE
    ),
    class = "brfssdata_comparability_warning"
  )
  expect_identical(out$brk, c(1, 2, 3))
})

test_that("an unreviewed link is refused and described as unreviewed", {
  local_harmonize_cache()
  dat <- tibble::tibble(
    year = c(2022L, 2023L),
    UNRA = c(1, NA),
    UNRB = c(NA, 2)
  )
  err <- expect_error(
    brfss_harmonize(dat, "unrev", download = FALSE, quiet = TRUE),
    class = "brfssdata_comparability_error"
  )
  expect_match(conditionMessage(err), "not been reviewed")
  expect_match(conditionMessage(err), "could not be confirmed")
})

test_that("force = TRUE on a fully comparable family stays silent", {
  local_harmonize_cache()
  expect_no_warning(
    brfss_harmonize(
      pool_frame(),
      "pool",
      force = TRUE,
      download = FALSE,
      quiet = TRUE
    )
  )
})

# --- data that cannot be harmonized as given --------------------------------

test_that("a generation the years need but the data lack is an error", {
  # Without POOLB the new column would be silently NA for all of 2022,
  # which reads as "nobody answered", not as "the column was not read".
  local_harmonize_cache()
  dat <- pool_frame()
  dat$POOLB <- NULL
  err <- expect_error(
    brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
  expect_match(conditionMessage(err), "POOLB")
})

test_that("an existing column named like the concept is not overwritten", {
  local_harmonize_cache()
  dat <- pool_frame()
  dat$pool <- 99
  expect_error(
    brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
})

test_that("generations already converted to factors are refused", {
  # labels = TRUE gives each generation its own level set, and filling
  # one factor from another would misassign or drop answers.
  local_harmonize_cache()
  dat <- pool_frame()
  dat$POOLB <- factor(dat$POOLB)
  err <- expect_error(
    brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
  expect_match(conditionMessage(err), "labels")
})

test_that("a row answered in two generations is an error, not a pick", {
  # The crosswalk says the generations never share a year. Data that
  # disagree are not what the crosswalk describes, and choosing the
  # earlier generation's answer would hide that.
  local_harmonize_cache()
  dat <- pool_frame()
  dat$POOLB[[1]] <- 9
  expect_error(
    brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
})

test_that("data without a year column are refused", {
  local_harmonize_cache()
  dat <- pool_frame()
  dat$year <- NULL
  expect_error(
    brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
  expect_error(
    brfss_harmonize(list(year = 2021), "pool", download = FALSE),
    class = "brfssdata_harmonize_error"
  )
})

test_that("data with no rows are refused with their own explanation", {
  local_harmonize_cache()
  err <- expect_error(
    brfss_harmonize(pool_frame()[0, ], "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
  expect_match(conditionMessage(err), "no rows")
})

# --- concepts that cannot be resolved ---------------------------------------

test_that("a name in no rename family is an error naming it", {
  local_harmonize_cache()
  err <- expect_error(
    brfss_harmonize(pool_frame(), "GENHLTH", download = FALSE, quiet = TRUE),
    class = "brfssdata_bad_concept"
  )
  expect_match(conditionMessage(err), "GENHLTH")
})

test_that("a family with no variable in the data's years is an error", {
  # unrev exists only in 2022-2023; a 2021-only frame gives it nothing
  # to coalesce, and an all-NA column would look like a result.
  local_harmonize_cache()
  dat <- tibble::tibble(year = 2021L, POOLA = 1)
  expect_error(
    brfss_harmonize(dat, "unrev", download = FALSE, quiet = TRUE),
    class = "brfssdata_bad_concept"
  )
})

test_that("concepts must be a character vector of names", {
  local_harmonize_cache()
  for (bad in list(1, character(0), NA_character_, "", NULL)) {
    expect_error(
      brfss_harmonize(pool_frame(), bad, download = FALSE, quiet = TRUE),
      class = "brfssdata_bad_harmonize_arg"
    )
  }
})

test_that("force must be TRUE or FALSE", {
  local_harmonize_cache()
  expect_error(
    brfss_harmonize(pool_frame(), "pool", force = "yes", download = FALSE),
    class = "brfssdata_bad_force_arg"
  )
})

test_that("naming one family twice harmonizes it once", {
  local_harmonize_cache()
  out <- brfss_harmonize(
    pool_frame(),
    c("pool", "POOLA"),
    download = FALSE,
    quiet = TRUE
  )
  expect_identical(names(out), c(names(pool_frame()), "pool"))
})

test_that("several concepts are harmonized in one call", {
  local_harmonize_cache()
  dat <- pool_frame()
  dat$GAPA <- c(7, 8, NA, NA, NA, NA)
  dat$GAPB <- c(NA, NA, NA, NA, 1, 2)
  out <- brfss_harmonize(
    dat,
    c("pool", "gap"),
    download = FALSE,
    quiet = TRUE
  )
  expect_identical(out$pool, c(1, 2, 3, 4, 5, 6))
  # Nothing was asked in 2022, so the concept is missing there.
  expect_identical(out$gap, c(7, 8, NA, NA, 1, 2))
})

# --- the summary of what was coalesced --------------------------------------

test_that("the summary names each generation and the years it supplied", {
  local_harmonize_cache()
  msg <- expect_message(
    brfss_harmonize(pool_frame(), "pool", download = FALSE),
    class = "brfssdata_harmonize_note"
  )
  expect_match(conditionMessage(msg), "POOLA (2021)", fixed = TRUE)
  expect_match(conditionMessage(msg), "POOLC (2023)", fixed = TRUE)
})

test_that("the summary reports the data's years, not the family's span", {
  # POOLC is the only generation a 2023 frame uses; naming POOLA and
  # POOLB would claim years the result does not contain.
  local_harmonize_cache()
  dat <- pool_frame()
  dat <- dat[dat$year == 2023, ]
  msg <- expect_message(
    brfss_harmonize(dat, "pool", download = FALSE),
    class = "brfssdata_harmonize_note"
  )
  expect_match(conditionMessage(msg), "POOLC")
  expect_no_match(conditionMessage(msg), "POOLA")
})

test_that("years no generation covers are named in the summary", {
  local_harmonize_cache()
  dat <- tibble::tibble(
    year = 2021:2023,
    GAPA = c(1, NA, NA),
    GAPB = c(NA, NA, 2)
  )
  msg <- expect_message(
    out <- brfss_harmonize(dat, "gap", download = FALSE),
    class = "brfssdata_harmonize_note"
  )
  expect_identical(out$gap, c(1, NA, 2))
  expect_match(conditionMessage(msg), "2022")
})

test_that("quiet = TRUE suppresses the summary", {
  local_harmonize_cache()
  expect_no_message(
    brfss_harmonize(pool_frame(), "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_note"
  )
})

# --- survey designs ---------------------------------------------------------

# Three fixture years, each carrying the one generation the crosswalk
# gives it. add_cols recycles the two values over the year's 30 rows.
local_pool_years <- function(env = parent.frame()) {
  local_harmonize_cache(
    2021:2023,
    add_cols = list(
      "2021" = list(POOLA = c(1, 2)),
      "2022" = list(POOLB = c(3, 4)),
      "2023" = list(POOLC = c(5, 6))
    ),
    env = env
  )
}

test_that("a design built earlier can be harmonized afterwards", {
  local_pool_years()
  suppressMessages(
    des <- brfss_design(
      2021:2023,
      vars = c("POOLA", "POOLB", "POOLC"),
      na = FALSE,
      quiet = TRUE
    )
  )
  out <- brfss_harmonize(des, "pool", download = FALSE, quiet = TRUE)
  expect_s3_class(out, "tbl_svy")
  v <- out$variables
  expect_setequal(v$pool[v$year == 2021], c(1, 2))
  expect_setequal(v$pool[v$year == 2022], c(3, 4))
  expect_setequal(v$pool[v$year == 2023], c(5, 6))
  # The design itself is untouched: same rows, same weights.
  expect_identical(v$brfss_wt, des$variables$brfss_wt)
  expect_identical(stats::weights(out), stats::weights(des))
})

# --- brfss_design(harmonize = ) ---------------------------------------------

test_that("the design reads a family's generations without being told", {
  local_pool_years()
  des <- brfss_design(
    2021:2023,
    vars = "GENHLTH",
    harmonize = "pool",
    na = FALSE,
    quiet = TRUE
  )
  v <- des$variables
  expect_setequal(v$pool[v$year == 2021], c(1, 2))
  expect_setequal(v$pool[v$year == 2022], c(3, 4))
  expect_setequal(v$pool[v$year == 2023], c(5, 6))
  # The generations ride along, so the coalesce stays checkable.
  expect_true(all(c("POOLA", "POOLB", "POOLC") %in% names(v)))
  expect_identical(v$pool[v$year == 2022], v$POOLB[v$year == 2022])
})

test_that("the harmonized column can be estimated like any other", {
  local_pool_years()
  des <- brfss_design(
    2021:2023,
    vars = "GENHLTH",
    harmonize = "pool",
    na = FALSE,
    quiet = TRUE
  )
  est <- srvyr::summarize(des, m = srvyr::survey_mean(pool))
  v <- des$variables
  expect_equal(est$m, stats::weighted.mean(v$pool, v$brfss_wt))
})

test_that("a full-width design can be harmonized too", {
  local_pool_years()
  des <- brfss_design(2021:2023, harmonize = "pool", na = FALSE, quiet = TRUE)
  expect_setequal(des$variables$pool, 1:6)
})

test_that("the design refuses a broken span before reading any year", {
  # A manifest-only cache: the years are published but not on disk, and
  # the fixture guard turns any download attempt into a plain error. The
  # classed refusal can only come from a check that runs first.
  dir <- local_brfss_manifest(2021:2023)
  write_harmonize_crosswalk(dir)
  err <- expect_error(
    brfss_design(2021:2023, vars = "GENHLTH", harmonize = "brk", quiet = TRUE),
    class = "brfssdata_comparability_error"
  )
  # brfss_design() has no force argument, so the way to pool anyway has
  # to be named.
  expect_match(conditionMessage(err), "brfss_harmonize")
})

test_that("harmonize in the design must be a character vector", {
  local_brfss_manifest(2023)
  expect_error(
    brfss_design(2023, harmonize = 1, quiet = TRUE),
    class = "brfssdata_bad_harmonize_arg"
  )
})

# FRUITVAR is catalogued for 2023 with code 9 as a missing-type answer;
# its 2022 predecessor FRUITOLD is not catalogued at all.
local_fruit_years <- function(env = parent.frame()) {
  local_harmonize_cache(
    2022:2023,
    add_cols = list(
      "2022" = list(FRUITOLD = c(1, 2)),
      "2023" = list(FRUITVAR = c(1, 9))
    ),
    env = env
  )
}

test_that("missing codes are cleared before the generations are coalesced", {
  # The catalog knows FRUITVAR, not the concept. Coalescing first would
  # copy FRUITVAR's 9s into a column the missing-code step never visits.
  local_fruit_years()
  suppressMessages(
    des <- brfss_design(
      2022:2023,
      vars = "GENHLTH",
      harmonize = "fruit",
      quiet = TRUE
    )
  )
  v <- des$variables
  fruit_2023 <- v$fruit[v$year == 2023]
  expect_identical(sum(is.na(fruit_2023)), 15L)
  expect_setequal(fruit_2023[!is.na(fruit_2023)], 1)
  expect_setequal(v$fruit[v$year == 2022], c(1, 2))
})

test_that("labels convert the generations and leave the concept numeric", {
  # Coalescing after the label step would meet a factor and refuse.
  local_fruit_years()
  suppressMessages(
    des <- brfss_design(
      2022:2023,
      vars = "GENHLTH",
      harmonize = "fruit",
      labels = TRUE,
      quiet = TRUE
    )
  )
  v <- des$variables
  expect_s3_class(v$FRUITVAR, "factor")
  expect_type(v$fruit, "double")
  expect_setequal(v$fruit[!is.na(v$fruit)], c(1, 2))
})

test_that("the design's harmonize summary follows quiet", {
  local_pool_years()
  expect_no_message(
    brfss_design(
      2021:2023,
      vars = "GENHLTH",
      harmonize = "pool",
      na = FALSE,
      quiet = TRUE
    ),
    class = "brfssdata_harmonize_note"
  )
  suppressMessages(
    expect_message(
      brfss_design(
        2021:2023,
        vars = "GENHLTH",
        harmonize = "pool",
        na = FALSE
      ),
      class = "brfssdata_harmonize_note"
    )
  )
})

# --- the read path's rename note --------------------------------------------

test_that("harmonizing through the design raises no rename note", {
  # Each generation is empty in the years its siblings cover, which is
  # the rename trap's signature, but every sibling is in the request.
  local_pool_years()
  expect_no_message(
    brfss_design(
      2021:2023,
      vars = "GENHLTH",
      harmonize = "pool",
      na = FALSE,
      quiet = TRUE
    ),
    class = "brfssdata_rename_note"
  )
})

test_that("reading every generation of a family raises no rename note", {
  local_pool_years()
  expect_no_message(
    read_brfss(2021:2023, vars = c("POOLA", "POOLB", "POOLC"), quiet = TRUE),
    class = "brfssdata_rename_note"
  )
})

test_that("the rename note names only the sibling that was left out", {
  # POOLB is the generation the request forgot; POOLA and POOLC are in
  # hand, so pointing at them would send the reader in a circle.
  local_pool_years()
  msg <- expect_message(
    read_brfss(2021:2023, vars = c("POOLA", "POOLC"), quiet = TRUE),
    class = "brfssdata_rename_note"
  )
  expect_match(conditionMessage(msg), "POOLB (covers 2022)", fixed = TRUE)
  expect_no_match(conditionMessage(msg), "POOLA (covers", fixed = TRUE)
  expect_no_match(conditionMessage(msg), "POOLC (covers", fixed = TRUE)
})

test_that("a generation already in vars under another spelling is read once", {
  # vars is matched case-insensitively, so "poola" and the family's
  # POOLA are one column. Requesting both spellings must not ask the
  # file for it twice.
  local_pool_years()
  suppressMessages(
    des <- brfss_design(
      2021:2023,
      vars = c("GENHLTH", "poola"),
      harmonize = "pool",
      na = FALSE,
      quiet = TRUE
    )
  )
  expect_identical(sum(toupper(names(des$variables)) == "POOLA"), 1L)
  expect_setequal(des$variables$pool, 1:6)
})

test_that("generations stored as different types are refused", {
  # Filling a numeric column from a text one would turn every code into
  # a string without a word, and the result would still print.
  local_harmonize_cache()
  dat <- pool_frame()
  dat$POOLB <- as.character(dat$POOLB)
  expect_error(
    brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE),
    class = "brfssdata_harmonize_error"
  )
})

test_that("labelled generations are harmonized on their codes", {
  # read_brfss(labels = "haven") keeps the codes, so unlike factors the
  # generations can still be coalesced. Each carries its own label set,
  # which no single column could hold, so the result is plain codes.
  skip_if_not_installed("haven")
  local_harmonize_cache()
  dat <- pool_frame()
  dat$POOLA <- haven::labelled(dat$POOLA, c(Yes = 1, No = 2))
  dat$POOLB <- haven::labelled(dat$POOLB, c(Often = 3, Never = 4))
  out <- brfss_harmonize(dat, "pool", download = FALSE, quiet = TRUE)
  expect_identical(out$pool, c(1, 2, 3, 4, 5, 6))
  expect_identical(out$POOLA, dat$POOLA)
})
