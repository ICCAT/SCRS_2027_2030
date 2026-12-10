#' Read the base schedule spreadsheet (sheet 1).
#'
#' Keeps absolute row/column positions. Finds the header row (first row in
#' 1..29 whose column C equals 2000), year columns (C..AI), stock rows
#' (column B below the header until the first blank, SBT excluded) and the
#' other columns by exact header text (columns 36..79). Stops when one of the
#' required headers (see `schedule_required_headers()`) is missing.
#'
#' @param path Path to the .xlsx file (never modified).
#' @return A list with `header_row`, `year_cols` (named by year),
#'   `stock_rows` (named by stock), `stock_codes` (every stock label in column B,
#'   SBT excluded, duplicates kept), `header_cols` (named by header text),
#'   `cells` (character matrix of raw values, absolute positions) and
#'   `fills` (character matrix of fill colours, NA when none).
read_schedule_sheet <- function(path) {
  wb <- openxlsx::loadWorkbook(path)
  df <- openxlsx::read.xlsx(wb, sheet = 1, colNames = FALSE,
                            skipEmptyRows = FALSE, skipEmptyCols = FALSE)
  cells <- as.matrix(df)
  dimnames(cells) <- NULL
  mode(cells) <- "character"

  fills <- matrix(NA_character_, nrow = nrow(cells), ncol = ncol(cells))
  for (obj in wb$styleObjects) {
    if (!identical(obj$sheet, names(wb)[1])) next
    fg <- obj$style$fill$fillFg
    # Fill colour is stored as a named string; the name is " rgb" (note the space)
    if (is.null(fg) || length(fg) != 1 || !grepl("rgb", names(fg))) next
    rgb <- fg[[1]]
    ok <- obj$rows <= nrow(fills) & obj$cols <= ncol(fills)
    fills[cbind(obj$rows[ok], obj$cols[ok])] <- unname(rgb)
  }

  col_c <- suppressWarnings(as.numeric(cells[seq_len(min(29, nrow(cells))), 3]))
  header_row <- which(col_c == 2000)[1]
  if (is.na(header_row)) stop("Header row (column C == 2000) not found in rows 1..29")

  year_cols <- 3:35
  names(year_cols) <- as.character(as.integer(as.numeric(cells[header_row, year_cols])))

  stock_rows <- integer(0)
  stock_codes <- character(0)
  r <- header_row + 1
  while (r <= nrow(cells) && !is.na(cells[r, 2]) && nzchar(trimws(cells[r, 2]))) {
    code <- trimws(cells[r, 2])
    if (code != "SBT") {
      stock_codes <- c(stock_codes, code)
      stock_rows[code] <- r
    }
    r <- r + 1
  }

  hc_idx <- 36:min(79, ncol(cells))
  htext <- trimws(cells[header_row, hc_idx])
  keep <- !is.na(htext) & !duplicated(htext)
  header_cols <- hc_idx[keep]
  names(header_cols) <- htext[keep]

  missing <- setdiff(schedule_required_headers(), names(header_cols))
  if (length(missing) > 0) {
    stop(sprintf("Spreadsheet '%s': header(s) not found in row %d (columns 36..79): %s",
                 basename(path), header_row, paste(sprintf("'%s'", missing), collapse = ", ")),
         call. = FALSE)
  }

  list(header_row = header_row, year_cols = year_cols, stock_rows = stock_rows,
       stock_codes = stock_codes, header_cols = header_cols, cells = cells,
       fills = fills)
}

#' Header names the base spreadsheet must contain.
#'
#' @return A character vector of the ten required header texts.
schedule_required_headers <- function() {
  c("Recommendations", "TAC period", "TAC/Catch Limit/Landing limit(t)",
    "next TAC revision", "last assessment", "MSE", "Note", "MP adoption",
    "ECP adoption", "previous rec/TACyr/TAC")
}

