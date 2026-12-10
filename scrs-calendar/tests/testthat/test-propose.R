# Proposing change-log rows from an edited spreadsheet (R/propose.R).
# Uses frozen inputs only; writes to tempdir().

codes <- read_csv_utf8(fixture_input("codes.csv"))
stocks <- read_csv_utf8(fixture_input("stocks.csv"))
base <- fixture_input("assessment_schedule_v1.xlsx")
changes <- read_changes(fixture_input("calendar_changes.csv"))
current <- apply_changes(parse_entries(read_schedule_sheet(base), codes, stocks),
                         changes, codes, stocks)

# Tracked copy of the current calendar, the file people are told to edit.
tracked <- function() {
  out <- file.path(tempfile("prop"), "tracked.xlsx")
  write_tracked_schedule(base, changes, out, codes = codes, stocks = stocks)
  out
}
# Set one calendar cell of an xlsx (NA clears it) and save as a new file.
edit_cells <- function(path, edits) {
  sheet <- read_schedule_sheet(path)
  wb <- openxlsx::loadWorkbook(path)
  for (e in edits) {
    r <- sheet$stock_rows[[e$stock]]; c <- sheet$year_cols[[as.character(e$year)]]
    if (is.na(e$text)) openxlsx::deleteData(wb, 1, cols = c, rows = r, gridExpand = TRUE)
    else openxlsx::writeData(wb, 1, e$text, startCol = c, startRow = r, colNames = FALSE)
  }
  out <- file.path(tempfile("edited"), "edited.xlsx"); dir.create(dirname(out))
  openxlsx::saveWorkbook(wb, out)
  out
}
same_calendar <- function(a, b) {
  k <- function(x) sort(paste(x$stock, x$year, x$code, x$rec_defined))
  expect_identical(k(a), k(b))
}

test_that("next_change_ids continues the numbering and ignores suffixes", {
  expect_equal(next_change_ids(c("C001-BSH-N", "C001-BSH-S", "C005"), 2), c("C006", "C007"))
  expect_equal(next_change_ids(character(0), 1), "C001")
  expect_equal(next_change_ids("C001", 0), character(0))
})

test_that("diff_entries finds move, recode, add, remove and flag changes and round-trips", {
  e <- current
  edited <- e
  i <- which(e$stock == "POR-NE" & e$year == 2029); edited$year[i] <- 2032L       # move
  j <- which(e$stock == "SMT" & e$year == 2028); edited <- edited[-j, ]           # remove
  edited <- rbind(edited, transform(e[i, ], stock = "BSH-MED", species_group = "Sharks",
                                    year = 2028L, code = "SA"))                   # add
  k <- which(edited$stock == "SKJ-E" & edited$year == 2027)
  edited$code[k] <- "SA upd"                                                      # recode
  f <- which(edited$stock == "YFT" & edited$year == 2029)
  edited$rec_defined[f] <- TRUE                                                   # flag
  d <- diff_entries(e, edited)
  expect_setequal(paste(d$action, d$stock),
                  c("move POR-NE", "remove SMT", "add BSH-MED", "recode SKJ-E", "recode YFT"))
  expect_false(is.unsorted(match(d$action, c("remove", "recode", "move", "add"))))
  expect_true(d$rec_defined[d$stock == "YFT"])
  d$change_id <- sprintf("T%02d", seq_len(nrow(d)))
  same_calendar(apply_changes(e, d, codes, stocks), edited)
})

test_that("the unedited tracked copy gives no proposed changes", {
  rows <- propose_changes(tracked(), base, changes, codes, stocks)
  expect_equal(nrow(rows), 0)
  expect_equal(names(rows), change_log_columns())
})

test_that("edits in the tracked copy become change-log rows that reproduce the edit", {
  ed <- edit_cells(tracked(), list(
    list(stock = "POR-NE", year = 2029, text = NA),
    list(stock = "POR-NE", year = 2032, text = "SA"),
    list(stock = "BSH-MED", year = 2028, text = "SA")))
  rows <- propose_changes(ed, base, changes, codes, stocks, date = "2027-01-15",
                          requested_by = "Tester", reason = "test")
  expect_equal(rows$change_id, c("C002", "C003"))
  expect_equal(rows$action, c("move", "add"))
  expect_equal(rows$stock, c("POR-NE", "BSH-MED"))
  expect_equal(rows$from_year, c("2029", "")); expect_equal(rows$to_year, c("2032", "2028"))
  expect_true(all(rows$date == "2027-01-15" & rows$reason == "test"))

  # Appending to a copy of the log and re-running gives the edited calendar.
  log <- file.path(tempfile("log"), "calendar_changes.csv"); dir.create(dirname(log))
  file.copy(fixture_input("calendar_changes.csv"), log)
  write_change_rows(rows, log, append = TRUE)
  ch2 <- read_changes(log)
  expect_equal(nrow(ch2), nrow(changes) + 2)
  after <- apply_changes(parse_entries(read_schedule_sheet(base), codes, stocks),
                         ch2, codes, stocks)
  same_calendar(after, parse_entries(read_schedule_sheet(ed), codes, stocks))
})

test_that("write_change_rows quotes fields and appends after a missing final newline", {
  rows <- data.frame(change_id = "C010", date = "2027-01-01", action = "add",
                     stock = "SMT", from_year = "", from_code = "", to_year = "2030",
                     to_code = "SA", reason = 'Text, with "quotes"', requested_by = "",
                     rec_defined = "", stringsAsFactors = FALSE)
  p <- tempfile(fileext = ".csv")
  writeBin(charToRaw(paste0(paste(change_log_columns(), collapse = ","))), p)  # no newline
  write_change_rows(rows, p, append = TRUE)
  back <- read_changes(p)
  expect_equal(nrow(back), 1)
  expect_equal(back$reason, 'Text, with "quotes"')
})
