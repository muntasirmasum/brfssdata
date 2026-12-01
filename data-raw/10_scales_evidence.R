# Build the data half of the evidence behind brfss_scales:
# data-raw/scales_evidence.csv, one row per calculated variable and
# year, with the scale factor that variable is stored under as the
# year's own file shows it.
#
# CDC stores some calculated variables as integers with implied
# decimals (a stored 2704 in _BMI5 is a BMI of 27.04), and the same
# name does not always keep the same scale: _BMI2 is stored times 10 in
# 2000 and times 100 in 2002. The documents say which, and this script
# does not take their word for it. It recomputes each variable in
# natural units from the raw inputs in the same file and compares: the
# ratio of the stored value to the recomputed one sits at 1, 10, 100,
# or 1000. CDC's rounding and truncation differ by variable and era,
# so the test is the ratio's median, which names the scale, and the
# share of rows whose stored value is within one stored unit of the
# recomputed one at that scale, which says how well the recomputation
# reproduces the column. Row-by-row equality would fail on rounding
# alone, and a percentage tolerance fails on small values: one
# occasion a month is 0.0333 a day, stored as 3.
#
# A variable with no recomputation here (the MET values, which need
# CDC's activity table) gets no row; its scale rests on the documents
# alone and scales_review.csv says so. Run from the package root after
# 02_build_parquet.R; re-run with each new survey year.

parquet_dir <- "data-raw/parquet"
out_path <- "data-raw/scales_evidence.csv"
years <- 1985:2025

con <- DBI::dbConnect(duckdb::duckdb(shared_home = FALSE))

# --- CDC's packed input codes, decoded to natural units ---------------------
# Each returns NA for don't-know, refused, metric, and out-of-range
# codes, so only rows with a usable raw answer reach the comparison.

pounds <- function(x) ifelse(x >= 50 & x <= 650, x, NA_real_)

# Feet and inches packed as FII (511 is five feet eleven).
inches <- function(x) {
  ft <- x %/% 100
  inch <- x %% 100
  ifelse(x >= 300 & x <= 711 & inch <= 11, ft * 12 + inch, NA_real_)
}

# 1xx days per week, 2xx days per month, 888 none: occasions per day.
days_per_day <- function(x) {
  out <- rep(NA_real_, length(x))
  wk <- !is.na(x) & x >= 101 & x <= 107
  mo <- !is.na(x) & x >= 201 & x <= 230
  out[wk] <- (x[wk] - 100) / 7
  out[mo] <- (x[mo] - 200) / 30
  out[!is.na(x) & x == 888] <- 0
  out
}

# 1xx per day, 2xx per week, 3xx per month, 4xx per year (through
# 2009), 555 never: times per day.
times_per_day <- function(x) {
  out <- rep(NA_real_, length(x))
  band <- function(lo, hi) !is.na(x) & x >= lo & x <= hi
  out[band(101, 199)] <- x[band(101, 199)] - 100
  out[band(201, 299)] <- (x[band(201, 299)] - 200) / 7
  out[band(301, 399)] <- (x[band(301, 399)] - 300) / 30
  out[band(401, 499)] <- (x[band(401, 499)] - 400) / 365
  out[!is.na(x) & x == 555] <- 0
  out
}

# 1xx times per week, 2xx times per month: times per week.
times_per_week <- function(x) {
  out <- rep(NA_real_, length(x))
  wk <- !is.na(x) & x >= 101 & x <= 199
  mo <- !is.na(x) & x >= 201 & x <= 299
  out[wk] <- x[wk] - 100
  out[mo] <- (x[mo] - 200) / (30 / 7)
  out[!is.na(x) & x == 888] <- 0
  out
}

drinks <- function(x) ifelse(x >= 1 & x <= 76, x, NA_real_)

first_match <- function(cols, pattern) {
  hit <- grep(pattern, cols, value = TRUE)
  if (length(hit) == 0) NA_character_ else hit[[1]]
}

# --- the recomputations -----------------------------------------------------
# Each rule names the calculated columns it covers (a regular
# expression over the year's column names), the raw inputs it needs,
# and the natural-unit value those inputs give. `inputs` is resolved
# per year, because CDC renames the raw questions too.

