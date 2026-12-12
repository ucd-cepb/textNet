test_that("build_structural_org_patterns requires of/for and excludes articles", {
  pats <- build_structural_org_patterns(max_preceding = 5L)
  expect_length(pats, 2L)
  expect_true(all(vapply(pats, `[[`, "", "label") == "ORG"))
  for (p in pats) {
    expect_equal(p$pattern[[1]]$OP, "{1,5}")
    expect_equal(p$pattern[[1]]$LOWER$NOT_IN, list("the", "a", "an"))
    expect_equal(p$pattern[[3]]$LOWER$`in`, list("of", "for"))
    expect_null(p$pattern[[3]]$OP)
  }
  expect_equal(pats[[1]]$pattern[[4]]$OP, "{1,4}")

  no_excl <- build_structural_org_patterns(exclude_leading = NULL)
  expect_null(no_excl[[1]]$pattern[[1]]$LOWER)
  expect_error(build_structural_org_patterns(exclude_leading = 1),
               "exclude_leading")
})

# StructuralOrgRuler is tested on hand-set entities with a blank pipeline, so
# no trained model is needed, only spaCy
structural_ruler <- function() {
  skip_if_not_installed("reticulate")
  skip_if_not(reticulate::py_module_available("spacy"), "spaCy not available")
  trf <- reticulate::import_from_path(
    "parse_text_trf", path = system.file("python", package = "textNet"))
  spacy <- reticulate::import("spacy")
  nlp <- spacy$blank("en")
  nlp$add_pipe("structural_org_ruler", config = list(
    patterns = build_structural_org_patterns(max_preceding = 5L)))
  list(nlp = nlp, ruler = nlp$get_pipe("structural_org_ruler"), spacy = spacy)
}

# ents: list of c(text, label) set on the doc before the ruler runs
run_ruler <- function(sr, text, ents) {
  doc <- sr$nlp$make_doc(text)
  doc$ents <- lapply(ents, function(e) {
    start <- regexpr(e[[1]], text, fixed = TRUE) - 1L
    doc$char_span(start, start + nchar(e[[1]]), label = e[[2]])
  })
  doc <- sr$ruler(doc)
  ents_out <- doc$ents
  stats::setNames(vapply(ents_out, function(e) e$label_, ""),
                  vapply(ents_out, function(e) e$text, ""))
}

test_that("structural matches join and relabel entities they contain", {
  sr <- structural_ruler()
  expect_equal(
    run_ruler(sr, "Funds from the United States Department of Agriculture arrived.",
              list(c("United States", "GPE"), c("Department of Agriculture", "ORG"))),
    c("United States Department of Agriculture" = "ORG"))
  expect_equal(
    run_ruler(sr, "The Metropolitan Water District of Southern California voted.",
              list(c("The Metropolitan Water District", "GPE"),
                   c("Southern California", "LOC"))),
    c("Metropolitan Water District of Southern California" = "ORG"))
})

test_that("structural matches fill gaps but never shorten an entity", {
  sr <- structural_ruler()
  expect_equal(
    run_ruler(sr, "We met the Tijuana River Valley Board of Directors today.", list()),
    c("Tijuana River Valley Board of Directors" = "ORG"))
  # the coordinated template stops one word after "and"
  full <- "U.S. Department of Housing and Urban Development"
  expect_equal(
    run_ruler(sr, paste("Staff at the", full, "agreed."), list(c(full, "ORG"))),
    stats::setNames("ORG", full))
})
