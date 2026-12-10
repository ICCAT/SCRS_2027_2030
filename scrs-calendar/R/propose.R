# Propose change-log rows from an edited copy of the schedule spreadsheet.
#
# Workflow: someone edits the calendar directly in Excel (usually a copy of
# output/assessment_schedule_tracked.xlsx, which shows the current calendar),
# and propose_changes() turns the differences into rows for
# data/calendar_changes.csv, so the edit stays traceable.

#' Column order of the change log.
#'
#' @return Character vector of change-log column names.
change_log_columns <- function() {
  c("change_id", "date", "action", "stock", "from_year", "from_code",
    "to_year", "to_code", "reason", "requested_by", "rec_defined")
}

#' Next free change ids after the ones already in the log.
#'
#' Ids follow the convention "C" + three digits (an optional suffix such as
#' "-BSH-N" is ignored when finding the highest number).
#'
#' @param existing Character vector of change ids already used.
#' @param n Number of new ids needed.
#' @return Character vector of `n` ids, e.g. c("C006", "C007").
next_change_ids <- function(existing, n) {
  if (n == 0) return(character(0))
  nums <- suppressWarnings(as.integer(sub("^C(\\d+).*$", "\\1",
                                          existing[grepl("^C\\d+", existing)])))
  start <- if (length(nums) == 0) 1L else max(nums) + 1L
  sprintf("C%03d", start + seq_len(n) - 1L)
}

#' Compare two calendars and express the difference as change-log rows.
#'
#' Entries are matched on (stock, year, code). Within each stock: a stock-year
#' that loses exactly one entry and gains exactly one becomes a `recode`; the
#' remaining lost and gained entries with the same code become `move`s (paired
#' by nearest year); what is left becomes `remove` or `add`. An entry kept with
#' a different `rec_defined` flag becomes a `recode` with the same code.
#' Rows are ordered remove, recode, move, add, so that applying them with
#' apply_changes() to `current` reproduces `edited`. Changes to the
#' `conditional` flag (the "*" in a cell) cannot be expressed in the change log
#' and are returned separately in attribute "conditional_changes".
#'
#' @param current Entries data.frame of the current calendar (base + log).
#' @param edited Entries data.frame read from the edited spreadsheet.
#' @return data.frame with columns action, stock, from_year, from_code,
#'   to_year, to_code, rec_defined (logical, NA = keep).
diff_entries <- function(current, edited) {
  key <- function(d) paste(d$stock, d$year, d$code, sep = "\r")
  kc <- key(current); ke <- key(edited)
  lost <- current[!kc %in% ke, , drop = FALSE]
  gained <- edited[!ke %in% kc, , drop = FALSE]
  rows <- list()
  add_row <- function(action, stock, fy, fc, ty, tc, rd) {
    rows[[length(rows) + 1]] <<- data.frame(
      action = action, stock = stock, from_year = fy, from_code = fc,
      to_year = ty, to_code = tc, rec_defined = rd, stringsAsFactors = FALSE)
  }

  # Kept entries whose rec_defined flag changed
  both <- merge(current, edited, by = c("stock", "year", "code"),
                suffixes = c(".cur", ".new"))
  flag <- both[both$rec_defined.cur != both$rec_defined.new, , drop = FALSE]
  for (i in seq_len(nrow(flag))) {
    add_row("recode", flag$stock[i], flag$year[i], flag$code[i],
            NA_integer_, NA_character_, flag$rec_defined.new[i])
  }
  conditional <- both[both$conditional.cur != both$conditional.new,
                      c("stock", "year", "code"), drop = FALSE]

  # Same stock-year: one lost + one gained = recode
  lk <- paste(lost$stock, lost$year); gk <- paste(gained$stock, gained$year)
  for (sy in intersect(unique(lk), unique(gk))) {
    if (sum(lk == sy) == 1 && sum(gk == sy) == 1) {
      l <- lost[lk == sy, ]; g <- gained[gk == sy, ]
      add_row("recode", l$stock, l$year, l$code, NA_integer_, g$code,
              if (g$rec_defined != l$rec_defined) g$rec_defined else NA)
      lost <- lost[lk != sy, , drop = FALSE]; lk <- lk[lk != sy]
      gained <- gained[gk != sy, , drop = FALSE]; gk <- gk[gk != sy]
    }
  }

  # Same stock and code in different years = move (nearest years first)
  moves <- list()
  for (st in intersect(lost$stock, gained$stock)) {
    for (cd in intersect(lost$code[lost$stock == st], gained$code[gained$stock == st])) {
      li <- which(lost$stock == st & lost$code == cd)
      gi <- which(gained$stock == st & gained$code == cd)
      while (length(li) > 0 && length(gi) > 0) {
        d <- abs(outer(lost$year[li], gained$year[gi], "-"))
        w <- which(d == min(d), arr.ind = TRUE)[1, ]
        l <- li[w[1]]; g <- gi[w[2]]
        moves[[length(moves) + 1]] <- c(l, g)
        li <- li[-w[1]]; gi <- gi[-w[2]]
      }
    }
  }
  used_l <- vapply(moves, `[`, 0L, 1); used_g <- vapply(moves, `[`, 0L, 2)
  for (r in which(!seq_len(nrow(lost)) %in% used_l)) {
    add_row("remove", lost$stock[r], lost$year[r], lost$code[r],
            NA_integer_, NA_character_, NA)
  }
  for (m in moves) {
    l <- lost[m[1], ]; g <- gained[m[2], ]
    add_row("move", l$stock, l$year, l$code, g$year, NA_character_,
            if (g$rec_defined != l$rec_defined) g$rec_defined else NA)
  }
  for (r in which(!seq_len(nrow(gained)) %in% used_g)) {
    add_row("add", gained$stock[r], NA_integer_, NA_character_,
            gained$year[r], gained$code[r], if (gained$rec_defined[r]) TRUE else NA)
  }

  out <- if (length(rows)) do.call(rbind, rows) else data.frame(
    action = character(0), stock = character(0), from_year = integer(0),
    from_code = character(0), to_year = integer(0), to_code = character(0),
    rec_defined = logical(0), stringsAsFactors = FALSE)
  out <- out[order(match(out$action, c("remove", "recode", "move", "add"))), , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "conditional_changes") <- conditional
  out
}

