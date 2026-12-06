# Search BRFSS variables across survey years

BRFSS variable names and availability drift across years. This function
searches the variable catalog that accompanies the data releases and
reports, for each match, which years carry the variable. The catalog is
downloaded once and cached like the data itself.

The label text searched here is CDC's SAS variable label, capped at 40
characters: its wording is not the questionnaire's, and long ones are
cut off, sometimes mid-word (`PERSDOC3` reads "HAVE PERSONAL HEALTH CARE
PROVIDER?", `BPMEDS` reads "CURRENTLY TAKING BLOOD PRESSURE MEDICATI").
So a search that finds nothing is as often the vocabulary as the survey.
Search single words and synonyms rather than a phrase, and try the name
stem too: BRFSS abbreviates in names, so "doctor" lives in `PERSDOC3` as
"doc".

A search that matches nothing says so and suggests near misses:
variables whose name or label is a small edit away (a typo'd pattern),
variables matching every word of a multi-word pattern in any order, and,
when `years` is given, matches that exist only in other years.

## Usage

``` r
brfss_vars(pattern = NULL, years = NULL, download = TRUE, quiet = TRUE)
```

## Arguments

- pattern:

  Optional single regular expression matched (case-insensitively)
  against variable names and labels. Labels are CDC's 40-character SAS
  labels, so match on single words rather than questionnaire phrasing,
  and use alternation (`"smoke|cigarette"`) for synonyms. The default
  lists every variable.

- years:

  Optional integer vector restricting the search to particular survey
  years.

- download:

  If `FALSE`, only a cached catalog is used, and a missing catalog
  raises an error instead of being downloaded.

- quiet:

  If `TRUE`, suppress download progress output.

## Value

A tibble with one row per variable: `variable`, `label` (the most recent
non-missing label, since label text can drift across years), `years` (a
compact summary of the years the variable appears in, e.g.
`"2011-2013, 2020"`), and `scale` (how CDC stores a calculated variable,
from
[brfss_scales](https://muntasirmasum.github.io/brfssdata/reference/brfss_scales.md):
`"divide by 100, kg/m^2"` for `_BMI5`, each scale with its years where a
name's scale moved, restricted to `years` when that is given, and `NA`
for a variable with no entry, which is not thereby certified unscaled).
Searches that match nothing return a zero-row tibble and say so with a
`brfssdata_empty_result` message carrying the suggestions described
above.

## See also

[`brfss_codebook()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_codebook.md)
for everything known about one variable;
[brfss_scales](https://muntasirmasum.github.io/brfssdata/reference/brfss_scales.md)
for the scale table itself.

## Examples

``` r
# download = FALSE reads the cached catalog, or the snapshot bundled
# with the package, so this runs offline.
brfss_vars("smok", download = FALSE)
#> # A tibble: 96 × 4
#>    variable label                                    years     scale
#>    <chr>    <chr>                                    <chr>     <chr>
#>  1 ALLOWADS PLACEMENT OF BILLBOARD ADS ABOUT SMOKING 1998      NA   
#>  2 ATKNSMOK START SMOKING AFTER ATTK?                2002      NA   
#>  3 ATKSMOK  SMOKE MORE AFTER ATTK?                   2002      NA   
#>  4 BEGSMOKE AGE STARTED SMOKING REGULARLY            1991-1992 NA   
#>  5 BIDINOW  NOW SMOKE INDIAN CIGARETTES              2001-2003 NA   
#>  6 BIDISMK  EVER SMOKED INDIAN CIGARETTE             2001-2003 NA   
#>  7 CANCER   THINK SMOKELESS USE CAUSE MOUTH CANCER   1986      NA   
#>  8 CIGAR    EVER SMOKED A CIGAR                      1998      NA   
#>  9 CIGAR2   EVER SMOKED CIGAR                        2001-2003 NA   
#> 10 CIGARNOW CURRENTLY SMOKE CIGARS                   2001-2003 NA   
#> # ℹ 86 more rows

# Calculated variables say how CDC stores them.
brfss_vars("^_BMI", download = FALSE)
#> # A tibble: 9 × 4
#>   variable label                                   years     scale              
#>   <chr>    <chr>                                   <chr>     <chr>              
#> 1 _BMI     BODY MASS INDEX                         1987-1999 divide by 10, kg/m…
#> 2 _BMI2    Body Mass Index.                        2000-2002 2000: divide by 10…
#> 3 _BMI2CAT Body Mass Index- three levels category. 2000-2002 NA                 
#> 4 _BMI3    BODY MASS INDEX.                        2003      divide by 100, kg/…
#> 5 _BMI3CAT BODY MASS INDEX- THREE LEVELS CATEGORY. 2003      NA                 
#> 6 _BMI4    COMPUTED BODY MASS INDEX                2004-2010 divide by 100, kg/…
#> 7 _BMI4CAT COMPUTED BODY MASS INDEX CATEGORIES     2004-2010 NA                 
#> 8 _BMI5    COMPUTED BODY MASS INDEX                2011-2025 divide by 100, kg/…
#> 9 _BMI5CAT COMPUTED BODY MASS INDEX CATEGORIES     2011-2025 NA                 
```
