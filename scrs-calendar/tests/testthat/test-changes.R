codes <- read_csv_utf8(fixture_input("codes.csv"))
stocks <- read_csv_utf8(fixture_input("stocks.csv"))
sheet <- read_schedule_sheet(fixture_input("assessment_schedule_v1.xlsx"))
entries <- parse_entries(sheet, codes, stocks)

mk_changes <- function(...) {
  rows <- list(...)
  cols <- c("change_id", "date", "action", "stock", "from_year", "from_code",
            "to_year", "to_code", "reason", "requested_by", "rec_defined")
  out <- do.call(rbind, lapply(rows, function(r) {
    d <- setNames(as.list(rep(NA, length(cols))), cols)
    d[names(r)] <- r
    as.data.frame(d, stringsAsFactors = FALSE)
  }))
  out$from_year <- as.integer(out$from_year)
  out$to_year <- as.integer(out$to_year)
  out$rec_defined <- as.logical(out$rec_defined)
  out$from_code <- as.character(out$from_code)
  out$to_code <- as.character(out$to_code)
  out
}

# Synthetic base: two stocks, known codes.
st <- data.frame(stock = c("AAA", "BBB"), species_group = c("G1", "G2"),
                 stringsAsFactors = FALSE)
cd <- data.frame(code = c("SA", "SA upd", "OM rec", "MP adoption"),
                 kind = c("assessment", "assessment", "mse", "mse"),
                 stringsAsFactors = FALSE)
base <- data.frame(
  stock = c("AAA", "AAA", "BBB", "BBB"),
  species_group = c("G1", "G1", "G2", "G2"),
  year = c(2027L, 2028L, 2027L, 2027L),
  code = c("SA", "SA upd", "SA", "MP adoption"),
  kind = c("assessment", "assessment", "assessment", "mse"),
  rec_defined = c(TRUE, FALSE, FALSE, FALSE),
  conditional = c(TRUE, FALSE, FALSE, TRUE),
  stringsAsFactors = FALSE)

test_that("real change log reproduces the expected calendar", {
  ch <- read_changes(fixture_input("calendar_changes.csv"))
  expect_type(ch$from_year, "integer")
  expect_type(ch$rec_defined, "logical")
  validate_changes(ch, stocks, codes)
  out <- apply_changes(entries, ch, codes, stocks)
  expect_equal(nrow(out), 169)
  expect_equal(names(out), names(entries))
  for (s in c("BSH-N", "BSH-S")) {
    e <- out[out$stock == s & out$year == 2027, ]
    expect_equal(e$code, "OM rec")
    expect_equal(e$kind, "mse")
  }
  expect_equal(sum(out$kind == "assessment" & out$year >= 2027), 22)
})

test_that("recode changes code, keeps year, conditional and rec_defined", {
  ch <- mk_changes(list(change_id = "c1", action = "recode", stock = "AAA",
                        from_year = 2027, from_code = "SA", to_code = "OM rec"))
  out <- apply_changes(base, ch, cd, st)
  e <- out[out$stock == "AAA" & out$year == 2027, ]
  expect_equal(e$code, "OM rec")
  expect_equal(e$kind, "mse")
  expect_true(e$conditional)
  expect_true(e$rec_defined)
  expect_equal(nrow(out), 4)
})

test_that("recode with a different to_year is an error naming the change", {
  ch <- mk_changes(list(change_id = "c-bad", action = "recode", stock = "AAA",
                        from_year = 2027, from_code = "SA", to_year = 2028, to_code = "SA upd"))
  expect_error(apply_changes(base, ch, cd, st), "c-bad")
})

test_that("move changes year, blank to_code keeps code, moved entry goes last", {
  ch <- mk_changes(list(change_id = "m1", action = "move", stock = "AAA",
                        from_year = 2027, from_code = "SA", to_year = 2028))
  out <- apply_changes(base, ch, cd, st)
  a <- out[out$stock == "AAA", ]
  expect_equal(a$year, c(2028L, 2028L))
  expect_equal(a$code, c("SA upd", "SA"))
  expect_true(a$rec_defined[2])
})

test_that("move with new code and explicit rec_defined", {
  ch <- mk_changes(list(change_id = "m2", action = "move", stock = "AAA",
                        from_year = 2027, from_code = "SA", to_year = 2029,
                        to_code = "SA upd", rec_defined = FALSE))
  out <- apply_changes(base, ch, cd, st)
  e <- out[out$stock == "AAA" & out$year == 2029, ]
  expect_equal(e$code, "SA upd")
  expect_false(e$rec_defined)
  expect_true(e$conditional)
})

