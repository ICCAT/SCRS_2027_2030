# Plan: R pipeline for the SCRS assessment calendar dashboard

Spec: this file (no separate spec). Requested by L.G. Cardoso: "R code to generate the
SCRS assessment calendar dashboard .html from the base spreadsheet; organised and
shareable; later calendar changes must stay tracked in the code and in the base
spreadsheet."

## Context

Project root: `/home/claude/scrs-calendar` (git repo). Already present (do not edit
unless the task says so):

- `data/assessment_schedule_v1.xlsx` — base spreadsheet (authoritative, never modified
  by code).
- `data/calendar_changes.csv` — change log, applied by code on top of the base
  spreadsheet. Columns: `change_id,date,action,stock,from_year,from_code,to_year,to_code,reason,requested_by,rec_defined`.
- `data/codes.csv` — `raw_code,code,description,kind`: maps every code written in the
  spreadsheet (`raw_code`) to the normalised `code` and its `kind`
  (`assessment` | `mse` | `other`). Also holds codes only used by changes (`OM rec`).
- `data/stocks.csv` — `stock,name,species_group,timing_status,timing_basis`, one row per
  stock, in display order (25 stocks, SBT excluded).
- `data/mse_stocks.csv` — `stock,mp_measure,ecp,status,work`.
- `data/open_issues.csv` — `n,issue`.
- `assets/dashboard_template.html` — complete dashboard page with three placeholders:
  `{{D3_JS}}`, `{{DATA_JSON}}`, `{{FOOTER}}`. All dashboard logic is in this page (JS);
  R only supplies data.
- `assets/d3.min.js` (d3 v7.8.5) and `assets/d3.LICENSE`.
- `tests/fixtures/{entries,stocks,recs,issues,mse}.json` — reference datasets produced by
  the earlier (Python) pipeline from the same inputs. The R output must match them.
- `tests/fixtures/reference_dashboard.html` — reference page built from those datasets.

## Global Constraints

- Language: R (>= 4.3). Allowed packages ONLY: base R, `openxlsx`, `jsonlite`,
  `testthat`. No tidyverse, no `readxl`, no `tidyxl`. (Installed from Ubuntu apt; no
  CRAN access.)
- Layout: functions in `R/*.R` (one topic per file, no side effects at load time);
  `run.R` at project root is the only entry point; tests in `tests/testthat/test-*.R`,
  run with `Rscript -e 'testthat::test_dir("tests/testthat")'` from the project root.
- Every function has a roxygen-style comment block (`#'`) stating purpose, arguments
  and return value. Code comments and messages in English.
- Paths are relative to the project root; no hard-coded absolute paths.
- The base spreadsheet is read-only: code never writes to `data/`.
- Stock `SBT` is excluded everywhere.
- Spreadsheet parsing rules (sheet 1 of the workbook):
  - Header row = first row r in 1..29 whose column C (3) equals 2000. Year columns are
    C..AI (3..35); the year of each column is the header cell value.
  - Stock rows start at header row + 1, stock code in column B, until the first blank
    column-B cell. Trim stock codes.
  - Each non-empty year cell is split on `/`; each part is trimmed; a trailing `*`
    marks `conditional = TRUE` and is removed; the remaining text is looked up in
    `codes.csv$raw_code` (unknown code = error naming stock, year and text).
  - `rec_defined = TRUE` when the cell fill colour is `FFFFFF00` (yellow) AND year >=
    2027.
  - Other columns are found by exact header text in the header row, columns 36..79:
    `Recommendations`, `TAC period`, `TAC/Catch Limit/Landing limit(t)`,
    `next TAC revision`, `last assessment`, `MSE`, `Note`, `MP adoption`,
    `ECP adoption`, `previous rec/TACyr/TAC`.
  - Text cleaning for `Recommendations` and `TAC period`: replace `Brev1` with
    `B rev1`, remove ` No year`, replace `2027-until MP` with
    `2027 until MP adoption`, trim.
- Entry record: `stock, species_group, year (integer), code, kind, rec_defined
  (logical), conditional (logical)`; order = stock row order, then year, then part order
  in the cell. `species_group` comes from `data/stocks.csv`.
