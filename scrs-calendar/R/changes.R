#' Stop with an error message that names the change.
#'
#' @param id The change_id.
#' @param msg Message text.
#' @return Does not return; signals an error.
change_fail <- function(id, msg) stop(sprintf("Change '%s': %s", id, msg), call. = FALSE)

#' Read the change log.
#'
#' @param path Path to `calendar_changes.csv`.
#' @return A data.frame with the change log columns; `from_year` and `to_year`
#'   are integer, `rec_defined` is logical (NA when blank), the other columns
#'   are character (NA when blank).
read_changes <- function(path) {
  # Tolerance for CSVs saved by Excel with CRLF line endings (or stray CRs):
  # strip all carriage returns before parsing so they cannot split records.
  raw <- readBin(path, "raw", file.size(path))
  raw <- raw[raw != as.raw(13)]
  txt <- rawToChar(raw)
  Encoding(txt) <- "UTF-8"
  stop_if_not_utf8(txt, path)
  txt <- sub("^\ufeff", "", txt)
  ch <- utils::read.csv(text = txt, stringsAsFactors = FALSE, na.strings = "",
                        check.names = FALSE, colClasses = "character")
  required <- c("change_id", "date", "action", "stock", "from_year", "from_code",
                "to_year", "to_code", "reason", "requested_by", "rec_defined")
  missing <- setdiff(required, names(ch))
  if (length(missing) > 0) {
    stop(sprintf(paste0("Change log '%s' lacks column(s): %s. Save it as CSV UTF-8 ",
                        "with comma separators (Excel in some locales uses semicolons)."),
                 basename(path), paste(missing, collapse = ", ")), call. = FALSE)
  }
  ch$from_year <- as.integer(ch$from_year)
  ch$to_year <- as.integer(ch$to_year)
  rd <- tolower(trimws(ch$rec_defined))
  bad <- !is.na(rd) & !rd %in% c("true", "false")
  if (any(bad)) {
    change_fail(ch$change_id[which(bad)[1]],
                sprintf("rec_defined must be TRUE, FALSE or blank, not '%s'",
                        ch$rec_defined[which(bad)[1]]))
  }
  ch$rec_defined <- ifelse(is.na(rd), NA, rd == "true")
  for (col in c("change_id", "action", "stock", "from_code", "to_code")) {
    ch[[col]] <- as.character(ch[[col]])
  }
  ch
}

#' Validate the change log against the stock and code tables.
#'
#' Checks, per change: known action, stock in `stocks$stock`, required fields
#' for the action (move/recode/remove: `from_year`, `from_code`; add:
#' `to_year`, `to_code`; move needs `to_year` different from `from_year`), that
#' every code given is in `codes$code`, and that `change_id` values are unique.
#' Stops at the first breach; the message names the change_id.
#'
#' @param changes Change log from [read_changes()].
#' @param stocks Stock table (column `stock`).
#' @param codes Code table (column `code`).
#' @return Invisibly `TRUE`; called for its error side effect.
validate_changes <- function(changes, stocks, codes) {
  actions <- c("move", "add", "remove", "recode")
  dup_id <- changes$change_id[duplicated(changes$change_id)]
  if (length(dup_id) > 0) {
    stop(sprintf("Duplicate change_id '%s' in the change log; each change needs a unique id.",
                 dup_id[1]), call. = FALSE)
  }
  for (i in seq_len(nrow(changes))) {
    ch <- changes[i, ]
    id <- ch$change_id
    if (is.na(ch$action) || !ch$action %in% actions) {
      change_fail(id, sprintf("unknown action '%s'", ch$action))
    }
    if (is.na(ch$stock) || !ch$stock %in% stocks$stock) {
      change_fail(id, sprintf("stock '%s' not in stocks.csv", ch$stock))
    }
    if (ch$action != "add" && (is.na(ch$from_year) || is.na(ch$from_code))) {
      change_fail(id, "from_year and from_code are required")
    }
    if (ch$action %in% c("add", "move") && is.na(ch$to_year)) {
      change_fail(id, "to_year is required")
    }
    if (ch$action == "add" && is.na(ch$to_code)) change_fail(id, "to_code is required")
    if (ch$action == "move" && ch$to_year == ch$from_year) {
      change_fail(id, "move to the same year; use recode to change the code")
    }
    for (col in c("from_code", "to_code")) {
      v <- ch[[col]]
      if (!is.na(v) && !v %in% codes$code) {
        change_fail(id, sprintf("%s '%s' not in codes.csv", col, v))
      }
    }
  }
  invisible(TRUE)
}

