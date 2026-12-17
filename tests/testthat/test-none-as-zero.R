# none_as_zero: code 88/888 under CDC's "None" label is an answer of
# zero on a count. The recode is opt-in, matches the label exactly, and
# must leave alone the variables where "None" is not a count of zero.

# The default fixture catalog with the rows a test needs in its place.
# The manifest is rewritten so its hashes describe the file on disk.
local_none_cache <- function(
  years,
  rows,
  add_cols = list(),
  env = parent.frame()
) {
  # The haven mode reads the variable catalog too.
  dir <- local_brfss_cache(
    years,
    catalog = TRUE,
    add_cols = add_cols,
    env = env
  )
  write_fixture_parquet(rows, file.path(dir, "brfss_labels.parquet"))
  write_fixture_manifest(dir, years)
  dir
}

label_rows <- function(
  variable,
  code = c(77L, 88L, 99L),
  label = c("Don't know/Not sure", "None", "Refused"),
  year = 2023L,
  complete = FALSE
) {
  data.frame(
    year = as.integer(year),
    variable = variable,
    code = as.integer(code),
    label = label,
    complete = complete,
    stringsAsFactors = FALSE
  )
}

test_that("none_as_zero = TRUE recodes 88 to 0 and nothing else", {
  local_brfss_cache(2023)
  raw <- read_brfss(2023, vars = "PHYSHLTH", quiet = TRUE)
  dat <- read_brfss(
    2023,
    vars = "PHYSHLTH",
    quiet = TRUE,
    none_as_zero = TRUE
  )
  expect_identical(
    dat$PHYSHLTH,
    ifelse(raw$PHYSHLTH == 88, 0, raw$PHYSHLTH)
  )
  expect_true(any(dat$PHYSHLTH == 0))
})

test_that("both entry points leave 88 in place unless asked", {
  local_brfss_cache(2023)
  dat <- read_brfss(2023, vars = "PHYSHLTH", quiet = TRUE, na = TRUE)
  des <- brfss_design(2023, vars = "PHYSHLTH", quiet = TRUE)
  expect_true(any(dat$PHYSHLTH %in% 88))
  expect_true(any(des$variables$PHYSHLTH %in% 88))
})

test_that("a design built with none_as_zero averages None as zero", {
  local_brfss_cache(2023)
  raw <- read_brfss(
    2023,
    vars = c("PHYSHLTH", "_LLCPWT"),
    quiet = TRUE,
    na = TRUE
  )
  days <- ifelse(raw$PHYSHLTH %in% 88, 0, raw$PHYSHLTH)
  ok <- !is.na(days)
  des <- brfss_design(
    2023,
    vars = "PHYSHLTH",
    quiet = TRUE,
    none_as_zero = TRUE
  )
  est <- srvyr::summarise(
    des,
    days = srvyr::survey_mean(PHYSHLTH, na.rm = TRUE)
  )
  expect_equal(est$days, stats::weighted.mean(days[ok], raw$`_LLCPWT`[ok]))
})

test_that("None labels that are not a count of zero are left alone", {
  # CDC's 2001 libraries hang one generic "NONE" format on ages as well
  # as counts. An age of 0 would be wrong where 88 is merely awkward.
  local_none_cache(
    2023,
    rbind(
      label_rows("REGSMK", label = c("UNK/REF", "NONE", "UNK/REF")),
      label_rows("PHYSHLTH")
    ),
    add_cols = list("2023" = list(REGSMK = c(15, 88, 77)))
  )
  msg <- expect_message(
    dat <- read_brfss(
      2023,
      vars = c("REGSMK", "PHYSHLTH"),
      na = TRUE,
      none_as_zero = TRUE
    ),
    class = "brfssdata_none_note"
  )
  expect_setequal(unique(dat$REGSMK), c(15, 88, NA))
  expect_false(any(dat$PHYSHLTH %in% 88))
  expect_no_match(conditionMessage(msg), "REGSMK", fixed = TRUE)
})

