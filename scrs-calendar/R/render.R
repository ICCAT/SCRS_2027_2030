#' Replace the first occurrence of a placeholder by literal text.
#'
#' Uses fixed-string matching and substring splicing, so `$`, `&` and
#' backslashes in `value` are inserted verbatim.
#'
#' @param text Single string containing the placeholder.
#' @param placeholder Placeholder text, e.g. `{{FOOTER}}`.
#' @param value Replacement text.
#' @return The text with the placeholder replaced.
replace_placeholder <- function(text, placeholder, value) {
  pos <- regexpr(placeholder, text, fixed = TRUE, useBytes = TRUE)
  if (pos[1] < 0) stop("Placeholder ", placeholder, " not found in template", call. = FALSE)
  # Positions are byte offsets (useBytes = TRUE), so splice on the raw bytes.
  bytes <- charToRaw(enc2utf8(text))
  n <- attr(pos, "match.length")
  head <- if (pos[1] > 1) bytes[seq_len(pos[1] - 1)] else raw(0)
  tail <- if (pos[1] + n <= length(bytes)) bytes[(pos[1] + n):length(bytes)] else raw(0)
  out <- c(head, charToRaw(enc2utf8(value)), tail)
  res <- rawToChar(out)
  Encoding(res) <- "UTF-8"
  res
}

#' Read a text file as one UTF-8 string.
#'
#' @param path File path.
#' @return A single string, lines joined with newlines, marked as UTF-8.
read_text_utf8 <- function(path) {
  paste(readLines(path, encoding = "UTF-8", warn = FALSE), collapse = "\n")
}

#' Render the dashboard page from the template.
#'
#' Replaces `{{D3_JS}}`, `{{DATA_JSON}}` and `{{FOOTER}}` using fixed-string
#' replacement and writes the page as UTF-8. Errors if a placeholder is missing
#' from the template or still present after rendering.
#'
#' @param datasets_json JSON string from `datasets_to_json()`.
#' @param template_path Path to the HTML template.
#' @param d3_path Path to the d3 bundle.
#' @param footer Footer text.
#' @param out_path Output HTML path.
#' @return `out_path`, invisibly.
render_dashboard <- function(datasets_json, template_path, d3_path, footer, out_path) {
  page <- read_text_utf8(template_path)
  for (ph in c("{{D3_JS}}", "{{DATA_JSON}}", "{{FOOTER}}")) {
    if (!grepl(ph, page, fixed = TRUE)) {
      stop("Placeholder ", ph, " not found in template ", template_path, call. = FALSE)
    }
  }
  # Footer and data first; the d3 bundle last so its content is never rescanned.
  page <- replace_placeholder(page, "{{FOOTER}}", enc2utf8(footer))
  page <- replace_placeholder(page, "{{DATA_JSON}}", enc2utf8(datasets_json))
  page <- replace_placeholder(page, "{{D3_JS}}", read_text_utf8(d3_path))
  for (ph in c("{{D3_JS}}", "{{DATA_JSON}}", "{{FOOTER}}")) {
    if (grepl(ph, page, fixed = TRUE)) stop("Placeholder ", ph, " remains after rendering", call. = FALSE)
  }
  dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)
  writeLines(enc2utf8(page), out_path, useBytes = TRUE)
  invisible(out_path)
}
