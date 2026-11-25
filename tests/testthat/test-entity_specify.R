test_that("case-sensitive whole-word patterns use ORTH", {
  pats <- entity_specify("Water Board", entity_label = "ORG",
                         case_sensitive = TRUE, whole_word_only = TRUE)
  expect_equal(pats[[1]]$pattern,
               list(list(ORTH = "Water"), list(ORTH = "Board")))
})

test_that("case-insensitive whole-word patterns use lowercased LOWER", {
  pats <- entity_specify("Water Board", entity_label = "ORG",
                         case_sensitive = FALSE, whole_word_only = TRUE)
  expect_equal(pats[[1]]$pattern,
               list(list(LOWER = "water"), list(LOWER = "board")))
})

test_that("single-token case-sensitive pattern uses ORTH", {
  pats <- entity_specify("SGMA", entity_label = "LAW", case_sensitive = TRUE)
  expect_equal(pats[[1]]$pattern, list(list(ORTH = "SGMA")))
})
