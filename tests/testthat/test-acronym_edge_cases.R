test_that("extract_front_matter_acronyms returns empty when blacklists drop every row", {
  # Heading present but the only row is a column-header guard.
  pages <- c("Acronyms and Abbreviations\nItem       Description\nDraft      March 2018\n")
  out <- extract_front_matter_acronyms(pages)
  expect_s3_class(out, "data.table")
  expect_equal(nrow(out), 0L)
})

test_that("find_intext_acronyms handles equal multi-acronym parentheticals", {
  x <- c("Department of Water Resources and State Water Board (DWR, SWB) agreed.",
         "Groundwater Plan and Basin Agency (GP, BA) met.")
  expect_no_warning(out <- find_intext_acronyms(x))
  expect_true(is.character(out$name) && is.null(dim(out$name)))
  expect_equal(out[acronym == "DWR", name], "Department_of_Water_Resources")
  expect_equal(out[acronym == "BA", name], "Basin_Agency")
})