test_that("remove deletes the entry", {
  ch <- mk_changes(list(change_id = "r1", action = "remove", stock = "BBB",
                        from_year = 2027, from_code = "MP adoption"))
  out <- apply_changes(base, ch, cd, st)
  expect_equal(nrow(out), 3)
  expect_false("MP adoption" %in% out$code)
})

test_that("add creates entry with species_group from stocks, last in its stock-year", {
  ch <- mk_changes(list(change_id = "a1", action = "add", stock = "BBB",
                        to_year = 2027, to_code = "OM rec", rec_defined = TRUE))
  out <- apply_changes(base, ch, cd, st)
  b <- out[out$stock == "BBB", ]
  expect_equal(b$code, c("SA", "MP adoption", "OM rec"))
  e <- b[3, ]
  expect_equal(e$species_group, "G2")
  expect_equal(e$kind, "mse")
  expect_false(e$conditional)
  expect_true(e$rec_defined)
  ch2 <- mk_changes(list(change_id = "a2", action = "add", stock = "AAA",
                         to_year = 2030, to_code = "SA"))
  e2 <- apply_changes(base, ch2, cd, st)
  e2 <- e2[e2$year == 2030, ]
  expect_false(e2$rec_defined)
})

test_that("stock order follows stocks.csv", {
  st2 <- st[2:1, ]
  out <- apply_changes(base, mk_changes(list(change_id = "x", action = "add", stock = "AAA",
                                             to_year = 2030, to_code = "SA")), cd, st2)
  expect_equal(unique(out$stock), c("BBB", "AAA"))
})

test_that("changes apply in file order", {
  ch <- mk_changes(
    list(change_id = "o1", action = "move", stock = "AAA", from_year = 2027,
         from_code = "SA", to_year = 2031),
    list(change_id = "o2", action = "recode", stock = "AAA", from_year = 2031,
         from_code = "SA", to_code = "OM rec"))
  out <- apply_changes(base, ch, cd, st)
  expect_equal(out$code[out$year == 2031], "OM rec")
})

test_that("no match, ambiguous match, duplicate add, unknown action error with change_id", {
  nomatch <- mk_changes(list(change_id = "e-none", action = "remove", stock = "AAA",
                             from_year = 1999, from_code = "SA"))
  expect_error(apply_changes(base, nomatch, cd, st), "e-none")
  dup <- rbind(base, base[1, ])
  amb <- mk_changes(list(change_id = "e-two", action = "remove", stock = "AAA",
                         from_year = 2027, from_code = "SA"))
  expect_error(apply_changes(dup, amb, cd, st), "e-two")
  dadd <- mk_changes(list(change_id = "e-dup", action = "add", stock = "AAA",
                          to_year = 2027, to_code = "SA"))
  expect_error(apply_changes(base, dadd, cd, st), "e-dup")
  unk <- mk_changes(list(change_id = "e-act", action = "delete", stock = "AAA",
                         from_year = 2027, from_code = "SA"))
  expect_error(apply_changes(base, unk, cd, st), "e-act")
})

test_that("validate_changes rejects unknown stock, unknown code, missing fields, unknown action", {
  bad_stock <- mk_changes(list(change_id = "v-stock", action = "remove", stock = "ZZZ",
                               from_year = 2027, from_code = "SA"))
  expect_error(validate_changes(bad_stock, st, cd), "v-stock")
  bad_code <- mk_changes(list(change_id = "v-code", action = "add", stock = "AAA",
                              to_year = 2027, to_code = "NOPE"))
  expect_error(validate_changes(bad_code, st, cd), "v-code")
  no_to <- mk_changes(list(change_id = "v-to", action = "add", stock = "AAA",
                           to_code = "SA"))
  expect_error(validate_changes(no_to, st, cd), "v-to")
  no_from <- mk_changes(list(change_id = "v-from", action = "remove", stock = "AAA"))
  expect_error(validate_changes(no_from, st, cd), "v-from")
  unk <- mk_changes(list(change_id = "v-act", action = "delete", stock = "AAA"))
  expect_error(validate_changes(unk, st, cd), "v-act")
  expect_silent(validate_changes(mk_changes(list(change_id = "ok", action = "remove",
    stock = "AAA", from_year = 2027, from_code = "SA")), st, cd))
})

