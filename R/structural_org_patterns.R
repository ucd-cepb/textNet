# Exported function
# build_structural_org_patterns

#' @title Build structural patterns for government organization names
#' @description
#' Creates spaCy token patterns that match the grammatical shape of
#' government organization names (e.g., "California Department of Fish &
#' Wildlife") rather than enumerating exact strings. Designed to complement
#' [entity_specify()], which matches exact dictionary entries.
#'
#' Patterns anchor on a set of organizational keywords (e.g., "department",
#' "bureau") followed by "of" or "for", with title-case tokens on either side.
#' Two pattern templates are generated:
#' 1. `{title+} ORG_WORD of/for {title+}` — plain multi-word suffix
#' 2. `{title+} ORG_WORD of/for {title} and/& {title}` — coordinated suffix
#'
#' Requiring "of"/"for" keeps precision high: without it, any run of
#' title-case words next to a keyword ("Groundwater Sustainability Plan
#' Advisory Board Meeting") would match. `max_preceding` and `max_trailing`
#' control how many title-case tokens are consumed on each side of the org
#' keyword, letting you trade recall for precision.
#'
#' Pass the result to [parse_text_trf()] via `structural_patterns`, where a
#' match can join or relabel NER entities but never shorten one. Combined
#' with `entity_ruler_patterns` (as [parse_text()] requires), a fixed-shape
#' match can instead override a longer, correct NER entity or an exact
#' dictionary match of the same length.
#'
#' @param label A character string. The entity label assigned to all matched
#'   spans. Defaults to `"ORG"`.
#' @param org_keywords A character vector of **lowercase** organizational
#'   keywords used as anchors in patterns. Any token whose lowercase form
#'   appears in this vector triggers a match attempt. Defaults to a built-in
#'   set of common US government org terms.
#' @param max_preceding Controls how many consecutive title-case tokens may
#'   precede the organizational keyword. Accepts:
#'   * A positive integer — caps the prefix length (e.g., `2L` covers
#'     "California" and "San Bernardino"). Uses spaCy `OP = "{1,n}"`.
#'   * `Inf` — unlimited; uses `OP = "+"`. Use with caution as this may
#'     greedily consume long leading noun phrases.
#'   * `TRUE` — alias for `Inf`. `FALSE` — alias for `1L`.
#'
#'   Defaults to `2L`, which covers the most common cases (one- and two-word
#'   geographic prefixes such as "California" or "San Bernardino County").
#' @param max_trailing Controls how many consecutive title-case tokens may
#'   follow "of"/"for" in the first template. Accepts the same values as
#'   `max_preceding`. Defaults to `4L`, which covers names such as "Department
#'   of Toxic Substances Control" without running on into the next phrase.
#' @param exclude_leading A character vector of lowercase words that may not
#'   be the first token of a match. Defaults to articles, which are not part
#'   of an organization's name ("The Department of ..."). Use `NULL` to allow
#'   any title-case word.
#'
#' @return A list of two pattern dictionaries formatted for spaCy, suitable
#'   for [parse_text_trf()]'s `structural_patterns` argument or for appending
#'   to the output of [entity_specify()].
#'
#' @seealso [entity_specify()], [parse_text()], [parse_text_trf()]
#'
#' @examples
#' # Default: up to 2 preceding, up to 4 trailing
#' pats <- build_structural_org_patterns()
#' length(pats)
#'
#' # Allow longer prefixes ("Tijuana River Valley Board of Directors")
#' pats2 <- build_structural_org_patterns(max_preceding = 5L)
#'
#' # Custom org keywords
#' pats3 <- build_structural_org_patterns(
#'   org_keywords = c("department", "bureau", "commission"),
#'   max_preceding = 1L,
#'   max_trailing  = 2L
#' )
#'
#' \dontrun{
#' # Exact dictionary matches take precedence over structural matches
#' dict_pats <- entity_specify(c("Friant Water Authority", "Madera County"),
#'                             entity_label = "ORG")
#' parse_text_trf(text_list = texts, parsed_filenames = files,
#'                entity_ruler_patterns = dict_pats,
#'                structural_patterns   = build_structural_org_patterns())
#' }
#'
#' @export
build_structural_org_patterns <- function(
    label        = "ORG",
    org_keywords = c(
      "department", "bureau", "commission", "office", "board", "service",
      "agency", "authority", "administration", "council", "division",
      "district", "institute", "center"
    ),
    max_preceding   = 2L,
    max_trailing    = 4L,
    exclude_leading = c("the", "a", "an")
) {
  # --- input validation ---------------------------------------------------
  if (!is.character(label) || length(label) != 1L || nchar(label) == 0L) {
    stop("'label' must be a single non-empty character string")
  }
  if (!is.character(org_keywords) || length(org_keywords) == 0L) {
    stop("'org_keywords' must be a non-empty character vector")
  }
  if (!is.null(exclude_leading) && !is.character(exclude_leading)) {
    stop("'exclude_leading' must be NULL or a character vector")
  }

  resolve_op <- function(x, arg_name) {
    if (isTRUE(x))  x <- Inf
    if (isFALSE(x)) x <- 1L
    if (length(x) != 1L || !is.numeric(x) || is.na(x) || x < 1) {
      stop(paste0("'", arg_name, "' must be Inf, TRUE/FALSE, or a positive integer"))
    }
    if (is.infinite(x)) {
      "+"
    } else if (x == 1L) {
      NULL           # no OP = exactly 1 required token
    } else {
      paste0("{1,", as.integer(x), "}")
    }
  }

  pre_op      <- resolve_op(max_preceding, "max_preceding")
  trailing_op <- resolve_op(max_trailing,  "max_trailing")

  # --- token helpers ------------------------------------------------------
  title_tok <- function(op = NULL) {
    tok <- list(IS_TITLE = TRUE)
    if (!is.null(op)) tok$OP <- op
    tok
  }
  # spaCy applies a token's constraints to every token its OP repeats over,
  # so excluding articles here bars them anywhere in the prefix
  lead_tok <- function() {
    tok <- title_tok(pre_op)
    if (length(exclude_leading)) {
      tok$LOWER <- list(NOT_IN = as.list(tolower(exclude_leading)))
    }
    tok
  }
  org_kw  <- function() list(LOWER = list(`in` = as.list(org_keywords)))
  of_req  <- function() list(LOWER = list(`in` = list("of", "for")))
  and_tok <- function() list(LOWER = list(`in` = list("and", "&")))
  pat     <- function(...) list(label = label, pattern = list(...))

  list(
    # {title^pre} ORG_WORD of/for {title^trailing}
    # "California Department of Agriculture"
    # "San Bernardino County Board of Supervisors"
    pat(lead_tok(), org_kw(), of_req(), title_tok(trailing_op)),

    # {title^pre} ORG_WORD of/for title and/& title
    # "California Department of Fish & Wildlife"
    # "Los Angeles Department of Water and Power"
    pat(lead_tok(), org_kw(), of_req(), title_tok(), and_tok(), title_tok())
  )
}
