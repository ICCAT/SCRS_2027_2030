# Turn an edited copy of the schedule spreadsheet into change-log rows.
#
# Usage (from the project folder):
#   Rscript propose_changes.R path/to/edited.xlsx
#   Rscript propose_changes.R path/to/edited.xlsx --by "L.G. Cardoso" --reason "Agreed at the 2027 Plenary" --append
#
# Without --append the rows are written to output/proposed_changes.csv for
# review. With --append they are added to the change log (config.R:
# changes_csv); --reason is then required. Then run run.R.

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name) {
  i <- match(name, args)
  if (is.na(i) || i == length(args)) NA_character_ else args[i + 1]
}
append_rows <- "--append" %in% args
edited <- args[!startsWith(args, "--") & !args %in% c(opt("--by"), opt("--reason"))][1]
if (is.na(edited)) {
  stop("Give the edited spreadsheet: Rscript propose_changes.R path/to/edited.xlsx", call. = FALSE)
}
edited <- normalizePath(edited, winslash = "/", mustWork = TRUE)

# Resolve the project folder (same rule as run.R)
all_args <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", all_args[grepl("^--file=", all_args)])
root <- if (length(file_arg) == 1) dirname(normalizePath(file_arg, winslash = "/")) else getwd()
if (!file.exists(file.path(root, "R", "utils.R"))) {
  stop("Set the working directory to the project folder and run again", call. = FALSE)
}
setwd(root)
source("config.R")
for (f in sort(list.files("R", pattern = "\\.R$", full.names = TRUE))) source(f)

reason <- opt("--reason")
if (append_rows && is.na(reason)) {
  stop("--append needs --reason \"...\" so that every change in the log says why.", call. = FALSE)
}
rows <- propose_changes(
  edited_path = edited, base_path = base_xlsx, changes = read_changes(changes_csv),
  codes = read_csv_utf8("data/codes.csv"), stocks = read_csv_utf8("data/stocks.csv"),
  requested_by = ifelse(is.na(opt("--by")), "", opt("--by")),
  reason = ifelse(is.na(reason), "TODO: give the reason", reason))

if (nrow(rows) == 0) {
  cat("No differences from the current calendar.\n")
} else {
  print(rows[, c("change_id", "action", "stock", "from_year", "from_code",
                 "to_year", "to_code", "rec_defined")], row.names = FALSE)
  if (append_rows) {
    write_change_rows(rows, changes_csv, append = TRUE)
    cat("\nAppended", nrow(rows), "row(s) to", changes_csv, "- now run: Rscript run.R\n")
  } else {
    dir.create("output", showWarnings = FALSE)
    out <- "output/proposed_changes.csv"
    write_change_rows(rows, out)
    cat("\nWrote", out, "- fill in 'reason' (and 'requested_by'), then copy the rows",
        "(without the header) to the end of", changes_csv, "and run: Rscript run.R\n")
  }
}