test_that("recode keeps the entry's position within its stock-year", {
  b2 <- base[c(3, 4), ]   # BBB 2027: SA then MP adoption
  ch <- mk_changes(list(change_id = "rp", action = "recode", stock = "BBB",
                        from_year = 2027, from_code = "SA", to_code = "OM rec"))
  out <- apply_changes(b2, ch, cd, st)
  expect_equal(out$code, c("OM rec", "MP adoption"))
})

test_that("move and recode that would duplicate an existing entry error with the change_id", {
  b3 <- rbind(base, data.frame(stock = "AAA", species_group = "G1", year = 2028L,
                               code = "SA", kind = "assessment", rec_defined = FALSE,
                               conditional = FALSE, stringsAsFactors = FALSE))
  mv <- mk_changes(list(change_id = "d-move", action = "move", stock = "AAA",
                        from_year = 2027, from_code = "SA", to_year = 2028))
  expect_error(apply_changes(b3, mv, cd, st), "d-move")
  rc <- mk_changes(list(change_id = "d-recode", action = "recode", stock = "AAA",
                        from_year = 2028, from_code = "SA upd", to_code = "SA"))
  expect_error(apply_changes(b3, rc, cd, st), "d-recode")
})

test_that("duplicate change_id is an error naming it", {
  ch <- mk_changes(
    list(change_id = "same", action = "remove", stock = "AAA", from_year = 2027, from_code = "SA"),
    list(change_id = "same", action = "remove", stock = "AAA", from_year = 2028, from_code = "SA upd"))
  expect_error(validate_changes(ch, st, cd), "same")
})

test_that("move to the same year is rejected with a hint to use recode", {
  ch <- mk_changes(list(change_id = "m-same", action = "move", stock = "AAA",
                        from_year = 2027, from_code = "SA", to_year = 2027, to_code = "SA upd"))
  expect_error(apply_changes(base, ch, cd, st), "m-same.*recode")
})

csv_header <- "change_id,date,action,stock,from_year,from_code,to_year,to_code,reason,requested_by,rec_defined"
write_raw <- function(bytes) {
  p <- tempfile(fileext = ".csv")
  writeBin(bytes, p)
  p
}

test_that("a change log with BOM and CRLF line endings reads correctly", {
  txt <- paste0("﻿", csv_header, "\r\n",
                'x1,2026-12-05,move,AAA,2027,SA,2028,,"why, ok",me,true\r\n',
                "x2,2026-12-05,remove,BBB,2027,SA,,,,me,\r\n")
  ch <- read_changes(write_raw(charToRaw(enc2utf8(txt))))
  expect_equal(names(ch)[1], "change_id")
  expect_equal(ch$change_id, c("x1", "x2"))
  expect_equal(ch$from_year, c(2027L, 2027L))
  expect_equal(ch$reason[1], "why, ok")
  expect_equal(ch$rec_defined, c(TRUE, NA))
})

test_that("a semicolon-separated change log gives the clear error", {
  txt <- paste(gsub(",", ";", csv_header), "x1;2026-12-05;remove;AAA;2027;SA;;;;me;", sep = "\n")
  expect_error(read_changes(write_raw(charToRaw(txt))),
               "CSV UTF-8 with comma separators.*semicolons")
  expect_error(read_changes(write_raw(charToRaw(txt))), "change_id")
})

test_that("rec_defined accepts any case of TRUE/FALSE and rejects other values", {
  mk <- function(v) write_raw(charToRaw(paste(csv_header,
    sprintf("x1,2026-12-05,remove,AAA,2027,SA,,,,me,%s", v), sep = "\n")))
  expect_equal(read_changes(mk("False"))$rec_defined, FALSE)
  expect_equal(read_changes(mk("TRUE"))$rec_defined, TRUE)
  expect_error(read_changes(mk("yes")), "x1")
})

test_that("files that are not valid UTF-8 error with the file name", {
  bad <- c(charToRaw(paste0(csv_header, "\nx1,d,remove,AAA,2027,SA,,,")), as.raw(c(0xE9, 0x0A)))
  p <- write_raw(bad)
  expect_error(read_changes(p), basename(p), fixed = TRUE)
  expect_error(read_csv_utf8(p), basename(p), fixed = TRUE)
})

test_that("normalise_number_text converts only plain integers", {
  expect_equal(normalise_number_text(c("2027.0", "2027", "1e3", "85000", "1.5", "", NA)),
               c("2027", "2027", "1e3", "85000", "1.5", NA, NA))
})
