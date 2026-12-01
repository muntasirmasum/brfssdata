#' Harmonize a renamed variable across survey years
#'
#' @description
#' CDC renames a variable when its definition or its questionnaire
#' context changes, so a measure followed over several years usually
#' lives under several names. `brfss_harmonize()` coalesces the
#' generations of a rename family into one analysis column and keeps
#' the originals beside it. It reads the rename crosswalk first (see
#' [brfss_crosswalk()]) and refuses when the crosswalk says the
#' definition changed between generations the data span.
#'
#' To have [brfss_design()] read the generations for you, pass the same
#' names to its `harmonize` argument. Use this function on data already
#' in hand, or to pool across a break deliberately.
#'
#' @section What is checked:
#' The verdict covers the years in `data` and nothing else. A family
#' with a break somewhere in its history still pools when the years
#' stay on one side of it: the falls-injury family refuses for 2016 to
#' 2018, where `FALLINJ2` gives way to `FALLINJ3` and the question's
#' definition of an injury changed, and pools for 2018 to 2023.
#'
#' Every link from the earliest generation the years need to the latest
#' has to be marked `comparable` in the crosswalk. That includes links
#' into generations the years skip, because each verdict compares a
#' generation only with the one immediately before it. A link marked
#' not comparable, or one that has not been reviewed, stops the call
#' with a `brfssdata_comparability_error` that names the link and quotes
#' the crosswalk's note on what changed.
#'
#' `force = TRUE` coalesces anyway and warns
#' (`brfssdata_comparability_warning`). Estimates that pool those years
#' then mix more than one definition of the measure, which is sometimes
#' what a sensitivity analysis wants and never what a trend line wants.
#'
#' The crosswalk judges the question, not the survey. A family can be
#' comparable as a measure across 2010 and 2011 while estimates across
#' that boundary are not, because of the weighting redesign;
#' [brfss_design()] keeps its separate `allow_break` guard for that.
#'
#' @section The new column:
#' The harmonized column takes the concept's name in lower case
#' (`acehurt` for `ACEHURT` and `ACEHURT1`, `drnkwk` for `_DRNKWK1`
#' through `_DRNKWK3`) and is added after the existing columns. It holds
#' CDC's numeric codes, taken row by row from whichever generation
#' covers that row's year. A year no generation covers, because the
#' question was not asked, is `NA` there, and the summary message says
#' which years those are.
#'
#' For many families the concept's name differs from the first
#' generation's only by case (`acehurt` beside `ACEHURT`). R and Stata
#' keep the two apart. DuckDB, SQL databases, and SPSS compare names
#' without regard to case and will reject or rename one of them, so
#' rename the harmonized column, or drop the generations, before
#' handing the data to one of those.
#'
#' Missing-type codes are not touched here. Data read with
#' `read_brfss(na = FALSE)`, the default, carry CDC's don't-know and
#' refused codes into the harmonized column exactly as the generations
#' hold them; read with `na = TRUE` to clear them first.
#' [brfss_design()] clears them before it harmonizes.
#'
#' Harmonize before labeling. Generations already converted to factors
#' (`labels = TRUE`) each carry their own level set and are refused.
#' Generations read with `labels = "haven"` still hold their codes and
#' are coalesced on them. Either way the harmonized column itself is
#' never labelled; the generations' entries in [brfss_labels()]
#' describe its codes.
#'
#' @param data A tibble from [read_brfss()], or a design from
#'   [brfss_design()]. It must hold every generation its years need: a
#'   generation the crosswalk places in one of those years but that is
#'   not a column is an error, since the harmonized column would be
#'   silently empty for that year.
#' @param concepts Character vector naming the rename families to
#'   harmonize. A family is named by its concept (the `concept` column
#'   of [brfss_crosswalk()]) or by any of its member variables, matched
#'   case-insensitively, so `"acehurt"`, `"ACEHURT"`, and `"ACEHURT1"`
#'   all name the same family.
#' @param force Set to `TRUE` to coalesce across a rename the crosswalk
#'   marks not comparable or has not reviewed. A warning is still
#'   issued.
#' @param download If `FALSE`, the crosswalk is read from the cache, or
#'   from the snapshot bundled with the package when none is cached,
#'   and nothing is downloaded.
#' @param quiet If `TRUE`, suppress the summary of what was coalesced.
#'   The refusal and the `force = TRUE` warning signal regardless.
#'
#' @return `data` with one added column per family, named for the
#'   concept. A tibble comes back a tibble and a design comes back a
#'   design, with its weights, strata, and sampling units unchanged.
#'
#' @examples
#' # Two respondents, one from each side of the ACEHURT -> ACEHURT1
#' # rename. download = FALSE reads the cached crosswalk, or the
#' # snapshot bundled with the package, so this runs offline.
#' dat <- data.frame(
#'   year = c(2012L, 2019L),
#'   ACEHURT = c(1, NA),
#'   ACEHURT1 = c(NA, 2)
#' )
#' brfss_harmonize(dat, "acehurt", download = FALSE)
#'
#' @examplesIf interactive()
#' # On real data, name every generation the years need.
#' dat <- read_brfss(c(2012, 2019), vars = c("ACEHURT", "ACEHURT1"))
#' dat <- brfss_harmonize(dat, "acehurt")
#'
#' # Or let the design find them.
#' des <- brfss_design(2021:2023, vars = "GENHLTH", harmonize = "drnkwk")
#' @seealso [brfss_crosswalk()] for the families, their verdicts, and
#'   the notes behind them; [brfss_design()] for the `harmonize`
#'   argument.
#' @export
brfss_harmonize <- function(
  data,
  concepts,
  force = FALSE,
  download = TRUE,
  quiet = FALSE
) {
  force <- check_bool_arg(force, "force")
  download <- check_bool_arg(download, "download")
  quiet <- check_bool_arg(quiet, "quiet")
  concepts <- check_harmonize_arg(concepts, "concepts")
  # A survey design keeps its respondent rows in `variables`; adding a
  # column there is all srvyr::mutate() does, and it leaves the weights,
  # strata, and PSUs alone.
  is_design <- inherits(data, "survey.design")
  frame <- if (is_design) data$variables else data
  if (!is.data.frame(frame) || !"year" %in% names(frame)) {
    cli::cli_abort(
      c(
        "{.arg data} must be a data frame with a {.field year} column,
         as {.fun read_brfss} returns, or a design from
         {.fun brfss_design}.",
        "x" = "Got {.obj_type_friendly {data}}."
      ),
      class = "brfssdata_harmonize_error"
    )
  }
  years <- sort(unique(frame$year[!is.na(frame$year)]))
  if (length(years) == 0) {
    cli::cli_abort(
      "{.arg data} has no rows, so there is nothing to harmonize.",
      class = "brfssdata_harmonize_error"
    )
  }
  xwalk <- crosswalk_catalog(download = download, quiet = TRUE)
  plan <- harmonize_plan(concepts, years, xwalk, force = force)
  frame <- harmonize_frame(frame, plan)
  note_harmonized(plan, quiet)
  if (is_design) {
    data$variables <- frame
    return(data)
  }
  frame
}

