#' Normalise numeric-looking text from the spreadsheet.
#'
#' Only text of the form `-?digits` optionally followed by `.0` ("2027.0") is converted to a plain
#' integer string ("2027"); other text (including "1e3") is kept; NA and blank
#' stay NA.
#'
#' @param x A character vector.
#' @return A character vector of the same length.
normalise_number_text <- function(x) {
  x <- trimws(as.character(x))
  x[!is.na(x) & x == ""] <- NA_character_
  is_int <- !is.na(x) & grepl("^-?[0-9]+(\\.0+)?$", x)
  x[is_int] <- format(as.numeric(x[is_int]), scientific = FALSE, trim = TRUE)
  x
}

#' Build the five dashboard datasets.
#'
#' @param entries Entries data.frame (after changes).
#' @param measures Output of `parse_measures()`.
#' @param stocks Data.frame from data/stocks.csv.
#' @param mse_stocks Data.frame from data/mse_stocks.csv.
#' @param issues Data.frame from data/open_issues.csv.
#' @return Named list with data.frames `entries`, `stocks`, `recs`, `issues`, `mse`.
build_datasets <- function(entries, measures, stocks, mse_stocks, issues) {
  entries_out <- entries[, c("stock", "species_group", "year", "code", "kind",
                             "rec_defined", "conditional")]
  entries_out$year <- as.integer(entries_out$year)
  rownames(entries_out) <- NULL

  stocks_out <- data.frame(
    stock = stocks$stock, name = stocks$name, species_group = stocks$species_group,
    order = seq_len(nrow(stocks)) - 1L, timing = stocks$timing_status,
    basis = stocks$timing_basis, stringsAsFactors = FALSE)

  nonblank <- function(x) {
    x <- as.character(x)
    !is.na(x) & trimws(x) != ""
  }
  m <- measures[match(stocks$stock, measures$stock), , drop = FALSE]
  m <- m[!is.na(m$stock), , drop = FALSE]
  mse_mp <- mse_stocks$mp_measure[match(m$stock, mse_stocks$stock)]
  mse_measure <- vapply(seq_len(nrow(m)), function(i) {
    parts <- c(m$mp_adoption[i], m$ecp_adoption[i])
    parts <- trimws(parts[nonblank(parts)])
    if (length(parts) > 0) return(paste(parts, collapse = " / "))
    if (nonblank(m$mse[i])) return(trimws(m$mse[i]))
    fb <- mse_mp[i]
    if (nonblank(fb) && trimws(fb) != intToUtf8(0x2014)) return(trimws(fb))
    NA_character_
  }, character(1))
  tac <- suppressWarnings(as.numeric(m$tac))
  recs_out <- data.frame(
    stock = m$stock,
    recommendation = m$recommendation,
    tac_period = normalise_number_text(m$tac_period),
    limit_t = tac,
    next_tac_revision = normalise_number_text(m$next_tac),
    mse_measure = mse_measure,
    stringsAsFactors = FALSE)
  rownames(recs_out) <- NULL

  issues_out <- data.frame(n = as.integer(issues$n), issue = issues$issue,
                           stringsAsFactors = FALSE)

  idx <- match(mse_stocks$stock, stocks$stock)
  mse_out <- data.frame(
    stock = mse_stocks$stock, name = stocks$name[idx],
    species_group = stocks$species_group[idx], mp_measure = mse_stocks$mp_measure,
    ecp = mse_stocks$ecp, status = mse_stocks$status, work = mse_stocks$work,
    stringsAsFactors = FALSE)

  list(entries = entries_out, stocks = stocks_out, recs = recs_out,
       issues = issues_out, mse = mse_out)
}

#' Serialise the datasets to a JSON string for the dashboard page.
#'
#' Arrays of objects, `null` for missing values, logicals as true/false,
#' no rounding, and every `</` escaped as `<\/`.
#'
#' @param ds Named list from `build_datasets()`.
#' @return A single JSON string.
datasets_to_json <- function(ds) {
  parts <- vapply(names(ds), function(nm) {
    as.character(jsonlite::toJSON(ds[[nm]], dataframe = "rows", auto_unbox = TRUE,
                                  na = "null", null = "null", digits = NA))
  }, character(1))
  js <- paste0("{", paste0('"', names(ds), '":', parts, collapse = ","), "}")
  gsub("</", "<\\/", js, fixed = TRUE)
}