#' Propose change-log rows from an edited spreadsheet.
#'
#' Reads the edited workbook, compares it with the current calendar (base
#' spreadsheet plus change log) and returns ready-to-append change-log rows
#' with new ids. The proposal is checked by applying it to the current
#' calendar: the result must equal the edited calendar.
#'
#' @param edited_path Path to the edited .xlsx (same layout as the base).
#' @param base_path Path to the base spreadsheet.
#' @param changes Change log already applied (from read_changes()).
#' @param codes,stocks Code and stock tables (data/codes.csv, data/stocks.csv).
#' @param date Date written in the new rows (default: today).
#' @param requested_by Text for the requested_by column.
#' @param reason Text for the reason column.
#' @return data.frame in change-log column order (character columns, "" for
#'   blank), possibly with zero rows.
propose_changes <- function(edited_path, base_path, changes, codes, stocks,
                            date = format(Sys.Date()), requested_by = "",
                            reason = "TODO: give the reason") {
  current <- apply_changes(parse_entries(read_schedule_sheet(base_path), codes, stocks),
                           changes, codes, stocks)
  edited <- parse_entries(read_schedule_sheet(edited_path), codes, stocks)
  d <- diff_entries(current, edited)

  # Self-check: applying the proposal to the current calendar gives the edit.
  if (nrow(d) > 0) {
    trial <- d
    trial$change_id <- sprintf("P%03d", seq_len(nrow(d)))
    after <- apply_changes(current, trial, codes, stocks)
    k <- function(x) sort(paste(x$stock, x$year, x$code, x$rec_defined))
    if (!identical(k(after), k(edited))) {
      stop("Internal check failed: the proposed rows do not reproduce the edited file.",
           call. = FALSE)
    }
  }
  cond <- attr(d, "conditional_changes")
  if (nrow(cond) > 0) {
    warning(sprintf(paste0("The conditional mark (*) changed in %d cell(s) (%s); ",
                           "the change log cannot record this, edit the base file instead."),
                    nrow(cond), paste(cond$stock, cond$year, cond$code, collapse = "; ")),
            call. = FALSE)
  }

  blank <- function(x) ifelse(is.na(x), "", as.character(x))
  data.frame(
    change_id = next_change_ids(changes$change_id, nrow(d)),
    date = rep(date, nrow(d)),
    action = d$action, stock = d$stock,
    from_year = blank(d$from_year), from_code = blank(d$from_code),
    to_year = blank(d$to_year), to_code = blank(d$to_code),
    reason = rep(reason, nrow(d)), requested_by = rep(requested_by, nrow(d)),
    rec_defined = ifelse(is.na(d$rec_defined), "", ifelse(d$rec_defined, "TRUE", "FALSE")),
    stringsAsFactors = FALSE)[, change_log_columns()]
}

#' Write change-log rows as CSV (UTF-8, LF line endings, all fields quoted
#' only when needed).
#'
#' @param rows data.frame from propose_changes().
#' @param path Output path.
#' @param append If TRUE, append the rows (without header) to an existing log.
#' @return `path`, invisibly.
write_change_rows <- function(rows, path, append = FALSE) {
  q <- function(x) {
    x <- as.character(x)
    need <- grepl('[",\n]', x)
    x[need] <- paste0('"', gsub('"', '""', x[need]), '"')
    x
  }
  lines <- if (nrow(rows)) apply(rows[, change_log_columns()], 1,
                                 function(r) paste(q(r), collapse = ",")) else character(0)
  if (append) {
    old <- readBin(path, "raw", file.info(path)$size)
    if (length(old) && old[length(old)] != as.raw(10)) lines <- c("", lines)
    con <- file(path, open = "ab")
  } else {
    lines <- c(paste(change_log_columns(), collapse = ","), lines)
    con <- file(path, open = "wb")
  }
  on.exit(close(con))
  if (length(lines)) writeBin(charToRaw(enc2utf8(paste0(paste(lines, collapse = "\n"), "\n"))), con)
  invisible(path)
}
