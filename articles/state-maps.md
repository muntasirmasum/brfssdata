# Mapping state estimates

State is the finest geography the recent BRFSS public-use files carry,
which makes a state map the natural picture of almost any estimate the
survey produces. This article draws one for fair or poor general health
in 2023, and draws it twice, once from crude prevalence and once
age-adjusted, because the two maps answer different questions and a
reader shown only one will usually take it for the other.

The estimates come from this package and `survey`. The boundaries come
from the Census Bureau through
[tigris](https://github.com/walkerke/tigris), and
[sf](https://r-spatial.github.io/sf/) and `ggplot2` draw them. None of
those three is a dependency of brfssdata, so install them to follow
along. Install [lwgeom](https://r-spatial.github.io/lwgeom/) with them,
because the `shift_geometry()` call below stops without it and
installing tigris does not bring it in.

## Estimates for every reporting area

The design is the one from the *Age-adjusted prevalence* article with
the `states` argument dropped, so every reporting area in the file stays
in. `_STATE` has to be requested by name here, because
[`brfss_design()`](https://muntasirmasum.github.io/brfssdata/reference/brfss_design.md)
adds it on its own only when `states` is used. The recodes are the ones
that article explains: a factor copy of `_AGE_G` labeled from the
standard-population table, a numeric fair-or-poor indicator, and a
factor copy of the state code, since `survey`’s standardization wants
syntactic, factor-typed grouping variables.

``` r

library(brfssdata)
library(dplyr)
library(srvyr)
library(survey)

std <- subset(brfss_std_pop_2000, set == "adult6")

des <- brfss_design(
  2023,
  vars = c("GENHLTH", "_AGE_G", "_STATE"),
  quiet = TRUE
) |>
  mutate(
    age_group = factor(`_AGE_G`, levels = 1:6, labels = std$age_group),
    fair_poor = as.numeric(GENHLTH >= 4),
    state = factor(`_STATE`)
  )

stopifnot(!is.unsorted(std$age_min))
```

Crude prevalence first, with the two inputs CDC’s reliability screen
needs: the unweighted number of respondents and the coefficient of
variation.

``` r

est_crude <- des |>
  group_by(state) |>
  summarize(
    crude = survey_mean(fair_poor, na.rm = TRUE, vartype = c("ci", "cv")),
    n_unweighted = unweighted(sum(!is.na(fair_poor)))
  )

est_crude |>
  filter(n_unweighted < 50 | crude_cv > 0.30)
#> # A tibble: 0 × 6
#> # ℹ 6 variables: state <fct>, crude <dbl>, crude_low <dbl>, crude_upp <dbl>,
#> #   crude_cv <dbl>, n_unweighted <int>
```

The screen comes back empty. A full year of interviews gives every
reporting area far more than 50 respondents on a core question. A rarer
outcome or a narrower subgroup would flag some areas, and a flagged area
belongs in the map’s no-data class, not in a color.

Age adjustment re-weights each area to the 2000 standard, one age group
at a time, which works only if every area has respondents in every age
group.
[`svystandardize()`](https://rdrr.io/pkg/survey/man/svystandardize.html)
answers an empty cell with a warning, not an error, and a warning is
easy to miss in a long script, so count the cells first.

``` r

cells <- des$variables |>
  filter(!is.na(fair_poor)) |>
  count(state, age_group)

c(cells = nrow(cells), smallest = min(cells$n))
#>    cells smallest 
#>      312       91

stopifnot(nrow(cells) == nlevels(cells$state) * 6)
```

All 312 cells are present, 52 areas by 6 age groups, and the second
number is the size of the thinnest one. The check earns its place on a
rare outcome, where a small territory can run out of young or old
respondents.

The standardization call is the six-group one from the age-adjustment
article with nothing changed but the design, and
[`svyby()`](https://rdrr.io/pkg/survey/man/svyby.html) then estimates
within each area. This is the slowest step in the article, because a
standardized design is analyzed whole for each area in turn.

``` r

std_des <- svystandardize(
  des,
  by = ~age_group,
  over = ~state,
  population = std$std_pop,
  excluding.missing = ~ fair_poor + age_group
)

est_adjusted <- svyby(
  ~fair_poor,
  ~state,
  std_des,
  svymean,
  na.rm = TRUE,
  vartype = "ci"
) |>
  as_tibble() |>
  select(
    state,
    adjusted = fair_poor,
    adjusted_low = ci_l,
    adjusted_upp = ci_u
  )
```

One table holds both sets of estimates. Both were grouped by the same
`state` factor, so that is the join key. Converting it to the FIPS
integer goes through the labels, because
[`as.integer()`](https://rdrr.io/r/base/integer.html) on a factor
returns level positions, not codes, and positions 1 to 52 would mostly
still match some state. `brfss_states` then supplies the names.

``` r

est <- est_crude |>
  left_join(est_adjusted, by = join_by(state), relationship = "one-to-one") |>
  mutate(fips = as.integer(as.character(state))) |>
  left_join(brfss_states, by = join_by(fips), relationship = "many-to-one")

est |>
  filter(is.na(name))
#> # A tibble: 0 × 14
#> # ℹ 14 variables: state <fct>, crude <dbl>, crude_low <dbl>, crude_upp <dbl>,
#> #   crude_cv <dbl>, n_unweighted <int>, adjusted <dbl>, adjusted_low <dbl>,
#> #   adjusted_upp <dbl>, fips <int>, name <chr>, abbr <chr>, region <chr>,
#> #   division <chr>
```

No unmatched areas, which is the check to run after every merge. Florida
and Utah make a second check, because the age-adjustment article
estimates both from a two-state design.

``` r

est |>
  filter(abbr %in% c("FL", "UT")) |>
  select(name, crude, adjusted)
#> # A tibble: 2 × 3
#>   name    crude adjusted
#>   <chr>   <dbl>    <dbl>
#> 1 Florida 0.191    0.177
#> 2 Utah    0.143    0.143
```

Florida comes back at 19.1 percent crude and 17.7 adjusted, Utah at 14.3
on both, the figures that article reaches. BRFSS strata nest within
state, so one design for all areas and a design filtered to two states
give the same answers.

## What adjustment moves

The gap between the two columns is the part of each estimate that age
structure explains.

``` r

est |>
  mutate(change = adjusted - crude) |>
  slice_max(abs(change), n = 6) |>
  select(name, crude, adjusted, change)
#> # A tibble: 6 × 4
#>   name           crude adjusted  change
#>   <chr>          <dbl>    <dbl>   <dbl>
#> 1 Puerto Rico    0.342    0.298 -0.0446
#> 2 West Virginia  0.265    0.242 -0.0228
#> 3 Virgin Islands 0.202    0.184 -0.0181
#> 4 Alabama        0.233    0.215 -0.0177
#> 5 Tennessee      0.234    0.217 -0.0170
#> 6 Mississippi    0.244    0.228 -0.0165

est |>
  summarize(areas = n(), lower_when_adjusted = sum(adjusted < crude))
#> # A tibble: 1 × 2
#>   areas lower_when_adjusted
#>   <int>               <int>
#> 1    52                  50
```

Adjustment lowers an estimate where adults are older than the standard
and raises it where they are younger. Most areas move down, because the
standard describes the population of 2000 and adults in 2023 are older
than that almost everywhere. The table lists the areas where age
structure accounts for the most.

## Boundaries

The Census Bureau publishes generalized state boundaries for mapping,
the cartographic boundary files, and tigris downloads them as sf
objects. The 1:20,000,000 file is the coarsest and suits a map of the
whole country. Naming the year pins the boundaries to the survey year
instead of whatever tigris currently defaults to, and setting
`tigris_use_cache` keeps the downloaded files so the next run does not
need the Census server. `shift_geometry()` moves Alaska, Hawaii, and
Puerto Rico below the contiguous states and rescales them, which makes a
compact map possible and also makes it a diagram, not a true picture of
area or distance.

``` r

library(sf)

options(tigris_use_cache = TRUE)

shapes <- tigris::states(
  cb = TRUE,
  resolution = "20m",
  year = 2023,
  progress_bar = FALSE
) |>
  tigris::shift_geometry(geoid_column = "GEOID") |>
  mutate(fips = as.integer(GEOID)) |>
  select(fips)
```

Two questions decide what the map can honestly show: which areas have a
polygon and no estimate, and which have an estimate and no polygon.

``` r

brfss_states |>
  filter(fips %in% shapes$fips, !fips %in% est$fips)
#> # A tibble: 2 × 5
#>    fips name         abbr  region    division          
#>   <int> <chr>        <chr> <chr>     <chr>             
#> 1    21 Kentucky     KY    South     East South Central
#> 2    42 Pennsylvania PA    Northeast Middle Atlantic

est |>
  filter(!fips %in% shapes$fips) |>
  select(name, crude, adjusted)
#> # A tibble: 2 × 3
#>   name           crude adjusted
#>   <chr>          <dbl>    <dbl>
#> 1 Guam           0.234    0.228
#> 2 Virgin Islands 0.202    0.184
```

Kentucky and Pennsylvania are on the map without data, since neither met
CDC’s minimum for the 2023 public file. Guam and the Virgin Islands have
estimates and no polygon, because the 1:20,000,000 file covers the fifty
states, the District of Columbia, and Puerto Rico. Their estimates are
in the table above and stay off the map, which a caption or a note
should say wherever the map is used alone.

## Two maps, one scale

The polygons go on the left of the join, so an area without an estimate
keeps its shape and gets `NA`. That is what lets Kentucky and
Pennsylvania appear as no data instead of as holes. Both panels share
one set of fixed class breaks, because a scale fitted to each panel
separately would hide the shift in level that adjustment produces. The
classes are assigned by hand and “No data” is a class of its own. A
binned `ggplot2` scale would be shorter, but its legend has no key for
missing values, and a map with two states left blank needs one.

``` r

breaks <- c(0.16, 0.18, 0.20, 0.22)

fills <- c(
  "Under 16%" = "#84b9f3",
  "16 to under 18%" = "#519ced",
  "18 to under 20%" = "#257de0",
  "20 to under 22%" = "#1b64be",
  "22% or more" = "#0e3d7e",
  "No data" = "#d9d9d9"
)

map_wide <- shapes |>
  left_join(est, by = join_by(fips), relationship = "one-to-one")

map_long <- rbind(
  mutate(map_wide, measure = "Crude", prev = crude),
  mutate(map_wide, measure = "Age-adjusted", prev = adjusted)
) |>
  mutate(
    measure = factor(measure, levels = c("Crude", "Age-adjusted")),
    prev_class = names(fills)[findInterval(prev, breaks) + 1],
    prev_class = factor(
      coalesce(prev_class, "No data"),
      levels = names(fills)
    )
  )

table(map_long$measure, map_long$prev_class)
#>               
#>                Under 16% 16 to under 18% 18 to under 20% 20 to under 22%
#>   Crude               10              11              15               6
#>   Age-adjusted        14              15              10               7
#>               
#>                22% or more No data
#>   Crude                  8       2
#>   Age-adjusted           4       2
```

That table is the map in numbers and is worth reading before the
picture. Every area sits in exactly one class, and each panel has its
two no-data areas.

``` r

library(ggplot2)

ggplot(map_long) +
  geom_sf(
    aes(fill = prev_class),
    color = "white",
    linewidth = 0.25,
    show.legend = TRUE
  ) +
  facet_wrap(vars(measure)) +
  scale_fill_manual(values = fills, drop = FALSE, name = NULL) +
  theme_void(base_size = 12) +
  theme(
    legend.position = "bottom",
    # theme_void() gives the panel titles no margin, which clips "g"
    # and "j" in "Age-adjusted".
    strip.text = element_text(margin = margin(b = 4))
  )
```

![Two maps of the United States side by side, the left showing crude and
the right age-adjusted prevalence of fair or poor general health among
adults in 2023, by state. Both use the same five blue classes, darker
for higher prevalence: under 16 percent, 16 to under 18, 18 to under 20,
20 to under 22, and 22 percent or more. Kentucky and Pennsylvania are
gray in both maps because the 2023 file has no data for them. Alaska,
Hawaii, and Puerto Rico are drawn below the contiguous states. The
darkest classes are concentrated in the South in both maps, and the
age-adjusted map is lighter
overall.](state-maps_files/figure-html/maps-1.png)

The regional gradient that the *Merging BRFSS with external data*
article estimates, lowest in the Northeast and highest in the South,
shows state by state in both panels. The adjusted panel is the lighter
of the two.

## Cautions

The two panels answer different questions. The crude map shows burden,
the share of adults in each area who report fair or poor health, and it
is the one for planning services. The adjusted map shows how the areas
would compare if all of them had the same age distribution, and it is
the one for comparing them. It is lighter as a whole because the 2000
standard is younger than today’s adults. That shift comes from the
choice of standard, so read the adjusted panel for its pattern, not its
lightness.

The adjusted figures here use six age groups. CDC’s published
age-adjusted tables use three, so an area can sit a few tenths of a
point from CDC’s figure, which is enough to change its class when it is
near a break. The *Age-adjusted prevalence* article runs both groupings
and says when each is the right one.

Class colors hide uncertainty. Each class is two percentage points wide,
and the confidence interval around a state estimate is often wider than
that.

``` r

est |>
  summarize(
    areas = n(),
    interval_crosses_a_break = sum(
      findInterval(crude_low, breaks) != findInterval(crude_upp, breaks)
    )
  )
#> # A tibble: 1 × 2
#>   areas interval_crosses_a_break
#>   <int>                    <int>
#> 1    52                       43
```

Most intervals cross at least one break, so two neighboring states in
different colors are often not distinguishable. Publish the table of
estimates and intervals with the map, not the map alone.

A choropleth weights the eye by land area, not by population. Large,
thinly populated states dominate the picture, and the District of
Columbia is too small to see at this size. Guam and the Virgin Islands
are absent, and Alaska, Hawaii, and Puerto Rico are moved and rescaled.

Coverage changes by year. Kentucky and Pennsylvania are missing from
2023, Tennessee from 2024, and California, Mississippi, Nevada, and the
Virgin Islands from 2025; *The datasets* article follows the changes.
Run the two coverage checks again whenever the year changes. State is
also where this ends. Recent public-use files carry no county, tract, or
ZIP identifier, as the *Merging BRFSS with external data* article shows,
so a finer map needs a different data source.

## Sources

U.S. Census Bureau. *Cartographic Boundary Files*, 2023, 1:20,000,000
(<https://www.census.gov/geographies/mapping-files/time-series/geo/cartographic-boundary.html>),
retrieved with the tigris package.

Klein RJ, Schoenborn CA. *Age adjustment using the 2000 projected U.S.
population.* Healthy People 2010 Statistical Notes, No. 20. Hyattsville,
Maryland: National Center for Health Statistics, 2001.
