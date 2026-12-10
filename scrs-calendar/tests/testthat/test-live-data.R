# Invariants on the live data/ inputs (these change as the owner edits the
# change log and CSVs). Regression tests against the reference use frozen
# inputs in tests/fixtures/inputs/ instead. Output goes to tempdir() only.
live <- function(name) file.path(PROJECT_ROOT, "data", name)

test_that("the live data builds and satisfies basic invariants", {
  codes <- read_csv_utf8(live("codes.csv"))
  stocks <- read_csv_utf8(live("stocks.csv"))
  cfg <- new.env()
  sys.source(file.path(PROJECT_ROOT, "config.R"), envir = cfg)
  base_xlsx <- file.path(PROJECT_ROOT, cfg$base_xlsx)
  sheet <- read_schedule_sheet(base_xlsx)
  changes <- read_changes(file.path(PROJECT_ROOT, cfg$changes_csv))
  entries <- apply_changes(parse_entries(sheet, codes, stocks), changes, codes, stocks)

  expect_false(anyNA(entries$species_group))
  expect_false(any(duplicated(entries[, c("stock", "year", "code")])))
  ds <- build_datasets(entries, parse_measures(sheet), stocks,
                       read_csv_utf8(live("mse_stocks.csv")),
                       read_csv_utf8(live("open_issues.csv")))
  expect_type(datasets_to_json(ds), "character")

  out <- file.path(tempfile("live"), "tracked.xlsx")
  write_tracked_schedule(base_xlsx, changes, out, codes = codes, stocks = stocks)
  wb <- openxlsx::loadWorkbook(out)
  log <- openxlsx::read.xlsx(wb, "Changes", rows = seq_len(nrow(changes) + 1))
  expect_equal(nrow(log), nrow(changes))
  txt <- paste(vapply(wb$comments[[1]], function(x) paste(x$comment, collapse = ""), ""),
               collapse = "\n")
  for (id in changes$change_id) expect_true(grepl(id, txt, fixed = TRUE), info = id)
})
