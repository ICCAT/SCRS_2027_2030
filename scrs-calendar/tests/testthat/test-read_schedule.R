sheet_path <- fixture_input("assessment_schedule_v1.xlsx")
codes <- read_csv_utf8(fixture_input("codes.csv"))
stocks <- read_csv_utf8(fixture_input("stocks.csv"))
sheet <- read_schedule_sheet(sheet_path)
entries <- parse_entries(sheet, codes, stocks)

test_that("sheet layout is detected", {
  expect_equal(sheet$header_row, 13)
  expect_equal(length(sheet$stock_rows), 25)
  expect_false("SBT" %in% names(sheet$stock_rows))
  expect_equal(unname(sheet$year_cols[["2000"]]), 3)
})

test_that("entries before changes", {
  expect_equal(nrow(entries), 169)
  expect_equal(sheet$header_row, 13)
  expect_equal(names(entries),
               c("stock", "species_group", "year", "code", "kind", "rec_defined", "conditional"))
  expect_type(entries$year, "integer")
  e <- entries[entries$stock == "BSH-N" & entries$year == 2027, ]
  expect_equal(e$code, "SA upd")
})

test_that("conditional and rec_defined flags", {
  e <- entries[entries$stock == "ALB-S" & entries$year == 2027, ]
  expect_equal(e$code, "MP adoption")
  expect_true(e$conditional)
  expect_true(e$rec_defined)
  expect_true(all(entries$year[entries$rec_defined] >= 2027))
})

test_that("multi-part cells give several entries", {
  e <- entries[entries$stock == "SWO-N" & entries$year == 2024, ]
  expect_equal(e$code, c("SA upd", "MP iter"))
})

test_that("every code is known", {
  expect_true(all(entries$code %in% codes$code))
})

test_that("unknown code errors naming stock, year and text", {
  bad <- sheet
  bad$cells[bad$stock_rows[["YFT"]], bad$year_cols[["2000"]]] <- "zzz"
  expect_error(parse_entries(bad, codes, stocks), "YFT.*2000.*zzz")
})

test_that("entries match the fixture except the recoded BSH 2027 entries", {
  fx <- jsonlite::fromJSON(file.path(PROJECT_ROOT, "tests", "fixtures", "entries.json"))
  key <- function(d) paste(d$stock, d$year)
  expect_equal(key(entries), key(fx))
  cols <- c("stock", "species_group", "year", "rec_defined", "conditional")
  expect_equal(entries[, cols], fx[, cols], ignore_attr = TRUE)
  same <- !(entries$stock %in% c("BSH-N", "BSH-S") & entries$year == 2027)
  expect_equal(entries$code[same], fx$code[same])
  expect_equal(entries$kind[same], fx$kind[same])
})

test_that("measures", {
  m <- parse_measures(sheet)
  expect_equal(nrow(m), 25)
  expect_equal(names(m), c("stock", "recommendation", "tac_period", "tac", "next_tac",
                           "last", "mse", "note", "mp_adoption", "ecp_adoption"))
  expect_equal(m$recommendation[m$stock == "ALB-N"], "PA2-612B rev1")
})

# Save a copy of the frozen workbook with some cells overwritten (sheet 1).
modified_workbook <- function(edits) {
  wb <- openxlsx::loadWorkbook(sheet_path)
  for (e in edits) {
    openxlsx::writeData(wb, 1, e$value, startCol = e$col, startRow = e$row, colNames = FALSE)
  }
  p <- tempfile(fileext = ".xlsx")
  openxlsx::saveWorkbook(wb, p)
  p
}

test_that("check_stock_set accepts the real data", {
  expect_silent(check_stock_set(sheet, stocks))
})

test_that("stock set mismatches stop and name the stocks", {
  # stock in stocks.csv but not in the sheet
  expect_error(parse_entries(sheet, codes, rbind(stocks, transform(stocks[1, ], stock = "ZZZ"))),
               "ZZZ")
  # stock in the sheet but not in stocks.csv
  expect_error(parse_entries(sheet, codes, stocks[stocks$stock != "YFT", ]), "YFT")
  # duplicate stock row in the sheet (second stock row relabelled as the first)
  r2 <- sheet$stock_rows[[2]]
  p <- modified_workbook(list(list(row = r2, col = 2, value = names(sheet$stock_rows)[1])))
  dup_sheet <- read_schedule_sheet(p)
  expect_error(parse_entries(dup_sheet, codes, stocks),
               paste0("more than once.*", names(sheet$stock_rows)[1]))
})

test_that("missing required headers stop and name them", {
  col <- sheet$header_cols[["TAC period"]]
  p <- modified_workbook(list(list(row = sheet$header_row, col = col, value = "TAC periodo")))
  expect_error(read_schedule_sheet(p), "'TAC period'")
  expect_length(schedule_required_headers(), 10)
})
