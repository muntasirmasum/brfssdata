# Build data/brfss_scales.rda from the two halves of its evidence:
# data-raw/scales_review.csv, the curated table (one row per variable
# and run of years at one scale, with CDC's own wording quoted from the
# documents listed in scales_documents.csv), and
# data-raw/scales_evidence.csv, what 10_scales_evidence.R found by
# recomputing each variable in each year's file.
#
# The divisor always comes from the files. Where CDC's document says
# something else the row keeps the quote and says so in `evidence`;
# where no CDC statement was found the row is "data only"; the MET
# values, which cannot be recomputed without CDC's activity table, are
# "CDC only". Run from the package root after 10_scales_evidence.R.

review <- utils::read.csv(
  "data-raw/scales_review.csv",
  stringsAsFactors = FALSE,
  colClasses = c(cdc_quote = "character", cdc_document = "character",
                 cdc_url = "character", note = "character")
)
evidence <- utils::read.csv("data-raw/scales_evidence.csv")

years <- strsplit(review$years, ", ", fixed = TRUE)
rows <- review[rep(seq_len(nrow(review)), lengths(years)), ]
rows$year <- as.integer(unlist(years))

# The review may not claim a scale the recomputation did not find, and
# may not skip a year the recomputation covered.
key <- function(d) paste(d$variable, d$year)
checked <- rows[rows$evidence != "CDC only", ]
found <- evidence[match(key(checked), key(evidence)), ]
stopifnot(
  !anyNA(found$divisor),
  identical(as.numeric(checked$divisor), as.numeric(found$divisor))
)
listed <- evidence[evidence$variable %in% review$variable, ]
stopifnot(all(key(listed) %in% key(rows)))
stopifnot(anyDuplicated(key(rows)) == 0L)

blank_to_na <- function(x) ifelse(nzchar(x), x, NA_character_)
brfss_scales <- tibble::tibble(
  variable = rows$variable,
  year = rows$year,
  divisor = as.numeric(rows$divisor),
  decimals = as.integer(rows$decimals),
  unit = rows$unit,
  evidence = rows$evidence,
  cdc_quote = blank_to_na(rows$cdc_quote),
  cdc_document = blank_to_na(rows$cdc_document),
  note = blank_to_na(rows$note)
)
brfss_scales <- brfss_scales[
  order(brfss_scales$variable, brfss_scales$year, method = "radix"),
]

save(brfss_scales, file = "data/brfss_scales.rda", compress = "xz")
message(
  "brfss_scales: ", nrow(brfss_scales), " variable-years, ",
  length(unique(brfss_scales$variable)), " variables"
)