#' Check that the stocks in the spreadsheet and in stocks.csv agree.
#'
#' Errors for a stock listed twice in the sheet, a sheet stock (SBT excluded)
#' missing from `stocks$stock`, and a `stocks$stock` row missing from the sheet.
#' The messages name the stocks.
#'
#' @param sheet Result of [read_schedule_sheet()].
#' @param stocks Stock table (column `stock`).
#' @return Invisibly `TRUE`; called for its error side effect.
check_stock_set <- function(sheet, stocks) {
  codes <- sheet$stock_codes
  dup <- unique(codes[duplicated(codes)])
  if (length(dup) > 0) {
    stop(sprintf("Spreadsheet lists stock(s) more than once: %s", paste(dup, collapse = ", ")),
         call. = FALSE)
  }
  extra <- setdiff(codes, stocks$stock)
  if (length(extra) > 0) {
    stop(sprintf("Stock(s) in the spreadsheet but missing from stocks.csv: %s",
                 paste(extra, collapse = ", ")), call. = FALSE)
  }
  absent <- setdiff(stocks$stock, codes)
  if (length(absent) > 0) {
    stop(sprintf("Stock(s) in stocks.csv but missing from the spreadsheet: %s",
                 paste(absent, collapse = ", ")), call. = FALSE)
  }
  invisible(TRUE)
}

#' Parse the year grid into entry records (before changes).
#'
#' @param sheet Result of [read_schedule_sheet()].
#' @param codes data.frame from codes.csv (`raw_code`, `code`, `kind`).
#' @param stocks data.frame from stocks.csv (`stock`, `species_group`).
#' @return A data.frame with `stock, species_group, year, code, kind,
#'   rec_defined, conditional`, ordered by stock row, year, part order.
#'   Stops with an error naming stock, year and text for an unknown code, and
#'   first runs [check_stock_set()].
parse_entries <- function(sheet, codes, stocks) {
  check_stock_set(sheet, stocks)
  out <- list()
  for (stock in names(sheet$stock_rows)) {
    r <- sheet$stock_rows[[stock]]
    group <- stocks$species_group[match(stock, stocks$stock)]
    for (yc in seq_along(sheet$year_cols)) {
      col <- sheet$year_cols[[yc]]
      year <- as.integer(names(sheet$year_cols)[yc])
      cell <- sheet$cells[r, col]
      if (is.na(cell) || !nzchar(trimws(cell))) next
      yellow <- identical(sheet$fills[r, col], "FFFFFF00") && year >= 2027
      for (part in trimws(strsplit(cell, "/", fixed = TRUE)[[1]])) {
        conditional <- grepl("*", part, fixed = TRUE) && endsWith(part, "*")
        if (conditional) part <- trimws(sub("\\*$", "", part))
        i <- match(part, codes$raw_code)
        if (is.na(i)) {
          stop(sprintf("Unknown code in spreadsheet: stock %s, year %d, text '%s'",
                       stock, year, part), call. = FALSE)
        }
        out[[length(out) + 1]] <- data.frame(
          stock = stock, species_group = group, year = year,
          code = codes$code[i], kind = codes$kind[i],
          rec_defined = yellow, conditional = conditional,
          stringsAsFactors = FALSE)
      }
    }
  }
  do.call(rbind, out)
}

#' Parse the per-stock measure columns.
#'
#' Raw values are returned as read; only `recommendation` and `tac_period`
#' are text-cleaned with [clean_measure_text()].
#'
#' @param sheet Result of [read_schedule_sheet()].
#' @return A data.frame, one row per stock: `stock, recommendation,
#'   tac_period, tac, next_tac, last, mse, note, mp_adoption, ecp_adoption`.
parse_measures <- function(sheet) {
  get <- function(header) {
    col <- sheet$header_cols[header]
    if (is.na(col)) return(rep(NA_character_, length(sheet$stock_rows)))
    unname(sheet$cells[sheet$stock_rows, col])
  }
  data.frame(
    stock = names(sheet$stock_rows),
    recommendation = clean_measure_text(get("Recommendations")),
    tac_period = clean_measure_text(get("TAC period")),
    tac = get("TAC/Catch Limit/Landing limit(t)"),
    next_tac = get("next TAC revision"),
    last = get("last assessment"),
    mse = get("MSE"),
    note = get("Note"),
    mp_adoption = get("MP adoption"),
    ecp_adoption = get("ECP adoption"),
    stringsAsFactors = FALSE, row.names = NULL)
}