test_that("only codes 88 and 888 under an exact None label are recoded", {
  # ASNOSLEP codes its answers 1 to 5 as bands and None as 8; FIRSTSMK
  # carries 88 under a label that only starts like one.
  local_none_cache(
    2023,
    rbind(
      label_rows("ASNOSLEP", code = c(7L, 8L, 9L)),
      label_rows(
        "FIRSTSMK",
        label = c("Refused", "Never smoked regularly", "Refused")
      ),
      label_rows("ASACTLIM", code = c(777L, 888L, 999L))
    ),
    add_cols = list(
      "2023" = list(
        ASNOSLEP = c(1, 8),
        FIRSTSMK = c(15, 88),
        ASACTLIM = c(30, 888)
      )
    )
  )
  dat <- read_brfss(
    2023,
    vars = c("ASNOSLEP", "FIRSTSMK", "ASACTLIM"),
    quiet = TRUE,
    none_as_zero = TRUE
  )
  expect_setequal(unique(dat$ASNOSLEP), c(1, 8))
  expect_setequal(unique(dat$FIRSTSMK), c(15, 88))
  expect_setequal(unique(dat$ASACTLIM), c(30, 0))
})

test_that("missing codes clear first when CDC gives code 0 to unknown", {
  # DOCTDIAB in 1998 to 2000 labels 0 "UNK/REF" and 88 "NONE". Recoding
  # None first would hand every zero to the missing-code step.
  local_none_cache(
    1999,
    label_rows(
      "DOCTDIAB",
      code = c(0L, 77L, 88L, 99L),
      label = c("UNK/REF", "UNK/REF", "NONE", "UNK/REF"),
      year = 1999L
    ),
    add_cols = list("1999" = list(DOCTDIAB = c(0, 4, 88)))
  )
  dat <- read_brfss(
    1999,
    vars = "DOCTDIAB",
    quiet = TRUE,
    na = TRUE,
    none_as_zero = TRUE
  )
  expect_identical(dat$DOCTDIAB[1:3], c(NA, 4, 0))
})

test_that("a year whose catalog does not label the code says so", {
  # The fixture catalog labels PHYSHLTH in 2023 only, which is the real
  # catalog's shape for PHYSHLTH in 1998 and 1999: the column holds 88
  # and no label says what it means.
  local_brfss_cache(c(2022, 2023))
  w <- expect_warning(
    dat <- read_brfss(
      2022:2023,
      vars = "PHYSHLTH",
      quiet = TRUE,
      none_as_zero = TRUE
    ),
    class = "brfssdata_none_coverage_warning"
  )
  expect_match(conditionMessage(w), "PHYSHLTH (2022)", fixed = TRUE)
  expect_true(any(dat$PHYSHLTH[dat$year == 2022] == 88))
  expect_false(any(dat$PHYSHLTH[dat$year == 2023] == 88))
})

test_that("a year before the label catalog says nothing was recoded", {
  local_brfss_cache(1995)
  w <- expect_warning(
    dat <- read_brfss(
      1995,
      vars = "GENHLTH",
      quiet = TRUE,
      none_as_zero = TRUE
    ),
    class = "brfssdata_none_coverage_warning"
  )
  expect_match(conditionMessage(w), "1995", fixed = TRUE)
  expect_match(conditionMessage(w), "1998", fixed = TRUE)
})

test_that("a fully labelled request raises no coverage warning", {
  local_brfss_cache(2023)
  expect_no_warning(
    read_brfss(2023, quiet = TRUE, none_as_zero = TRUE),
    class = "brfssdata_none_coverage_warning"
  )
})

test_that("the recode is tallied in a note and on an attribute", {
  local_brfss_cache(2023)
  raw <- read_brfss(2023, vars = "PHYSHLTH", quiet = TRUE)
  n_none <- sum(raw$PHYSHLTH == 88)
  msg <- expect_message(
    dat <- read_brfss(2023, vars = "PHYSHLTH", none_as_zero = TRUE),
    class = "brfssdata_none_note"
  )
  expect_match(
    conditionMessage(msg),
    paste("PHYSHLTH", n_none),
    fixed = TRUE
  )
  tally <- attr(dat, "brfss_none_recode")
  expect_identical(tally$variable, "PHYSHLTH")
  expect_identical(tally$code, 88)
  expect_identical(tally$n, n_none)
})

test_that("quiet = TRUE drops the note and keeps the attribute", {
  local_brfss_cache(2023)
  expect_no_message(
    dat <- read_brfss(
      2023,
      vars = "PHYSHLTH",
      quiet = TRUE,
      none_as_zero = TRUE
    )
  )
  expect_identical(nrow(attr(dat, "brfss_none_recode")), 1L)
})

