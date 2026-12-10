# SCRS assessment calendar dashboard

Builds an interactive HTML dashboard of the SCRS (ICCAT) stock assessment and MSE calendar from a base spreadsheet plus a tracked change log. It also writes a copy of the spreadsheet with every change marked. The base spreadsheet is never modified: all calendar changes live in `data/calendar_changes.csv`, so each change has a date, a reason and a requester, and is kept in git history.

Draft for discussion, not an agreed SCRS position.

## Requirements

- R >= 4.3
- Packages `openxlsx`, `jsonlite`, `testthat`:

```r
install.packages(c("openxlsx", "jsonlite", "testthat"))
```

The page loads fonts from Google Fonts when online. Everything else (d3, data) is embedded, so the HTML also works offline, with fallback fonts.

## Quick start

From a terminal, in any directory: `Rscript run.R`. In RStudio: open `scrs-calendar.Rproj`, then source `run.R`. (If you run it from another working directory it stops and asks you to set the working directory to the project folder.)

Console summary (current data):

```
Change log rows:            2 
Planned stock assessments:  22 
MSE tasks:                  17 
Dashboard:                  output/SCRS_assessment_calendar_dashboard.html 
Tracked schedule:           output/assessment_schedule_tracked.xlsx 
```

Counts cover 2027 onwards. Open the dashboard in any browser.

## Project layout

```
config.R                       base spreadsheet path, footer label, change log path
run.R                          entry point: builds the dashboard and the tracked spreadsheet
propose_changes.R              turns an edited copy of the spreadsheet into change-log rows
R/utils.R                      paths, CSV reading, text cleaning
R/read_schedule.R              reads the base spreadsheet (sheet 1)
R/changes.R                    reads, validates and applies the change log
R/datasets.R                   builds the dashboard datasets and JSON
R/render.R                     fills the HTML template
R/tracked_schedule.R           writes the marked-up spreadsheet
R/propose.R                    compares an edited spreadsheet with the current calendar
assets/dashboard_template.html page template (all dashboard logic is here)
assets/d3.min.js, d3.LICENSE   d3 v7.8.5 and its licence
data/                          inputs (see below)
tests/testthat/                tests
tests/fixtures/                reference datasets and page from the earlier pipeline;
                               inputs/ holds the frozen inputs the tests read
docs/                          step-by-step guide to changing the calendar (EN and PT); build plan
output/                        generated files (git-ignored)
```

## Inputs

| File | What it controls |
|---|---|
| `data/assessment_schedule_v1.xlsx` | Base calendar (sheet 1): entries per stock and year, recommendations, TAC data. Read-only. |
| `data/calendar_changes.csv` | Change log applied on top of the base file. |
| `data/codes.csv` | `raw_code,code,description,kind`. Maps each code written in the spreadsheet to a normalised code and its kind (`assessment`, `mse` or `other`). Also lists codes used only by changes (e.g. `OM rec`). Every code allowed in the change log must appear in the `code` column. To introduce a new code, add a row with its kind. |
| `data/stocks.csv` | One row per stock, in display order (SBT excluded): name, species group, `timing_status`, `timing_basis`. |
| `data/mse_stocks.csv` | MSE table shown on the dashboard (measure, ECP, status, work). |
| `data/open_issues.csv` | Open issues list shown on the dashboard. |

`timing_status`, `timing_basis` and `open_issues.csv` are hand-maintained text. The code does not update them.

## How to change the calendar

The full step-by-step guide, with examples and the meaning of each error, is in `docs/how_to_change_the_calendar.md` (Portuguese: `docs/como_alterar_o_calendario.md`). There are two ways to record a change; both end in the change log:

- **Edit the change log** (below): best for one to three changes.
- **Edit in Excel**: copy `output/assessment_schedule_tracked.xlsx`, change the cells, and run `Rscript propose_changes.R path/to/copy.xlsx`. The script compares the copy with the current calendar and writes the matching change-log rows to `output/proposed_changes.csv` (or appends them with `--append --reason "..." --by "..."`).

Editing the change log directly:

1. Add one row per change to `data/calendar_changes.csv`, with a new `change_id`. Use `C` plus three digits (`C002`). When one decision touches several stocks, add a stock suffix (`C002-BSH-N`, `C002-BSH-S`, as in `C001`).
2. If the change alters a stock's timing basis, edit `timing_status` / `timing_basis` in `data/stocks.csv`. If it creates, closes or alters an open issue, edit `data/open_issues.csv`. Do it in the same commit. If a new code is needed, add it to `data/codes.csv`.
3. Run `Rscript run.R`. Validation errors name the `change_id` at fault.
4. Check `output/assessment_schedule_tracked.xlsx` (marks described below) and the dashboard.
5. Run the tests (see Tests).
6. Commit, naming the `change_id`:

```sh
git add data/calendar_changes.csv data/stocks.csv data/open_issues.csv
git commit -m "C002: move SMA-N assessment from 2031 to 2029"
```

Add `data/codes.csv` too if you changed it. Generated files in `output/` are not committed.

Changes so far: C001 to C005 (see the CSV). The first, `C001` (rows `C001-BSH-N` and `C001-BSH-S`) recodes the 2027 "SA upd" of BSH-N and BSH-S to "OM rec". The 2027 update provides data to recondition the blue shark MSE operating models, so it is counted as an MSE task, not a stock assessment (reason in the CSV). Requested by L.G. Cardoso, 2026-12-01.

## Change log columns

`change_id,date,action,stock,from_year,from_code,to_year,to_code,reason,requested_by,rec_defined`

