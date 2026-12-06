## R CMD check results

0 errors | 0 warnings | 0 notes

## Changes in this version

This is a feature update to 0.1.1 (published 2026-10-18). All changes
are additive:

* brfss_harmonize() pools one measure across CDC's variable renames and
  refuses when the definition changed between the years requested.
* labels = "haven" in read_brfss() and brfss_design() returns haven's
  labelled columns, which keep CDC's numeric codes.
* brfss_scales is a new bundled table of the implied-decimal scale and
  unit of CDC's calculated variables, reported by brfss_codebook() and
  in a new column of brfss_vars().

haven is new in Suggests and is used conditionally: its absence is
reported before anything is downloaded. Imports are unchanged.

## Test environments

* local macOS (aarch64), R 4.6.1, checked 2026-12-05: 0 errors,
  0 warnings, 0 notes; test suite 1182 passing, 0 failing, 0 skipped
* GitHub Actions: ubuntu-latest (R 4.2, release, devel, oldrel-1),
  windows-latest (release), macos-latest (release): all passing, with
  haven 2.6.0 installed
* win-builder: R-devel (2026-11-17 r90926 ucrt) and R 4.6.2 release
  (2026-10-29 ucrt): Status OK on both, CRAN incoming feasibility OK
* R-hub v2 (R-devel): linux (2026-12-04 r91029), windows (2026-11-17
  r90926 ucrt), macos (2026-12-05 r91033): Status OK on all three

## Reverse dependencies

There are no reverse dependencies.

## Notes for reviewers

* All data access is download-on-demand from GitHub release assets.
  Examples for the metadata functions run offline against catalog
  snapshots bundled in inst/extdata (they pass download = FALSE, which
  never touches the network); examples that would download survey data
  are gated behind @examplesIf interactive(); and tests mock all
  downloads. Checks therefore run fully offline.
* Downloaded data are stored under tools::R_user_dir("brfssdata",
  "cache") in line with CRAN's storage policy: nothing is downloaded
  except on an explicit user request, the location is announced the
  first time it is created and reported by brfss_cache_dir(), and the
  contents are managed by the exported brfss_cache_info() and
  brfss_cache_clear(). Downloads are verified against published sha256
  checksums, and files that fail later integrity checks are replaced
  or reported with their remedy. Nothing is written outside that
  directory and the session tempdir.
* DESCRIPTION requires duckdb (>= 1.5.5) because connections are opened
  with duckdb's shared_home = FALSE, which keeps DuckDB's own storage
  out of ~/.duckdb (the write-location policy above). That argument
  first appears in duckdb 1.5.5: verified against the duckdb-r sources,
  R/Driver.R carries it at tag v1.5.5 and not at v1.5.4.3 or any
  earlier release, so the floor is the minimum that works, not merely
  the newest version.
* No vignette chunk that touches data or the network is evaluated
  during the package build (the one evaluated chunk prints the local
  citation), so checks need no network access; the same document runs
  live on the package website, where the data are available.
