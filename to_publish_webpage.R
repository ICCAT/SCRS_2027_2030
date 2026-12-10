#to publish in the github web page
source("scrs-calendar/config.R")
file.copy(paste0("scrs-calendar/output/SCRS_assessment_calendar_dashboard_", dashboard_version, ".html"),
          paste0("docs/SCRS_assessment_calendar_dashboard_", dashboard_version, ".html"), 
          overwrite = TRUE, copy.mode = TRUE, copy.date = TRUE)

