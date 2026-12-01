# Codebook card: everything the catalogs know about a variable

One row per requested variable, joining the three metadata catalogs: the
variable catalog (label wording and year availability), the value-label
catalog (codes and their meanings, with the missing-type codes flagged),
and the rename crosswalk (the variable's concept family, if it belongs
to one). It answers "what is this variable" in one call; use
[`brfss_vars()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_vars.md)
to *find* variables first.

Printing renders a card per variable, capped at 10 cards by default;
`print(x, n = Inf)` renders every card. The returned object is still a
regular tibble; the `values` and `missing_codes` columns are
list-columns of tibbles, `related` a list-column of sibling variable
names.

## Usage

``` r
brfss_codebook(vars, years = NULL, download = TRUE, quiet = TRUE)
```

## Arguments

- vars:

  Character vector of variable names, matched case-insensitively by
  exact name (required; to browse the whole catalog use
  [`brfss_vars()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_vars.md)).

- years:

  Optional integer vector: restrict the value-label and availability
  detail to those years.

- download:

  If `FALSE`, only a cached catalog is used, and a missing catalog
  raises an error instead of being downloaded.

- quiet:

  If `TRUE`, suppress download progress output.

## Value

A tibble of class `brfss_codebook` with columns `variable`, `label`
(most recent wording), `years` (compact range string), `values`
(list-column: `year`, `code`, `label`, `complete`, `missing` per row),
`missing_codes` (list-column, the `missing` subset), `scale`
(list-column: the variable's rows of
[brfss_scales](https://muntasirmasum.github.io/brfssdata/reference/brfss_scales.md),
empty for a variable with no entry), `concept`, and `related`
(list-column of sibling generations from the crosswalk).

## Details

The card documents codes and labels, and for the calculated variables
CDC stores with implied decimals it says what to divide by, year by
year, from
[brfss_scales](https://muntasirmasum.github.io/brfssdata/reference/brfss_scales.md)
(a stored 2704 in `_BMI5` is a BMI of 27.04, and `_BMI2` was stored at
three different scales in three years). It carries no valid range, so a
range format lists its special codes without the ordinary values around
them, and a variable with no entry in
[brfss_scales](https://muntasirmasum.github.io/brfssdata/reference/brfss_scales.md)
is not thereby certified unscaled. Read magnitudes against CDC's
codebook for the year, whose address is
`brfss_year_info()$codebook_url`.

It documents codes that exist, too. A column also carries blanks, from
skip patterns and partial interviews, which reach R as `NA` with no code
of their own; the card says so but cannot count them, since that is a
property of the year's file rather than of the catalogs.

## See also

[`brfss_vars()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_vars.md),
[`brfss_labels()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_labels.md),
[`brfss_missing_codes()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_missing_codes.md),
[`brfss_crosswalk()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_crosswalk.md),
[brfss_scales](https://muntasirmasum.github.io/brfssdata/reference/brfss_scales.md).

## Examples

``` r
brfss_codebook("GENHLTH", years = 2023, download = FALSE)
#> ── GENHLTH ─────────────────────────────────────────────────────────────────────
#> GENERAL HEALTH
#> Years: 2023
#> Values (2023):
#>   1: Excellent
#>   2: Very good
#>   3: Good
#>   4: Fair
#>   5: Poor
#>   7: Dont know/Not Sure [missing-type]
#>   9: Refused [missing-type]
#> Blank: not every respondent is asked every question (skip patterns, partial
#> interviews), and those answers carry no code. They arrive as `NA`, this card
#> cannot count them, and they are why `mean()` returns `NA` without `na.rm =
#> TRUE`.
#> 
```