# Shared by `concepts` here and `harmonize` in brfss_design().
check_harmonize_arg <- function(x, arg, call = rlang::caller_env()) {
  if (!is.character(x) || length(x) == 0 || anyNA(x) || !all(nzchar(x))) {
    cli::cli_abort(
      c(
        "{.arg {arg}} must be a character vector naming rename families,
         by concept or by any member variable.",
        "x" = "Got {.obj_type_friendly {x}}.",
        "i" = "{.fun brfss_crosswalk} lists the families."
      ),
      class = "brfssdata_bad_harmonize_arg",
      call = call
    )
  }
  x
}

# Which generations of each requested family the given years need, and
# whether the crosswalk lets them be pooled. A family is named by its
# concept id or by any member variable, matched case-insensitively like
# `vars` everywhere else.
#
# The verdict is judged over the years in hand, not over the family's
# whole history: more than half of the families carry a break somewhere,
# and a request that stays on one side of it is sound. Every link from
# the earliest generation the years need to the latest has to be TRUE,
# including links into generations the years skip, because `comparable`
# only ever compares a generation with the one immediately before it.
harmonize_plan <- function(
  concepts,
  years,
  xwalk,
  force = FALSE,
  in_design = FALSE,
  call = rlang::caller_env()
) {
  known <- toupper(concepts) %in% toupper(c(xwalk$concept, xwalk$variable))
  if (!all(known)) {
    unknown <- concepts[!known]
    cli::cli_abort(
      c(
        "{.val {unknown}} {cli::qty(unknown)}{?names/name} no rename
         family.",
        "i" = "Most variables were never renamed and need no
               harmonizing; {.fun brfss_crosswalk} lists the families
               that exist."
      ),
      class = "brfssdata_bad_concept",
      call = call
    )
  }
  ids <- unique(vapply(
    concepts,
    function(name) {
      hit <- toupper(xwalk$concept) == toupper(name) |
        toupper(xwalk$variable) == toupper(name)
      xwalk$concept[hit][[1]]
    },
    character(1)
  ))

  plan <- lapply(ids, function(concept) {
    fam <- xwalk[xwalk$concept == concept, , drop = FALSE]
    gens <- fam[!duplicated(fam$variable), , drop = FALSE]
    gens <- gens[order(gens$generation), , drop = FALSE]
    gens$years <- vapply(
      gens$variable,
      function(v) summarize_years(fam$year[fam$variable == v]),
      character(1)
    )
    used <- gens[gens$variable %in% fam$variable[fam$year %in% years], ]
    if (nrow(used) == 0) {
      covers <- sprintf("%s (%s)", gens$variable, gens$years)
      cli::cli_abort(
        c(
          "Concept {.val {concept}} has no variable in
           {summarize_years(years)}.",
          "i" = "Its generations cover {covers}."
        ),
        class = "brfssdata_bad_concept",
        call = call
      )
    }
    chain <- gens[
      gens$generation > min(used$generation) &
        gens$generation <= max(used$generation),
      ,
      drop = FALSE
    ]
    broken <- chain[!chain$comparable %in% TRUE, , drop = FALSE]
    in_years <- fam[fam$year %in% years, , drop = FALSE]
    list(
      concept = concept,
      vars = used$variable,
      # What the summary reports: the years each generation supplies in
      # this request, and the requested years none of them covers.
      supplied = vapply(
        used$variable,
        function(v) summarize_years(in_years$year[in_years$variable == v]),
        character(1)
      ),
      uncovered = setdiff(years, in_years$year),
      breaks = sprintf(
        "%s (%s) -> %s (%s): %s%s",
        gens$variable[match(broken$generation - 1L, gens$generation)],
        gens$years[match(broken$generation - 1L, gens$generation)],
        broken$variable,
        broken$years,
        ifelse(
          is.na(broken$comparable),
          "comparability has not been reviewed.",
          "the crosswalk marks the definition as changed."
        ),
        ifelse(nzchar(broken$note), paste0(" ", broken$note), "")
      )
    )
  })

  has_break <- vapply(plan, function(p) length(p$breaks) > 0, logical(1))
  if (any(has_break)) {
    broken_concepts <- vapply(plan[has_break], `[[`, character(1), "concept")
    bullets <- escape_cli_braces(unlist(lapply(plan, `[[`, "breaks")))
    if (!force) {
      # brfss_design() has no force of its own: pooling definitions the
      # crosswalk calls different should be a separate, visible step,
      # so its refusal names that step and the columns it needs.
      remedy <- if (in_design) {
        wanted <- paste0(
          '"',
          unlist(lapply(plan[has_break], `[[`, "vars")),
          '"',
          collapse = ", "
        )
        c(
          "i" = "Keep the years on one side of each break.",
          "i" = "To pool anyway, build the design with
                 {.code vars = c({wanted})} in place of
                 {.arg harmonize}, then call
                 {.code brfss_harmonize(design, ..., force = TRUE)}."
        )
      } else {
        c(
          "i" = "Keep the years on one side of each break, or set
                 {.code force = TRUE} to coalesce anyway."
        )
      }
      cli::cli_abort(
        c(
          "{cli::qty(broken_concepts)}Concept{?s} {.val {broken_concepts}}
           {?is/are} not comparable across the requested years.",
          rlang::set_names(bullets, rep("x", length(bullets))),
          remedy
        ),
        class = "brfssdata_comparability_error",
        call = call
      )
    }
    cli::cli_warn(
      c(
        "Coalescing {.val {broken_concepts}} across
         {cli::qty(length(bullets))}{?a rename/renames} the crosswalk does
         not mark comparable.",
        rlang::set_names(bullets, rep("x", length(bullets))),
        "i" = "Estimates that pool these years mix more than one
               definition of the measure."
      ),
      class = "brfssdata_comparability_warning"
    )
  }
  plan
}

