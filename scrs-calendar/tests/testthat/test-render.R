tpl <- file.path(PROJECT_ROOT, "assets", "dashboard_template.html")
d3p <- file.path(PROJECT_ROOT, "assets", "d3.min.js")
footer_txt <- "Data: assessment schedule, version 1 (revised, November 2026), with changes in data/calendar_changes.csv. Draft for discussion, not an agreed SCRS position."

read_utf8 <- function(p) {
  paste(readLines(p, encoding = "UTF-8", warn = FALSE), collapse = "\n")
}

build_json <- function() {
  codes <- read_csv_utf8(fixture_input("codes.csv"))
  stocks <- read_csv_utf8(fixture_input("stocks.csv"))
  sheet <- read_schedule_sheet(fixture_input("assessment_schedule_v1.xlsx"))
  ch <- read_changes(fixture_input("calendar_changes.csv"))
  e <- apply_changes(parse_entries(sheet, codes, stocks), ch, codes, stocks)
  ds <- build_datasets(e, parse_measures(sheet), stocks,
                       read_csv_utf8(fixture_input("mse_stocks.csv")),
                       read_csv_utf8(fixture_input("open_issues.csv")))
  datasets_to_json(ds)
}

extract_payload <- function(txt) {
  start <- regexpr("window.__SCRS_DATA__ = ", txt, fixed = TRUE)
  rest <- substring(txt, start + nchar("window.__SCRS_DATA__ = "))
  end <- regexpr(";</script>", rest, fixed = TRUE)
  substr(rest, 1, end - 1)
}

test_that("render_dashboard fills placeholders, keeps d3 byte-identical and UTF-8", {
  js <- build_json()
  out <- tempfile(fileext = ".html")
  res <- render_dashboard(js, tpl, d3p, footer_txt, out)
  expect_equal(res, out)
  txt <- read_utf8(out)
  expect_false(grepl("\\{\\{[A-Z0-9_]+\\}\\}", txt))
  expect_true(grepl(footer_txt, txt, fixed = TRUE))
  expect_true(grepl("// https://d3js.org v7.8.5", txt, fixed = TRUE))
  d3txt <- paste(readLines(d3p, encoding = "UTF-8", warn = FALSE), collapse = "\n")
  expect_true(grepl(d3txt, txt, fixed = TRUE))
  # non-ASCII characters from the template survive byte-identical
  tpl_txt <- read_utf8(tpl)
  expect_true(grepl("◆", tpl_txt, fixed = TRUE))
  expect_true(grepl("◆", txt, fixed = TRUE))
  expect_true(grepl("–", txt, fixed = TRUE))
})

test_that("rendered payload parses, equals datasets and matches the reference page", {
  js <- build_json()
  out <- tempfile(fileext = ".html")
  render_dashboard(js, tpl, d3p, footer_txt, out)
  payload <- extract_payload(read_utf8(out))
  expect_identical(payload, js)
  got <- jsonlite::fromJSON(payload, simplifyVector = FALSE)
  ref <- jsonlite::fromJSON(
    extract_payload(read_utf8(file.path(PROJECT_ROOT, "tests", "fixtures", "reference_dashboard.html"))),
    simplifyVector = FALSE)
  norm <- function(r) {
    for (k in c("tac_period", "next_tac_revision"))
      if (!is.null(r[[k]])) r[[k]] <- as.character(r[[k]])
    if (!is.null(r$limit_t)) r$limit_t <- as.numeric(r$limit_t)
    r
  }
  for (nm in names(ref)) {
    expect_equal(length(got[[nm]]), length(ref[[nm]]), info = nm)
    for (i in seq_along(ref[[nm]])) {
      expect_equal(norm(got[[nm]][[i]]), norm(ref[[nm]][[i]]), info = paste(nm, i))
    }
  }
})

test_that("render_dashboard errors on a missing placeholder", {
  bad <- tempfile(fileext = ".html")
  writeLines("<p>{{FOOTER}}</p>", bad)
  expect_error(render_dashboard("{}", bad, d3p, "f", tempfile()), "D3_JS")
})