- Change log semantics (`calendar_changes.csv`, applied in file order):
  - `action` in `move | add | remove | recode`.
  - `move`: the entry (stock, from_year, from_code) goes to `to_year` with `to_code`
    (blank `to_code` = keep code). `recode`: same as move with `to_year == from_year`
    (blank `to_year` = from_year). `remove`: delete the entry. `add`: create
    (stock, to_year, to_code).
  - For move/recode/remove exactly one entry must match (stock, from_year, from_code);
    otherwise stop with an error naming the change_id. For add, an identical entry
    must not exist.
  - `kind` is recomputed from `codes.csv` for the new code. `conditional` is kept for
    move/recode and FALSE for add. `rec_defined`: column value TRUE/FALSE when given;
    blank = keep for move/recode, FALSE for add.
  - Unknown action, stock not in `stocks.csv`, or code not in `codes.csv$code` = error.
- Dashboard datasets (`window.__SCRS_DATA__ = {entries, stocks, recs, issues, mse}`):
  - `entries`: entry records above, after changes.
  - `stocks`: `stock, name, species_group, order (0-based), timing (= timing_status),
    basis (= timing_basis)`.
  - `recs`: `stock, recommendation, tac_period, limit_t, next_tac_revision,
    mse_measure`. `limit_t` = numeric value of the TAC column or null when not numeric.
    `next_tac_revision` = integer-looking numbers as strings without decimals
    (`2029`), other text as is, blank = null. `tac_period` = cleaned text; numbers as
    strings. `mse_measure` = non-empty `MP adoption` and `ECP adoption` joined with
    `" / "`; else the `MSE` column; else `mse_stocks.csv$mp_measure` for the stock when it
    is not `—`; else null.
  - `issues`: `n, issue`. `mse`: `stock, name, species_group, mp_measure, ecp, status,
    work` (name and species_group from stocks.csv).
  - JSON: arrays of objects, `null` for missing, logicals as true/false, no rounding of
    numbers; every `</` in the JSON escaped as `<\/` before insertion in the page.
- Parity: the R datasets must equal the fixtures, field by field, after normalising
  `tac_period` and `next_tac_revision` to character (fixtures hold one numeric
  `tac_period`, 2027 for BET) and comparing `limit_t` numerically.
- Default footer text: `Data: assessment schedule, version 1 (revised, November 2026), with changes in data/calendar_changes.csv. Draft for discussion, not an agreed SCRS position.`
- Outputs go to `output/` (git-ignored): `output/SCRS_assessment_calendar_dashboard.html`,
  `output/assessment_schedule_tracked.xlsx`.

## Task 1: Read the base spreadsheet

Files: `R/utils.R`, `R/read_schedule.R`, `tests/testthat/test-read_schedule.R`.

- `R/utils.R`: `project_path(...)` (paths relative to project root found by locating
  `run.R`, or the working directory), `read_csv_utf8(path)` (base `read.csv`,
  UTF-8, `stringsAsFactors = FALSE`, `na.strings = ""`, `check.names = FALSE`),
  `clean_measure_text(x)` implementing the text cleaning rule.
- `R/read_schedule.R`:
  - `read_schedule_sheet(path)` → list with `header_row`, `year_cols` (named by year),
    `stock_rows` (named by stock), `header_cols` (named by header text) and the raw
    cell values and fill colours needed below. Use `openxlsx::loadWorkbook` (fills via
    the workbook style objects) and `openxlsx::read.xlsx(..., colNames = FALSE,
    skipEmptyRows = FALSE, skipEmptyCols = FALSE)` or equivalent; must keep absolute
    row/column positions.
  - `parse_entries(sheet, codes, stocks)` → data.frame of entry records (before
    changes).
  - `parse_measures(sheet)` → data.frame, one row per stock: `stock, recommendation,
    tac_period, tac, next_tac, last, mse, note, mp_adoption, ecp_adoption`.
- Tests: from the real `data/assessment_schedule_v1.xlsx` — header row 13; 25 stocks
  (no SBT); entries before changes = 169 rows; BSH-N 2027 has code `SA upd`; ALB-S 2027
  has `MP adoption` with `conditional = TRUE` and `rec_defined = TRUE`; SWO-N 2024
  holds two entries (`SA upd`, `MP iter`); every code is in `codes.csv`; ALB-N
  recommendation is `PA2-612B rev1`; an unknown code produces an error.

## Task 2: Apply the change log

Files: `R/changes.R`, `tests/testthat/test-changes.R`.

- `read_changes(path)` → data.frame with typed columns (years integer, rec_defined
  logical with NA for blank).
- `validate_changes(changes, stocks, codes)` → stops on any rule breach listed in
  Global Constraints.
