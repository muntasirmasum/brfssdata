# Harmonize a renamed variable across survey years

CDC renames a variable when its definition or its questionnaire context
changes, so a measure followed over several years usually lives under
several names. `brfss_harmonize()` coalesces the generations of a rename
family into one analysis column and keeps the originals beside it. It
reads the rename crosswalk first (see
[`brfss_crosswalk()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_crosswalk.md))
and refuses when the crosswalk says the definition changed between
generations the data span.

To have
[`brfss_design()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_design.md)
read the generations for you, pass the same names to its `harmonize`
argument. Use this function on data already in hand, or to pool across a
break deliberately.

## Usage

``` r
brfss_harmonize(data, concepts, force = FALSE, download = TRUE, quiet = FALSE)
```

## Arguments

- data:

  A tibble from
  [`read_brfss()`](https://muntasirmasum.github.io/brfssdata/reference/read_brfss.md),
  or a design from
  [`brfss_design()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_design.md).
  It must hold every generation its years need: a generation the
  crosswalk places in one of those years but that is not a column is an
  error, since the harmonized column would be silently empty for that
  year.

- concepts:

  Character vector naming the rename families to harmonize. A family is
  named by its concept (the `concept` column of
  [`brfss_crosswalk()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_crosswalk.md))
  or by any of its member variables, matched case-insensitively, so
  `"acehurt"`, `"ACEHURT"`, and `"ACEHURT1"` all name the same family.

- force:

  Set to `TRUE` to coalesce across a rename the crosswalk marks not
  comparable or has not reviewed. A warning is still issued.

- download:

  If `FALSE`, the crosswalk is read from the cache, or from the snapshot
  bundled with the package when none is cached, and nothing is
  downloaded.

- quiet:

  If `TRUE`, suppress the summary of what was coalesced. The refusal and
  the `force = TRUE` warning signal regardless.

## Value

`data` with one added column per family, named for the concept. A tibble
comes back a tibble and a design comes back a design, with its weights,
strata, and sampling units unchanged.

## What is checked

The verdict covers the years in `data` and nothing else. A family with a
break somewhere in its history still pools when the years stay on one
side of it: the falls-injury family refuses for 2016 to 2018, where
`FALLINJ2` gives way to `FALLINJ3` and the question's definition of an
injury changed, and pools for 2018 to 2023.

Every link from the earliest generation the years need to the latest has
to be marked `comparable` in the crosswalk. That includes links into
generations the years skip, because each verdict compares a generation
only with the one immediately before it. A link marked not comparable,
or one that has not been reviewed, stops the call with a
`brfssdata_comparability_error` that names the link and quotes the
crosswalk's note on what changed.

`force = TRUE` coalesces anyway and warns
(`brfssdata_comparability_warning`). Estimates that pool those years
then mix more than one definition of the measure, which is sometimes
what a sensitivity analysis wants and never what a trend line wants.

The crosswalk judges the question, not the survey. A family can be
comparable as a measure across 2010 and 2011 while estimates across that
boundary are not, because of the weighting redesign;
[`brfss_design()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_design.md)
keeps its separate `allow_break` guard for that.

## The new column

The harmonized column takes the concept's name in lower case (`acehurt`
for `ACEHURT` and `ACEHURT1`, `drnkwk` for `_DRNKWK1` through
`_DRNKWK3`) and is added after the existing columns. It holds CDC's
numeric codes, taken row by row from whichever generation covers that
row's year. A year no generation covers, because the question was not
asked, is `NA` there, and the summary message says which years those
are.

For many families the concept's name differs from the first generation's
only by case (`acehurt` beside `ACEHURT`). R and Stata keep the two
apart. DuckDB, SQL databases, and SPSS compare names without regard to
case and will reject or rename one of them, so rename the harmonized
column, or drop the generations, before handing the data to one of
those.

Missing-type codes are not touched here. Data read with
`read_brfss(na = FALSE)`, the default, carry CDC's don't-know and
refused codes into the harmonized column exactly as the generations hold
them; read with `na = TRUE` to clear them first.
[`brfss_design()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_design.md)
clears them before it harmonizes.

Harmonize before labeling. Generations already converted to factors
(`labels = TRUE`) each carry their own level set and are refused. The
harmonized column itself is never converted; the generations' entries in
[`brfss_labels()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_labels.md)
describe its codes.

## See also

[`brfss_crosswalk()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_crosswalk.md)
for the families, their verdicts, and the notes behind them;
[`brfss_design()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_design.md)
for the `harmonize` argument.

## Examples

``` r
# Two respondents, one from each side of the ACEHURT -> ACEHURT1
# rename. download = FALSE reads the cached crosswalk, or the
# snapshot bundled with the package, so this runs offline.
dat <- data.frame(
  year = c(2012L, 2019L),
  ACEHURT = c(1, NA),
  ACEHURT1 = c(NA, 2)
)
brfss_harmonize(dat, "acehurt", download = FALSE)
#> ! Using the rename crosswalk snapshot bundled with the package (frozen at
#>   release); `brfss_download()` caches the current copy.
#> ℹ Harmonized "acehurt" from ACEHURT (2012), ACEHURT1 (2019).
#>   year ACEHURT ACEHURT1 acehurt
#> 1 2012       1       NA       1
#> 2 2019      NA        2       2

if (FALSE) { # interactive()
# On real data, name every generation the years need.
dat <- read_brfss(c(2012, 2019), vars = c("ACEHURT", "ACEHURT1"))
dat <- brfss_harmonize(dat, "acehurt")

# Or let the design find them.
des <- brfss_design(2021:2023, vars = "GENHLTH", harmonize = "drnkwk")
}
```
