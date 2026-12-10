# Entry point: build the SCRS assessment calendar dashboard.
# Usage: Rscript run.R   (or open scrs-calendar.Rproj in RStudio and source run.R)

# Resolve the project folder: the script's folder under Rscript or source(),
# otherwise the current working directory.
args <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", args[grepl("^--file=", args)])
root <- if (length(file_arg) == 1) {
  dirname(normalizePath(file_arg, winslash = "/"))
} else if (!is.null(sys.frames()[[1]]$ofile)) {
  dirname(normalizePath(sys.frames()[[1]]$ofile, winslash = "/"))
} else {
  getwd()
}
if (!file.exists(file.path(root, "R", "utils.R"))) {
  stop("Set the working directory to the project folder (or open scrs-calendar.Rproj) and run again",
       call. = FALSE)
}
setwd(root)

source("config.R")   # base_xlsx, schedule_label, dashboard_version, dashboard_date, changes_csv
for (f in sort(list.files("R", pattern = "\\.R$", full.names = TRUE))) source(f)

codes  <- read_csv_utf8("data/codes.csv")
stocks <- read_csv_utf8("data/stocks.csv")
mse    <- read_csv_utf8("data/mse_stocks.csv")
issues <- read_csv_utf8("data/open_issues.csv")

sheet   <- read_schedule_sheet(base_xlsx)
changes <- read_changes(changes_csv)
entries <- apply_changes(parse_entries(sheet, codes, stocks), changes, codes, stocks)
ds <- build_datasets(entries, parse_measures(sheet), stocks, mse, issues)

dir.create("output", showWarnings = FALSE)
footer <- paste0("Dashboard ", dashboard_version, ", ", dashboard_date, ". Data: ", schedule_label, ", ",
                 "with changes in data/calendar_changes.csv. ",
                 "Draft for discussion, not an agreed SCRS position.")
html_out <- paste0("output/SCRS_assessment_calendar_dashboard_", dashboard_version, ".html")
render_dashboard(datasets_to_json(ds), "assets/dashboard_template.html",
                 "assets/d3.min.js", footer, html_out)

xlsx_out <- paste0("output/assessment_schedule_tracked_", dashboard_version, ".xlsx")
write_tracked_schedule(base_path = base_xlsx, changes = changes, out_path = xlsx_out,
                       codes = codes, stocks = stocks)

e <- ds$entries
cat("Change log rows:           ", nrow(changes), "\n")
cat("Planned stock assessments: ", sum(e$year >= 2027 & e$kind == "assessment"), "\n")
cat("MSE tasks:                 ", sum(e$year >= 2027 & e$kind == "mse"), "\n")
cat("Dashboard:                 ", html_out, "\n")
cat("Tracked schedule:          ", xlsx_out, "\n")
