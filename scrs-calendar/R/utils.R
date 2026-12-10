#' Locate the project root.
#'
#' Walks up from the working directory until a directory containing `run.R`
#' is found; falls back to the working directory when there is none.
#'
#' @param ... Path components appended to the project root.
#' @return A character path (project root joined with `...`).
project_path <- function(...) {
  dir <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
  root <- NULL
  repeat {
    if (file.exists(file.path(dir, "run.R"))) {
      root <- dir
      break
    }
    parent <- dirname(dir)
    if (identical(parent, dir)) break
    dir <- parent
  }
  if (is.null(root)) root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
  file.path(root, ...)
}

#' Stop when text is not valid UTF-8.
#'
#' @param x A character vector (lines or a single string).
#' @param path File name used in the message.
#' @return Invisibly `TRUE`; called for its error side effect.
stop_if_not_utf8 <- function(x, path) {
  if (!all(validUTF8(x))) {
    stop(sprintf("File '%s' is not valid UTF-8. Save it as CSV UTF-8 (in Excel: 'CSV UTF-8 (comma delimited)').",
                 basename(path)), call. = FALSE)
  }
  invisible(TRUE)
}

#' Read a UTF-8 CSV file with the project conventions.
#'
#' @param path Path to the CSV file.
#' @return A data.frame; empty fields are NA, column names are kept as written.
read_csv_utf8 <- function(path) {
  # Read raw lines and mark them UTF-8 so this also works in a C/POSIX locale.
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  stop_if_not_utf8(lines, path)
  if (length(lines) > 0) lines[1] <- sub("^\ufeff", "", lines[1])
  utils::read.csv(text = paste(lines, collapse = "\n"), encoding = "UTF-8",
                  stringsAsFactors = FALSE, na.strings = "", check.names = FALSE)
}

#' Clean the text of a recommendation or TAC period cell.
#'
#' Replaces `Brev1` with `B rev1`, removes ` No year`, replaces
#' `2027-until MP` with `2027 until MP adoption`, and trims whitespace.
#'
#' @param x A character vector (NA is kept as NA).
#' @return A character vector of the same length.
clean_measure_text <- function(x) {
  x <- gsub("Brev1", "B rev1", x, fixed = TRUE)
  x <- gsub(" No year", "", x, fixed = TRUE)
  x <- gsub("2027-until MP", "2027 until MP adoption", x, fixed = TRUE)
  trimws(x)
}
