# Source every R/*.R file relative to the project root so tests run from anywhere.
local({
  root <- normalizePath(file.path(testthat::test_path(), "..", ".."), winslash = "/")
  for (f in sort(list.files(file.path(root, "R"), pattern = "\\.R$", full.names = TRUE))) {
    source(f, local = FALSE)
  }
  assign("PROJECT_ROOT", root, envir = globalenv())
})

#' Path to a frozen test input (tests/fixtures/inputs/<name>).
#'
#' @param name File name inside tests/fixtures/inputs.
#' @return A character path.
fixture_input <- function(name) {
  file.path(PROJECT_ROOT, "tests", "fixtures", "inputs", name)
}