- `apply_changes(entries, changes, codes)` → entries after all changes, same columns and
  ordering rule (re-sort by stock row order, year, then original part order; new entries
  last within their stock-year).
- Tests: with the real change log, 169 entries remain, BSH-N and BSH-S 2027 become
  `OM rec` / `mse`; planned (year >= 2027) assessments = 22; each action type works on a
  small synthetic data.frame; a change that matches no entry, or two entries, errors
  with its change_id; an `add` duplicating an entry errors; unknown action errors.

## Task 3: Build the datasets and check parity

Files: `R/datasets.R`, `tests/testthat/test-datasets.R`.

- `build_datasets(entries, measures, stocks, mse_stocks, issues)` → named list
  `entries, stocks, recs, issues, mse` (each a data.frame) following Global
  Constraints.
- `datasets_to_json(ds)` → single JSON string (object with the five arrays), `</`
  escaped.
- Tests: full pipeline from the real inputs (read → changes → datasets) equals each
  fixture in `tests/fixtures/` under the parity rule; the JSON parses back with
  `jsonlite::fromJSON` and contains no `</`.

## Task 4: Render the dashboard and the entry script

Files: `R/render.R`, `run.R`, `.gitignore`, `tests/testthat/test-render.R`.

- `render_dashboard(datasets_json, template_path, d3_path, footer, out_path)` →
  writes the page (UTF-8) with the three placeholders replaced (use fixed-string
  replacement, not regex, since the inserted text contains `$` and `\`); errors if any
  placeholder is missing from the template or remains after rendering. Returns
  `out_path` invisibly.
- `run.R`: sources every `R/*.R`, reads inputs, validates and applies changes, builds
  datasets, renders `output/SCRS_assessment_calendar_dashboard.html`, then (if
  `R/tracked_schedule.R` defines `write_tracked_schedule`) writes the tracked
  spreadsheet; prints a short summary (number of changes applied, planned stock
  assessments, MSE tasks, output paths). Runnable as `Rscript run.R` from the project
  root.
- `.gitignore`: `output/`, `.Rhistory`, `.RData`, `.Rproj.user/`, `.superpowers/`.
- Tests: rendering into a temp file leaves no `{{`…`}}` placeholder; the page contains
  the footer text and d3's version banner; the `window.__SCRS_DATA__ = ...;` payload
  parses and equals the datasets; data payload of the rendered page equals the payload
  of `tests/fixtures/reference_dashboard.html` under the parity rule.

## Task 5: Tracked copy of the base spreadsheet

Files: `R/tracked_schedule.R`, `tests/testthat/test-tracked_schedule.R`.

- `write_tracked_schedule(base_path, changes, out_path)` → copy of the base workbook
  (loaded with `openxlsx::loadWorkbook`, base file untouched) where every change is
  written into the calendar matrix and marked:
  - target cell: new cell text (codes joined with `/`, `*` kept for conditional
    entries), red (`#C00000`) medium border, red bold font, and a cell comment
    `"<change_id> (<date>): <action> <from>-><to>. <reason>"`;
  - vacated cell (move/remove): pink fill `#FFC7CE`, red medium border, comment;
  - when `rec_defined` is TRUE, the target cell fill is yellow `#FFFF00`.
  - a new sheet `Changes` with the change log as a table, plus a legend line.
  - Cell text is rebuilt from the post-change entries for that stock-year, using the
    raw spelling already in the cell for untouched parts.
- Tests: on a temp copy, the tracked workbook has a `Changes` sheet with 2 rows; BSH-N
  and BSH-S 2027 cells read `OM rec`; those cells carry a comment containing
  `C001-BSH-N`/`C001-BSH-S`; the base file's checksum is unchanged.

## Task 6: README and change workflow

Files: `README.md`.

- English. Sections: purpose; requirements (R >= 4.3, packages openxlsx, jsonlite,
  testthat); quick start (`Rscript run.R`); project layout (one line per file/folder);
  inputs and what each controls; how to change the calendar (step by step: add rows
  to `data/calendar_changes.csv` with a new change_id, update `data/stocks.csv`
  timing text if the basis changes, run, check the tracked spreadsheet, commit with a
  message naming the change_id); change log column reference with the four actions and
  an example row of each; how to replace the base spreadsheet with a new version
  (keep the old one, reset or keep the change log); tests; outputs; licence note for
  d3 (ISC, `assets/d3.LICENSE`).
- Also add `data/calendar_changes.csv` description of the existing change C001.