| Column | Meaning |
|---|---|
| `change_id` | Unique label (see convention above). |
| `date` | Date of the decision (free text, `YYYY-MM-DD` recommended); shown in the cell comment. |
| `action` | `move`, `add`, `remove` or `recode`. |
| `stock` | Stock code as in `stocks.csv`. |
| `from_year`, `from_code` | The existing entry to change (not used by `add`). |
| `to_year`, `to_code` | Where it goes / what it becomes. |
| `reason`, `requested_by` | Documentation; shown on the Changes sheet. |
| `rec_defined` | `TRUE` / `FALSE` / blank, see below. |

Edit the CSV in RStudio or a text editor. If you use Excel, save with "CSV UTF-8 (comma delimited)" (Excel in some locales uses semicolons, which are rejected with a clear error).

Changes are applied in file order. Examples, one per action:

```csv
change_id,date,action,stock,from_year,from_code,to_year,to_code,reason,requested_by,rec_defined
C002,2026-12-05,move,SMA-N,2031,SA,2029,,Rec. 21-09 asks for an assessment by 2029,L.G. Cardoso,
C003,2026-12-05,add,SMA-S,,,2030,SA,Rec. 22-11 asks for an assessment by 2030 (illustration),L.G. Cardoso,
C004,2026-12-06,remove,ALB-N,2029,MSE stck,,,Status check not required,L.G. Cardoso,
C005,2026-12-06,recode,ALB-S,2027,MP adoption,2027,OM rec,Illustration of recode with rec_defined,L.G. Cardoso,FALSE
```

These show the format only and are not in the change log. They do apply cleanly to the v1 base file.

Rules:

- `move`: the entry (`stock`, `from_year`, `from_code`) goes to `to_year`. Blank `to_code` keeps the code. `to_year` is required and must differ from `from_year` (to change only the code, use `recode`).
- `recode`: changes the code in the same year. `to_year` blank or equal to `from_year`; a different year is an error (use `move`).
- `remove`: deletes the entry.
- `add`: creates (`stock`, `to_year`, `to_code`); both required. An identical entry already existing is an error. The same check applies to the target of `move` and `recode`.
- For `move`, `recode` and `remove`, exactly one entry must match (`stock`, `from_year`, `from_code`); zero or several is an error naming the `change_id`.
- `change_id` must be unique. Errors also for an unknown action, a stock not in `stocks.csv`, or a code not in `codes.csv` (`code` column).
- `kind` is recomputed from `codes.csv` for the new code. `conditional` (the `*` in the spreadsheet) is kept for `move` and `recode`, and is false for `add`.
- `rec_defined`: `TRUE` or `FALSE` (any case) sets it; any other value is an error. Blank keeps the current value for `move` and `recode`, and means `FALSE` for `add`.
- Order on the page: stock order, then year. A recoded entry keeps its position in the cell; moved or added entries come last within their stock-year.

## Tracked spreadsheet

`output/assessment_schedule_tracked.xlsx` is a copy of the base file with the changes applied and marked:

- Red border and red bold text: the cell received a new or changed entry.
- Pink fill with red border: the cell lost an entry (moved out or removed).
- Yellow fill: the touched cell holds a `rec_defined` entry. A cell that was yellow in the base file and no longer holds one gets a white fill.
- Cell comment: `change_id`, date, action, old and new entry, and reason.
- Sheet `Changes`: the full change log, plus a legend.

Parts of a cell that no change touches keep their original spelling.

Limitation: the tracked file is written with `openxlsx`. It keeps hyperlinks, images, merged cells and column widths, but drops the sheet's default column width, custom row heights and the Google Sheets metadata part. Use it to review changes, not as the new master. The base file in `data/` is never modified.

## Replacing the base spreadsheet

1. Put the new file in `data/` under a new name (e.g. `data/assessment_schedule_v2.xlsx`). Keep the old one.
2. Edit `config.R`: set `base_xlsx` to the new file and `schedule_label` (used in the page footer, e.g. "assessment schedule, version 2 (March 2027)").
3. Decide on the change log:
   - Keep it, if each change's `from_year` / `from_code` still matches the new file (that is, the new file does not already include the change).
   - Otherwise archive it (e.g. `git mv data/calendar_changes.csv data/archive/calendar_changes_until_v1.csv`) and start a new `data/calendar_changes.csv` with the header row only.
4. Run `Rscript run.R` and the tests. Validation errors tell you which changes no longer match. The run also stops, naming the stocks or headers, if the new file has a duplicate stock row, a stock that is not in `data/stocks.csv` (or the reverse), or lacks one of the expected header columns. The regression tests use frozen copies of the v1 inputs in `tests/fixtures/inputs/`, so they keep passing; only `test-live-data.R` reads `data/`.
5. Commit the new file and the log together.

## Tests

From the project root:

```sh
Rscript -e 'testthat::test_dir("tests/testthat")'
```

All tests should pass. Most tests are regression tests: they read only the frozen inputs in `tests/fixtures/inputs/` (v1 spreadsheet, the CSVs and the change log with C001) and compare with the reference fixtures in `tests/fixtures/`, so adding changes to `data/` does not break them. `tests/testthat/test-live-data.R` runs the pipeline on the live `data/` files (output to a temporary folder) and checks invariants only: no errors, a Changes sheet row and a cell comment for every change, no missing species group, no duplicate entries. Tests never write to `data/` or `output/`.

## Outputs

Written to `output/` (git-ignored):

- `SCRS_assessment_calendar_dashboard.html`: self-contained dashboard.
- `assessment_schedule_tracked.xlsx`: base spreadsheet with changes marked.

## Licence note

The page embeds d3 v7.8.5 (ISC licence, `assets/d3.LICENSE`). Keep that file with the project.