test_that("the missing-code note stops asking for a recode already done", {
  local_brfss_cache(2023)
  off <- expect_message(
    read_brfss(2023, vars = "PHYSHLTH", na = TRUE),
    class = "brfssdata_na_note"
  )
  expect_match(conditionMessage(off), "none_as_zero = TRUE", fixed = TRUE)
  on <- expect_message(
    suppressMessages(
      read_brfss(2023, vars = "PHYSHLTH", na = TRUE, none_as_zero = TRUE),
      classes = "brfssdata_none_note"
    ),
    class = "brfssdata_na_note"
  )
  expect_no_match(conditionMessage(on), "88/888", fixed = TRUE)
})

test_that("the missing-code note never calls a non-count None a zero", {
  local_none_cache(
    2023,
    rbind(
      label_rows("REGSMK", label = c("UNK/REF", "NONE", "UNK/REF")),
      label_rows("ASNOSLEP", code = c(7L, 8L, 9L))
    ),
    add_cols = list(
      "2023" = list(REGSMK = c(15, 88, 77), ASNOSLEP = c(1, 8, 9))
    )
  )
  msg <- expect_message(
    read_brfss(2023, vars = c("REGSMK", "ASNOSLEP"), na = TRUE),
    class = "brfssdata_na_note"
  )
  expect_no_match(conditionMessage(msg), "88/888", fixed = TRUE)
})

test_that("labels = 'haven' moves the None label onto the zero", {
  skip_if_not_installed("haven")
  local_brfss_cache(2023, catalog = TRUE)
  dat <- read_brfss(
    2023,
    vars = "PHYSHLTH",
    quiet = TRUE,
    labels = "haven",
    none_as_zero = TRUE
  )
  expect_identical(
    attr(dat$PHYSHLTH, "labels"),
    c("None" = 0, "Dont know/Not sure" = 77, "Refused" = 99)
  )
  expect_true(any(as.numeric(dat$PHYSHLTH) == 0))
})

test_that("haven labels never put two names on the zero", {
  skip_if_not_installed("haven")
  local_none_cache(
    1999,
    label_rows(
      "DOCTDIAB",
      code = c(0L, 77L, 88L, 99L),
      label = c("UNK/REF", "DK", "NONE", "REF"),
      year = 1999L
    ),
    add_cols = list("1999" = list(DOCTDIAB = c(4, 88)))
  )
  dat <- read_brfss(
    1999,
    vars = "DOCTDIAB",
    quiet = TRUE,
    labels = "haven",
    none_as_zero = TRUE
  )
  expect_identical(
    attr(dat$DOCTDIAB, "labels"),
    c("NONE" = 0, "DK" = 77, "REF" = 99)
  )
})

test_that("a recoded count stays a number under labels = TRUE", {
  # 2001 and 2002 mark these formats complete, so a subset whose only
  # answers are special codes is otherwise eligible for a factor.
  local_none_cache(
    2023,
    label_rows("ASTHCHLD", complete = TRUE),
    add_cols = list("2023" = list(ASTHCHLD = c(88, 99)))
  )
  dat <- read_brfss(
    2023,
    vars = "ASTHCHLD",
    quiet = TRUE,
    labels = TRUE,
    none_as_zero = TRUE
  )
  expect_setequal(unique(dat$ASTHCHLD), c(0, 99))
})

test_that("a harmonized concept carries the zeros", {
  # OLDGEN covers 2022 and NEWGEN 2023 in the fixture crosswalk.
  local_none_cache(
    c(2022, 2023),
    rbind(
      label_rows("OLDGEN", year = 2022L),
      label_rows("NEWGEN", year = 2023L)
    ),
    add_cols = list(
      "2022" = list(OLDGEN = c(2, 88)),
      "2023" = list(NEWGEN = c(3, 88))
    )
  )
  des <- brfss_design(
    2022:2023,
    vars = "OLDGEN",
    harmonize = "mixgen",
    quiet = TRUE,
    none_as_zero = TRUE
  )
  expect_setequal(unique(des$variables$mixgen), c(0, 2, 3))
})

test_that("none_as_zero must be TRUE or FALSE in both entry points", {
  local_brfss_cache(2023)
  expect_error(
    read_brfss(2023, none_as_zero = "yes"),
    class = "brfssdata_bad_none_as_zero_arg"
  )
  expect_error(
    brfss_design(2023, none_as_zero = NA),
    class = "brfssdata_bad_none_as_zero_arg"
  )
})