# Generations of one family never share a year, so each row has a value
# in at most one of them and filling in generation order is a coalesce.
# Everything that would make that false is refused first: the result of
# a coalesce over the wrong columns looks exactly like a right one.
harmonize_frame <- function(data, plan, call = rlang::caller_env()) {
  for (p in plan) {
    concept <- p$concept
    if (concept %in% names(data)) {
      cli::cli_abort(
        c(
          "{.arg data} already has a column named {.val {concept}}.",
          "i" = "The harmonized column takes the concept's name; rename
                 or drop the existing one first."
        ),
        class = "brfssdata_harmonize_error",
        call = call
      )
    }
    absent <- setdiff(p$vars, names(data))
    if (length(absent) > 0) {
      wanted <- paste0('"', p$vars, '"', collapse = ", ")
      cli::cli_abort(
        c(
          "Concept {.val {concept}} needs {.val {absent}}, which
           {cli::qty(absent)}{?is/are} not in {.arg data}.",
          "x" = "Without {cli::qty(absent)}{?it/them} the harmonized
                 column would be missing for every year
                 {cli::qty(absent)}{?that generation covers/those
                 generations cover}.",
          "i" = "Read every generation the years need:
                 {.code vars = c({wanted})}."
        ),
        class = "brfssdata_harmonize_error",
        call = call
      )
    }
    cols <- lapply(p$vars, function(v) data[[v]])
    # Columns read with labels = "haven" still hold CDC's codes, so they
    # can be coalesced, but each generation carries its own label set
    # and one column cannot hold several. The codes are taken bare.
    cols <- lapply(cols, function(x) {
      if (inherits(x, "haven_labelled") && is.numeric(x)) as.numeric(x) else x
    })
    is_factor <- vapply(cols, is.factor, logical(1))
    if (any(is_factor)) {
      cli::cli_abort(
        c(
          "{.val {p$vars[is_factor]}} {cli::qty(sum(is_factor))}{?is a
           factor/are factors}, so {.val {concept}} cannot be
           harmonized.",
          "i" = "Harmonize the numeric codes: read with
                 {.code labels = FALSE}, or pass {.arg harmonize} to
                 {.fun brfss_design}, which coalesces before it applies
                 labels."
        ),
        class = "brfssdata_harmonize_error",
        call = call
      )
    }
    is_num <- vapply(cols, is.numeric, logical(1))
    is_chr <- vapply(cols, is.character, logical(1))
    if (!all(is_num) && !all(is_chr)) {
      cli::cli_abort(
        "The generations of {.val {concept}} ({.val {p$vars}}) are not
         all numeric or all text, so they cannot share one column.",
        class = "brfssdata_harmonize_error",
        call = call
      )
    }
    answered <- Reduce(`+`, lapply(cols, function(x) !is.na(x)))
    if (any(answered > 1L)) {
      cli::cli_abort(
        c(
          "{sum(answered > 1L)} row{?s} {?has/have} a value in more than
           one generation of {.val {concept}}.",
          "x" = "The crosswalk gives each generation its own years, so
                 no respondent should answer two of
                 {.val {p$vars}}.",
          "i" = "Nothing was coalesced: picking one answer would hide
                 the disagreement."
        ),
        class = "brfssdata_harmonize_error",
        call = call
      )
    }
    out <- cols[[1]]
    for (x in cols[-1]) {
      fill <- is.na(out)
      out[fill] <- x[fill]
    }
    data[[concept]] <- out
  }
  data
}

# What was coalesced, in the request's own years. Housekeeping, so
# quiet-gated: the refusals and the forced-pooling warning are the
# signals about what the data mean.
note_harmonized <- function(plan, quiet) {
  if (quiet || length(plan) == 0) {
    return(invisible())
  }
  bullets <- vapply(
    plan,
    function(p) {
      txt <- sprintf(
        'Harmonized "%s" from %s',
        p$concept,
        paste(sprintf("%s (%s)", p$vars, p$supplied), collapse = ", ")
      )
      if (length(p$uncovered) > 0) {
        txt <- sprintf(
          "%s; no generation covers %s, so it is missing there",
          txt,
          summarize_years(p$uncovered)
        )
      }
      paste0(txt, ".")
    },
    character(1)
  )
  cli::cli_inform(
    rlang::set_names(escape_cli_braces(bullets), rep("i", length(bullets))),
    class = "brfssdata_harmonize_note"
  )
}