#' Apply the change log to the entries.
#'
#' Changes are applied in file order (see Global Constraints for semantics).
#' move/recode/remove need exactly one entry matching (stock, from_year,
#' from_code); add needs that no identical entry exists. `kind` is recomputed
#' from `codes`; `conditional` is kept for move/recode and FALSE for add;
#' `rec_defined` takes the change value when given, else is kept (move/recode)
#' or FALSE (add). Blank `to_code` keeps the code; for recode a blank `to_year`
#' means `from_year` and a different `to_year` is an error. A move or recode
#' whose target (stock, year, code) already exists is an error, like add. The
#' result is ordered by stock row in `stocks`, then year; entries that existed
#' keep their relative order, while entries changed by a `move` action and
#' added entries come last within their stock-year; a recoded entry keeps its
#' position.
#'
#' @param entries Entries from [parse_entries()].
#' @param changes Change log from [read_changes()].
#' @param codes Code table (`code`, `kind`).
#' @param stocks Stock table (`stock`, `species_group`) in display order.
#' @return A data.frame with the same columns as `entries`.
apply_changes <- function(entries, changes, codes, stocks) {
  validate_changes(changes, stocks, codes)
  kind_of <- function(code) codes$kind[match(code, codes$code)]
  out <- entries
  out$.seq <- seq_len(nrow(out))   # ordering key within a stock-year
  next_seq <- nrow(out) + 1L

  for (i in seq_len(nrow(changes))) {
    ch <- changes[i, ]
    id <- ch$change_id
    if (ch$action == "add") {
      dup <- out$stock == ch$stock & out$year == ch$to_year & out$code == ch$to_code
      if (any(dup)) change_fail(id, "add duplicates an existing entry")
      new <- data.frame(
        stock = ch$stock,
        species_group = stocks$species_group[match(ch$stock, stocks$stock)],
        year = ch$to_year, code = ch$to_code, kind = kind_of(ch$to_code),
        rec_defined = if (is.na(ch$rec_defined)) FALSE else ch$rec_defined,
        conditional = FALSE, .seq = next_seq, stringsAsFactors = FALSE)
      out <- rbind(out, new[, names(out)])
      next_seq <- next_seq + 1L
      next
    }
    hit <- which(out$stock == ch$stock & out$year == ch$from_year &
                   out$code == ch$from_code)
    if (length(hit) != 1L) {
      change_fail(id, sprintf("%d entries match (%s, %d, %s); exactly one required",
                       length(hit), ch$stock, ch$from_year, ch$from_code))
    }
    if (ch$action == "remove") {
      out <- out[-hit, , drop = FALSE]
      next
    }
    if (ch$action == "recode") {
      if (!is.na(ch$to_year) && ch$to_year != ch$from_year) {
        change_fail(id, "recode cannot change the year; use move")
      }
      to_year <- ch$from_year
    } else {
      to_year <- ch$to_year
    }
    to_code <- if (is.na(ch$to_code)) ch$from_code else ch$to_code
    clash <- out$stock == ch$stock & out$year == to_year & out$code == to_code
    clash[hit] <- FALSE
    if (any(clash)) {
      change_fail(id, sprintf("%s would duplicate an existing entry (%s, %d, %s)",
                              ch$action, ch$stock, to_year, to_code))
    }
    out$year[hit] <- to_year
    out$code[hit] <- to_code
    out$kind[hit] <- kind_of(to_code)
    if (!is.na(ch$rec_defined)) out$rec_defined[hit] <- ch$rec_defined
    if (ch$action == "move") {
      # A moved entry takes its place in the new year as if added (last).
      out$.seq[hit] <- next_seq
      next_seq <- next_seq + 1L
    }
  }

  # Order: stock row, year, then sequence (recode keeps its sequence).
  ord <- order(match(out$stock, stocks$stock), out$year, out$.seq)
  out <- out[ord, , drop = FALSE]
  out$.seq <- NULL
  rownames(out) <- NULL
  out
}