fv_pairs <- c(
  # 2002-2009
  FTJUDAY_ = "FRUITJUI", FRUTDAY_ = "FRUIT", GNSLDAY_ = "GREENSAL",
  POTADAY_ = "POTATOES", CRTSDAY_ = "CARROTS", VEGEDAY_ = "VEGETABL",
  # 2011-2015
  FTJUDA1_ = "FRUITJU1", FRUTDA1_ = "FRUIT1", BEANDAY_ = "FVBEANS",
  GRENDAY_ = "FVGREEN", ORNGDAY_ = "FVORANG", VEGEDA1_ = "VEGETAB1",
  # 2017 on
  FTJUDA2_ = "FRUITJU2", FRUTDA2_ = "FRUIT2", GRENDA1_ = "FVGREEN1",
  FRNCHDA_ = "FRENCHF1", POTADA1_ = "POTATOE1", VEGEDA2_ = "VEGETAB2"
)
fv_sums <- list(
  `_FRTSERV` = c("FRUITJUI", "FRUIT", "GREENSAL", "POTATOES", "CARROTS", "VEGETABL"),
  `_FRUTSUM` = c("FRUITJU1", "FRUIT1"),
  `_VEGESUM` = c("FVBEANS", "FVGREEN", "FVORANG", "VEGETAB1"),
  `_FRUTSU1` = c("FRUITJU2", "FRUIT2"),
  `_VEGESU1` = c("FVGREEN1", "FRENCHF1", "POTATOE1", "VEGETAB2")
)

plan_year <- function(cols) {
  weight <- first_match(cols, "^WEIGHT2?$")
  height <- first_match(cols, "^HEIGHT[23]?$")
  alcday <- first_match(cols, "^ALCDAY[0-9]$|^ALCOHOL$")
  avedrnk <- first_match(cols, "^AVEDRNK[0-9]?$|^NALCOCC$")
  sex <- first_match(cols, "^SEXVAR$|^SEX1$|^SEX$")
  age <- first_match(cols, "^_AGE80$|^AGE$")
  rules <- list()
  add <- function(target, inputs, natural, method = "") {
    if (target %in% cols && !anyNA(inputs) && all(inputs %in% cols)) {
      rules[[length(rules) + 1]] <<- list(
        target = target, inputs = inputs, natural = natural, method = method
      )
    }
  }
  # CDC converted pounds with 2.2 to the kilogram through 2010 and with
  # the exact factor from 2011. The two differ by a quarter of a
  # percent, several stored units at times 100, so both are tried and
  # the one that reproduces the column is kept, and named.
  kg_exact <- function(d) pounds(d[[weight]]) * 0.45359237
  kg_22 <- function(d) pounds(d[[weight]]) / 2.2
  for (t in grep("^WTKG[0-9]?$", cols, value = TRUE)) {
    add(t, weight, kg_exact, "pounds x 0.45359237")
    add(t, weight, kg_22, "pounds / 2.2")
  }
  for (t in grep("^HTM[0-9]?$", cols, value = TRUE)) {
    add(t, height, function(d) inches(d[[height]]) * 0.0254)
  }
  for (t in grep("^HTIN[0-9]$", cols, value = TRUE)) {
    add(t, height, function(d) inches(d[[height]]))
  }
  for (t in grep("^_BMI[0-9]?$", cols, value = TRUE)) {
    add(t, c(weight, height), function(d) {
      kg_exact(d) / (inches(d[[height]]) * 0.0254)^2
    }, "pounds x 0.45359237")
    add(t, c(weight, height), function(d) {
      kg_22(d) / (inches(d[[height]]) * 0.0254)^2
    }, "pounds / 2.2")
  }
  for (t in grep("^DROCC?DY[0-9]?_$", cols, value = TRUE)) {
    add(t, alcday, function(d) days_per_day(d[[alcday]]))
  }
  per_day <- function(d) days_per_day(d[[alcday]]) * drinks(d[[avedrnk]])
  for (t in grep("^_DRNKDA?Y[0-9]?$", cols, value = TRUE)) {
    add(t, c(alcday, avedrnk), per_day)
  }
  for (t in grep("^_DRNKW[EK][K0-9]$", cols, value = TRUE)) {
    add(t, c(alcday, avedrnk), function(d) per_day(d) * 7)
  }
  for (t in grep("^_DRNKMO[0-9]?$", cols, value = TRUE)) {
    add(t, c(alcday, avedrnk), function(d) per_day(d) * 30)
  }
  for (t in intersect(names(fv_pairs), cols)) {
    local({
      input <- fv_pairs[[t]]
      add(t, input, function(d) times_per_day(d[[input]]))
    })
  }
  for (t in intersect(names(fv_sums), cols)) {
    local({
      inputs <- fv_sums[[t]]
      add(t, inputs, function(d) {
        Reduce(`+`, lapply(inputs, function(i) times_per_day(d[[i]])))
      })
    })
  }
  add("PAFREQ1_", "EXEROFT1", function(d) times_per_week(d[["EXEROFT1"]]))
  add("PAFREQ2_", "EXEROFT2", function(d) times_per_week(d[["EXEROFT2"]]))
  add("STRFREQ_", "STRENGTH", function(d) times_per_week(d[["STRENGTH"]]))
  vo2 <- function(d) {
    ifelse(d[[sex]] == 1, 60 - 0.55 * d[[age]], 48 - 0.37 * d[[age]])
  }
  for (t in grep("^MAXVO2[0-9]?_$", cols, value = TRUE)) {
    add(t, c(sex, age), vo2)
  }
  for (t in grep("^FC60[0-9]?_$", cols, value = TRUE)) {
    add(t, c(sex, age), function(d) vo2(d) * 0.60 / 3.5)
  }
  add("_PACKDAY", "LCSNUMCG", function(d) {
    ifelse(d[["LCSNUMCG"]] >= 1 & d[["LCSNUMCG"]] <= 300, d[["LCSNUMCG"]] / 20, NA_real_)
  })
  rules
}

