read_fixture <- function(name) {
  jsonlite::fromJSON(file.path(PROJECT_ROOT, "tests", "fixtures", paste0(name, ".json")),
                     simplifyVector = FALSE)
}

build_real <- function() {
  ch <- read_changes(fixture_input("calendar_changes.csv"))
  e <- apply_changes(parse_entries(sheet_r, codes_r, stocks_r), ch, codes_r, stocks_r)
  build_datasets(e, parse_measures(sheet_r), stocks_r,
                 read_csv_utf8(fixture_input("mse_stocks.csv")),
                 read_csv_utf8(fixture_input("open_issues.csv")))
}

codes_r <- read_csv_utf8(fixture_input("codes.csv"))
stocks_r <- read_csv_utf8(fixture_input("stocks.csv"))
sheet_r <- read_schedule_sheet(fixture_input("assessment_schedule_v1.xlsx"))

# Normalise a parsed-JSON row per the parity rule.
norm_row <- function(r) {
  for (k in c("tac_period", "next_tac_revision")) {
    if (!is.null(r[[k]])) r[[k]] <- as.character(r[[k]])
  }
  if (!is.null(r$limit_t)) r$limit_t <- as.numeric(r$limit_t)
  r
}

expect_parity <- function(actual, fixture, label) {
  expect_equal(length(actual), length(fixture), info = label)
  for (i in seq_along(fixture)) {
    expect_equal(norm_row(actual[[i]]), norm_row(fixture[[i]]),
                 info = paste(label, "row", i))
  }
}

test_that("datasets round-trip through JSON and match every fixture", {
  ds <- build_real()
  expect_equal(names(ds), c("entries", "stocks", "recs", "issues", "mse"))
  js <- datasets_to_json(ds)
  expect_false(grepl("</", js, fixed = TRUE))
  parsed <- jsonlite::fromJSON(js, simplifyVector = FALSE)
  for (nm in names(ds)) {
    expect_parity(parsed[[nm]], read_fixture(nm), nm)
  }
})

test_that("recs normalise numeric text and null out missing values", {
  ds <- build_real()
  bet <- ds$recs[ds$recs$stock == "BET", ]
  expect_equal(bet$tac_period, "2027")
  expect_equal(bet$limit_t, 85000)
  expect_true(is.na(ds$recs$limit_t[ds$recs$stock == "SKJ-E"]))
  js <- datasets_to_json(ds)
  expect_false(grepl('"NA"', js, fixed = TRUE))
})

test_that("datasets_to_json escapes </ and keeps single rows as arrays", {
  ds <- list(entries = data.frame(stock = "A", year = 2027L, rec_defined = TRUE,
                                  stringsAsFactors = FALSE),
             stocks = data.frame(stock = "A</b>", stringsAsFactors = FALSE),
             recs = data.frame(stock = "A", limit_t = NA_real_),
             issues = data.frame(n = 1L, issue = "x", stringsAsFactors = FALSE),
             mse = data.frame(stock = "A", stringsAsFactors = FALSE))
  js <- datasets_to_json(ds)
  expect_true(grepl("<\\/b>", js, fixed = TRUE))
  expect_false(grepl("</", js, fixed = TRUE))
  p <- jsonlite::fromJSON(js, simplifyVector = FALSE)
  expect_length(p$entries, 1)
  expect_true(p$entries[[1]]$rec_defined)
  expect_null(p$recs[[1]]$limit_t)
})
