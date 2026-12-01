# How CDC stores its calculated variables: implied decimals by year

CDC stores some calculated variables as whole numbers with implied
decimals: a stored 2704 in `_BMI5` is a body mass index of 27.04.
Nothing in the files says so, and the scale is not a property of the
name. `_BMI2` is stored times 10 in 2000, times 10,000 in 2001, and
times 100 in 2002. `HTM` and `WTKG` hold true meters and kilograms in
2001 and hundredths from 2002. `_PACKDAY` holds true packs in 2022 and
hundredths in 2024. This table gives the divisor for each variable and
year, the unit the result is in, and the evidence behind it.

## Usage

``` r
brfss_scales
```

## Format

A tibble with 284 rows and 9 columns:

- variable:

  CDC variable name.

- year:

  Survey year.

- divisor:

  What to divide the stored value by: 1, 10, 100, 1000, or 10000.

- decimals:

  The same fact as a count of implied decimals.

- unit:

  Unit of the value after dividing.

- evidence:

  How the divisor is supported; see Details.

- cdc_quote:

  CDC's wording, verbatim apart from collapsed white space; `NA` when
  none was found.

- cdc_document:

  The CDC document the quote is from.

- note:

  Anything a reader should know about the row; mostly `NA`.

## Source

The data evidence is computed by `data-raw/10_scales_evidence.R` in the
package repository, over the hosted survey years. CDC's wording from the
BRFSS codebooks and "Calculated Variables in Data Files" documents for
1998 to 2024, <https://www.cdc.gov/brfss/annual_data/annual_data.htm>,
retrieved through the Internet Archive.

## Details

The package never rescales anything:
[`read_brfss()`](https://muntasirmasum.github.io/brfssdata/reference/read_brfss.md)
returns the file as CDC published it. Divide yourself, after removing
the special codes (see Details).

Every divisor was found in the data. Each variable was recomputed in
natural units from the raw answers in the same year's file (reported
weight and height for body mass index, drinking days and drinks per
occasion for weekly drinks) and compared with the stored column, whose
ratio to the recomputed value sits at 1, 10, 100, 1000, or 10,000. CDC's
own statement, from that variable's codebook entry or from the SAS code
in a calculated-variables document, is quoted beside it. `evidence` says
how the two relate:

- `"data and CDC"`: recomputed, and CDC's document states the same
  scale.

- `"data; CDC says otherwise"`: recomputed, and CDC's document states a
  different scale. The divisor follows the file. CDC's 2005 codebook
  gives the 2002 to 2009 fruit and vegetable servings two implied
  decimals, and one serving a day is stored as 10.

- `"data only"`: recomputed, with no CDC statement found. CDC's site
  carries no documents for some early years.

- `"CDC only"`: the activity MET values, which cannot be recomputed
  without CDC's activity table.

The quoted document is one from the run of years the variable kept that
scale, not necessarily the row's own year.

A variable with no row here is not thereby certified unscaled. The table
covers the calculated variables found to carry implied decimals in at
least one year, in every year they exist, and it gives no valid ranges.
CDC's special codes sit above the valid range in stored units and have
to go before any division. `na = TRUE` clears the ones the label catalog
knows, such as 99900 in `_DRNKWK2`, and cannot clear the ones it does
not, such as 99900 in `MAXVO21_` and 99000 in `PAFREQ1_`.

## See also

[`brfss_codebook()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_codebook.md),
which reports the scale on each variable's card.

## Examples

``` r
# Every scale the name _BMI2 was stored under
brfss_scales[
  brfss_scales$variable == "_BMI2",
  c("year", "divisor", "unit", "evidence")
]
#> # A tibble: 3 × 4
#>    year divisor unit   evidence    
#>   <int>   <dbl> <chr>  <chr>       
#> 1  2000      10 kg/m^2 data and CDC
#> 2  2001   10000 kg/m^2 data and CDC
#> 3  2002     100 kg/m^2 data and CDC
```
