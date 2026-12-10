base_path <- fixture_input("assessment_schedule_v1.xlsx")
changes_path <- fixture_input("calendar_changes.csv")

# Run the writer on a temp copy of the base file; returns paths and md5 values.
run_tracked <- function(changes = read_changes(changes_path)) {
  dir <- tempfile("tracked"); dir.create(dir)
  base_copy <- file.path(dir, "base.xlsx")
  file.copy(base_path, base_copy)
  before <- unname(tools::md5sum(base_copy))
  out <- file.path(dir, "out", "tracked.xlsx")
  write_tracked_schedule(base_copy, changes, out,
                         codes = read_csv_utf8(fixture_input("codes.csv")),
                         stocks = read_csv_utf8(fixture_input("stocks.csv")))
  list(base = base_copy, out = out, before = before,
       after = unname(tools::md5sum(base_copy)))
}

test_that("tracked workbook has Changes sheet, new cell text and comments", {
  r <- run_tracked()
  expect_true(file.exists(r$out))
  expect_identical(r$before, r$after)

  wb <- openxlsx::loadWorkbook(r$out)
  expect_true("Changes" %in% names(wb))
  log <- openxlsx::read.xlsx(wb, sheet = "Changes", rows = 1:3)
  expect_equal(nrow(log), 2)
  expect_equal(log$change_id, c("C001-BSH-N", "C001-BSH-S"))

  sheet <- read_schedule_sheet(r$out)
  col <- sheet$year_cols[["2027"]]
  expect_equal(sheet$cells[sheet$stock_rows[["BSH-N"]], col], "OM rec")
  expect_equal(sheet$cells[sheet$stock_rows[["BSH-S"]], col], "OM rec")

  cm <- wb$comments[[1]]
  expect_length(cm, 2)
  # openxlsx returns the comment XML-escaped
  txt <- gsub("&gt;", ">", vapply(cm, function(x) paste(x$comment, collapse = ""), ""), fixed = TRUE)
  expect_true(any(grepl("C001-BSH-N", txt, fixed = TRUE)))
  expect_true(any(grepl("C001-BSH-S", txt, fixed = TRUE)))
  expect_true(all(grepl("recode 2027 SA upd -> 2027 OM rec", txt, fixed = TRUE)))
})

test_that("move marks vacated cell, keeps untouched raw spelling, rec_defined fills yellow", {
  codes <- read_csv_utf8(fixture_input("codes.csv"))
  stocks <- read_csv_utf8(fixture_input("stocks.csv"))
  sheet0 <- read_schedule_sheet(base_path)
  ent <- parse_entries(sheet0, codes, stocks)
  e <- ent[ent$year == 2027 & ent$stock == "BSH-N", ][1, ]
  ch <- data.frame(change_id = "T1", date = "2026-12-02", action = "move",
                   stock = "BSH-N", from_year = 2027L, from_code = e$code,
                   to_year = 2028L, to_code = NA_character_, reason = "test",
                   requested_by = "x", rec_defined = TRUE, stringsAsFactors = FALSE)
  r <- run_tracked(ch)
  wb <- openxlsx::loadWorkbook(r$out)
  sh <- read_schedule_sheet(r$out)
  row <- sh$stock_rows[["BSH-N"]]
  expect_true(is.na(sh$cells[row, sh$year_cols[["2027"]]]))
  expect_match(sh$cells[row, sh$year_cols[["2028"]]], e$code, fixed = TRUE)
  expect_equal(sh$fills[row, sh$year_cols[["2028"]]], "FFFFFF00")
  expect_equal(sh$fills[row, sh$year_cols[["2027"]]], "FFFFC7CE")
  expect_length(wb$comments[[1]], 2)
})

mk_change <- function(id, action, from_year = NA, from_code = NA, to_year = NA,
                      to_code = NA, rec = NA) {
  data.frame(change_id = id, date = "2026-12-02", action = action, stock = "ALB-N",
             from_year = as.integer(from_year), from_code = as.character(from_code),
             to_year = as.integer(to_year), to_code = as.character(to_code),
             reason = "why", requested_by = "x", rec_defined = as.logical(rec),
             stringsAsFactors = FALSE)
}
comment_texts <- function(path) {
  cm <- openxlsx::loadWorkbook(path)$comments[[1]]
  gsub("&gt;", ">", vapply(cm, function(x) paste(x$comment, collapse = ""), ""), fixed = TRUE)
}

test_that("a partly vacated cell is pink and keeps the remaining text", {
  r <- run_tracked(mk_change("T2", "remove", 2026, "MP iter"))
  sh <- read_schedule_sheet(r$out)
  row <- sh$stock_rows[["ALB-N"]]; col <- sh$year_cols[["2026"]]
  expect_equal(sh$cells[row, col], "MP rev")
  expect_equal(sh$fills[row, col], "FFFFC7CE")
  expect_match(comment_texts(r$out), "T2 (2026-12-02): remove 2026 MP iter. why", fixed = TRUE)
})

test_that("add comment format and two changes on one cell give one two-line comment", {
  ch <- rbind(mk_change("T3", "remove", 2026, "MP iter"),
              mk_change("T4", "add", to_year = 2026, to_code = "OM rec"))
  r <- run_tracked(ch)
  sh <- read_schedule_sheet(r$out)
  row <- sh$stock_rows[["ALB-N"]]; col <- sh$year_cols[["2026"]]
  expect_equal(sh$cells[row, col], "MP rev/OM rec")
  expect_equal(sh$fills[row, col], "FFFFC7CE")   # vacated and target: pink
  txt <- comment_texts(r$out)
  expect_length(txt, 1)
  lines <- strsplit(txt, "\n", fixed = TRUE)[[1]]
  expect_true(any(grepl("T3 (2026-12-02): remove 2026 MP iter. why", lines, fixed = TRUE)))
  expect_true(any(grepl("T4 (2026-12-02): add 2026 OM rec. why", lines, fixed = TRUE)))
})

test_that("a yellow cell that loses rec_defined gets an explicit white fill", {
  r <- run_tracked(mk_change("T5", "recode", 2027, "MP adoption", to_code = "OM rec", rec = FALSE) |>
                     transform(stock = "ALB-S"))
  sh <- read_schedule_sheet(r$out)
  row <- sh$stock_rows[["ALB-S"]]; col <- sh$year_cols[["2027"]]
  expect_equal(sh$cells[row, col], "OM rec*")
  expect_equal(sh$fills[row, col], "FFFFFFFF")
  base_sh <- read_schedule_sheet(base_path)
  expect_equal(base_sh$fills[row, col], "FFFFFF00")
})

test_that("the legend names the actual base file", {
  r <- run_tracked()
  wb <- openxlsx::loadWorkbook(r$out)
  lg <- openxlsx::read.xlsx(wb, "Changes", colNames = FALSE)
  expect_true(any(grepl("base.xlsx (unchanged)", unlist(lg), fixed = TRUE)))
})
