#' Describe one change as a comment line.
#'
#' @param ch A one-row data.frame from the change log.
#' @return A character string:
#'   "<change_id> (<date>): <action> <from_year> <from_code> -> <to_year> <to_code>. <reason>"
#'   (no from part for add, no to part for remove).
change_comment_line <- function(ch) {
  from <- sprintf("%d %s", ch$from_year, ch$from_code)
  to_year <- if (ch$action == "recode" && is.na(ch$to_year)) ch$from_year else ch$to_year
  to_code <- if (is.na(ch$to_code)) ch$from_code else ch$to_code
  to <- sprintf("%d %s", to_year, to_code)
  body <- switch(ch$action,
    add = sprintf("add %s", to),
    remove = sprintf("remove %s", from),
    sprintf("%s %s -> %s", ch$action, from, to))
  reason <- if (is.na(ch$reason)) "" else paste0(" ", ch$reason)
  date <- if (is.na(ch$date)) "" else ch$date
  sprintf("%s (%s): %s.%s", ch$change_id, date, body, reason)
}

#' Write a copy of the base workbook with every change applied and marked.
#'
#' The base file is only read. Changed cells get the new text (parts not
#' touched by any change keep their original spelling), a red medium border,
#' red bold font and a comment; vacated cells get a pink fill and red border;
#' cells whose post-change entries are `rec_defined` get a yellow fill. A
#' `Changes` sheet (replacing any existing one) holds the change log and a legend.
#'
#' @param base_path Path to the base .xlsx (never modified).
#' @param changes Change log data.frame from [read_changes()].
#' @param out_path Where to save the tracked workbook (directory is created).
#' @param codes Code table (`raw_code`, `code`, `kind`); required.
#' @param stocks Stock table (`stock`, `species_group`); required.
#' @return Invisibly `out_path`.
write_tracked_schedule <- function(base_path, changes, out_path,
                                   codes, stocks) {
  sheet <- read_schedule_sheet(base_path)
  before <- parse_entries(sheet, codes, stocks)
  after <- apply_changes(before, changes, codes, stocks)
  wb <- openxlsx::loadWorkbook(base_path)

  # Cells touched by changes and the (stock, year, code) triples that are new.
  to_year_of <- function(ch) if (is.na(ch$to_year)) ch$from_year else ch$to_year
  to_code_of <- function(ch) if (is.na(ch$to_code)) ch$from_code else ch$to_code
  key <- function(stock, year) paste(stock, year, sep = "|")
  touched <- character(0)
  vacated <- character(0)   # cells that lose an entry (move out / remove)
  targeted <- character(0)  # cells that receive a new or changed entry
  new_triples <- character(0)
  lines <- list()
  for (i in seq_len(nrow(changes))) {
    ch <- changes[i, ]
    cells <- character(0)
    if (ch$action != "add") {
      cells <- c(cells, key(ch$stock, ch$from_year))
      if (ch$action == "remove" ||
          (ch$action == "move" && to_year_of(ch) != ch$from_year)) {
        vacated <- union(vacated, key(ch$stock, ch$from_year))
      }
    }
    if (ch$action != "remove") {
      cells <- c(cells, key(ch$stock, to_year_of(ch)))
      targeted <- union(targeted, key(ch$stock, to_year_of(ch)))
      new_triples <- c(new_triples, paste(ch$stock, to_year_of(ch), to_code_of(ch), sep = "|"))
    }
    for (k in unique(cells)) lines[[k]] <- c(lines[[k]], change_comment_line(ch))
    touched <- union(touched, cells)
  }

  red <- "#C00000"
  st_target <- openxlsx::createStyle(
    fontColour = red, textDecoration = "bold",
    border = "TopBottomLeftRight", borderColour = red, borderStyle = "medium")
  st_yellow <- openxlsx::createStyle(fgFill = "#FFFF00")
  st_white <- openxlsx::createStyle(fgFill = "#FFFFFF")
  st_vacated <- openxlsx::createStyle(
    fgFill = "#FFC7CE", border = "TopBottomLeftRight",
    borderColour = red, borderStyle = "medium")

  for (k in touched) {
    parts <- strsplit(k, "|", fixed = TRUE)[[1]]
    stock <- parts[1]; year <- as.integer(parts[2])
    if (!stock %in% names(sheet$stock_rows) || !as.character(year) %in% names(sheet$year_cols)) {
      stop(sprintf("Tracked workbook: no cell for stock %s, year %d", stock, year), call. = FALSE)
    }
    row <- sheet$stock_rows[[stock]]
    col <- sheet$year_cols[[as.character(year)]]

    # Original raw parts of the cell (spelling kept for untouched entries).
    raw_cell <- sheet$cells[row, col]
    raw_parts <- character(0)
    if (!is.na(raw_cell) && nzchar(trimws(raw_cell))) {
      raw_parts <- trimws(strsplit(raw_cell, "/", fixed = TRUE)[[1]])
    }
    raw_code <- codes$code[match(trimws(sub("\\*$", "", raw_parts)), codes$raw_code)]
    raw_used <- rep(FALSE, length(raw_parts))

    ent <- after[after$stock == stock & after$year == year, , drop = FALSE]
    texts <- character(0)
    for (j in seq_len(nrow(ent))) {
      is_new <- paste(stock, year, ent$code[j], sep = "|") %in% new_triples
      txt <- ent$code[j]
      if (!is_new) {
        m <- which(!raw_used & raw_code == ent$code[j])
        if (length(m) > 0) {
          raw_used[m[1]] <- TRUE
          txt <- trimws(sub("\\*$", "", raw_parts[m[1]]))
        }
      }
      if (ent$conditional[j]) txt <- paste0(txt, "*")
      texts <- c(texts, txt)
    }
    new_text <- if (length(texts) == 0) NA_character_ else paste(texts, collapse = "/")
    openxlsx::writeData(wb, 1, new_text, startCol = col, startRow = row, colNames = FALSE)

    is_vacated <- k %in% vacated || length(texts) == 0
    is_target <- k %in% targeted
    # Target style first (red bold + border), then yellow, then pink so that
    # a vacated cell is pink even when it also holds a rec_defined entry.
    if (is_target || !is_vacated) {
      openxlsx::addStyle(wb, 1, st_target, rows = row, cols = col, stack = TRUE)
    }
    if (!is_vacated && any(ent$rec_defined)) {
      openxlsx::addStyle(wb, 1, st_yellow, rows = row, cols = col, stack = TRUE)
    }
    # Originally yellow (rec_defined, 2027 on) but no longer: explicit white.
    if (!is_vacated && !any(ent$rec_defined) && year >= 2027 &&
        identical(sheet$fills[row, col], "FFFFFF00")) {
      openxlsx::addStyle(wb, 1, st_white, rows = row, cols = col, stack = TRUE)
    }
    if (is_vacated) {
      openxlsx::addStyle(wb, 1, st_vacated, rows = row, cols = col, stack = TRUE)
    }
    comment <- openxlsx::createComment(
      paste(lines[[k]], collapse = "\n"), author = "calendar_changes.csv",
      visible = FALSE, width = 6, height = 2 + length(lines[[k]]))
    openxlsx::writeComment(wb, 1, comment, col = col, row = row)
  }

  # Change log sheet plus legend.
  if ("Changes" %in% names(wb)) openxlsx::removeWorksheet(wb, "Changes")
  openxlsx::addWorksheet(wb, "Changes")
  openxlsx::writeData(wb, "Changes", changes, headerStyle = openxlsx::createStyle(textDecoration = "bold"))
  openxlsx::setColWidths(wb, "Changes", cols = seq_len(ncol(changes)), widths = "auto")
  legend <- paste("Legend: red bold text with red border = cell changed by calendar_changes.csv",
                  "(see the cell comment); pink fill with red border = cell vacated;",
                  paste0("yellow fill = recommendation defined (rec_defined); white fill = recommendation no longer defined. Base file: ",
                         basename(base_path), " (unchanged)."))
  openxlsx::writeData(wb, "Changes", legend, startRow = nrow(changes) + 3, colNames = FALSE)

  dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)
  openxlsx::saveWorkbook(wb, out_path, overwrite = TRUE)
  invisible(out_path)
}
