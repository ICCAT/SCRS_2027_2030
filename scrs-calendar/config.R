# Project configuration. Edit here when you replace the base spreadsheet.
# Read by run.R, propose_changes.R and the live-data test.

# Base spreadsheet (read-only; never modified by the code)
base_xlsx <- "data/assessment_schedule_v1.xlsx"

# Label shown in the dashboard footer
schedule_label <- "assessment schedule, version 1 (revised, November 2026)"

# Dashboard version. Increase it (v4, v5, ...) and update the date every time
# a dashboard is shared outside the project. Both go into the output file
# names and the dashboard footer, so every copy in circulation can be traced.
dashboard_version <- "v4"
dashboard_date <- "10 December 2026"

# Change log applied on top of the base spreadsheet
changes_csv <- "data/calendar_changes.csv"