quote_ident <- function(x) paste0('"', gsub('"', '""', x, fixed = TRUE), '"')

rows <- list()
for (y in years) {
  path <- file.path(parquet_dir, sprintf("brfss_%d.parquet", y))
  cols <- DBI::dbGetQuery(
    con,
    sprintf("DESCRIBE SELECT * FROM read_parquet('%s')", path)
  )$column_name
  rules <- plan_year(cols)
  if (length(rules) == 0) {
    next
  }
  needed <- unique(unlist(lapply(rules, function(r) c(r$target, r$inputs))))
  d <- DBI::dbGetQuery(
    con,
    sprintf(
      "SELECT %s FROM read_parquet('%s')",
      paste(quote_ident(needed), collapse = ", "),
      path
    )
  )
  for (r in rules) {
    stored <- suppressWarnings(as.numeric(d[[r$target]]))
    natural <- r$natural(d)
    ok <- !is.na(stored) & !is.na(natural) & stored > 0 & natural > 0
    ratio <- stored[ok] / natural[ok]
    med <- if (length(ratio) > 0) stats::median(ratio) else NA_real_
    divisor <- if (is.na(med)) NA_real_ else 10^round(log10(med))
    rows[[length(rows) + 1]] <- data.frame(
      variable = r$target,
      year = y,
      inputs = paste(r$inputs, collapse = " "),
      method = r$method,
      n = sum(ok),
      median_ratio = signif(med, 5),
      divisor = divisor,
      share_within_1 = if (length(ratio) > 0) {
        round(mean(abs(stored[ok] - natural[ok] * divisor) <= 1 + 1e-9), 4)
      } else {
        NA_real_
      },
      stringsAsFactors = FALSE
    )
  }
}
DBI::dbDisconnect(con, shutdown = TRUE)

evidence <- do.call(rbind, rows)
# Where two recomputations were tried, keep the one that reproduces
# more of the column.
evidence <- evidence[
  order(evidence$variable, evidence$year, -evidence$share_within_1),
]
evidence <- evidence[
  !duplicated(evidence[c("variable", "year")]),
]
utils::write.csv(evidence, out_path, row.names = FALSE)
message(
  "scale evidence: ", nrow(evidence), " variable-years, ",
  length(unique(evidence$variable)), " variables -> ", out_path
)
