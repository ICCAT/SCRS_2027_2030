# How to change the SCRS assessment calendar

This guide explains how to record a change to the 2027-2032 calendar (move an assessment, add one, remove one, change its type) so that it shows in the dashboard and stays traceable: who asked for it, when, and why.

## The principle

| File | Role | Who edits it |
|---|---|---|
| `data/assessment_schedule_v1.xlsx` | Base spreadsheet. The reference version of the calendar. | Nobody. The code never changes it. |
| `data/calendar_changes.csv` | Change log. One row per change, applied in order on top of the base. | You, by hand or with `propose_changes.R`. |
| `output/assessment_schedule_tracked.xlsx` | The current calendar (base + every change), with each change marked and commented. | Nobody. It is rebuilt by `run.R`. |
| `output/SCRS_assessment_calendar_dashboard.html` | The dashboard. | Nobody. It is rebuilt by `run.R`. |

Every change therefore exists in three places: a row in the log (with id, date, reason and author), a marked cell in the tracked spreadsheet, and a commit in the git history.

## Before you start

- R 4.3 or later, with `install.packages(c("openxlsx", "jsonlite", "testthat"))` done once.
- Open a terminal in the project folder (or open `scrs-calendar.Rproj` in RStudio).
- Check that the project builds: `Rscript run.R`.

## Option A: write the change in the log (one to three changes)

### A1. Add a row to `data/calendar_changes.csv`

Open the file in RStudio or a text editor. If you use Excel, save as **CSV UTF-8 (comma delimited)**; Excel in some languages saves with semicolons, which the code rejects.

Columns:

| Column | Content |
|---|---|
| `change_id` | Next free id: `C006`, `C007`, ... One decision that touches several stocks can share a number with a stock suffix (`C006-BSH-N`, `C006-BSH-S`). Ids must be unique. |
| `date` | Date of the decision, e.g. `2027-03-15`. |
| `action` | `move`, `add`, `remove` or `recode` (see below). |
| `stock` | Stock code exactly as in `data/stocks.csv` (e.g. `SWO-MED`). |
| `from_year`, `from_code` | The entry as it is now (for move, remove, recode). |
| `to_year`, `to_code` | The entry as it should be (for move, add, recode). |
| `reason` | Why. Put it in double quotes if it contains a comma. |
| `requested_by` | Who asked. |
| `rec_defined` | `TRUE` if the new year is set by a Recommendation or Commission request (yellow cell, ◆ in the dashboard), `FALSE` to remove that mark, blank to keep it as it is. |

The four actions, with examples:

```csv
change_id,date,action,stock,from_year,from_code,to_year,to_code,reason,requested_by,rec_defined
C006,2027-03-15,move,SMT,2028,SA,2032,,"Assess with the other 2032 groups.",L.G. Cardoso,
C007,2027-03-15,add,POR-NW,,,2030,SA DL,"Joint data-limited assessment with NAFO.",Sharks SG,
C008,2027-03-15,remove,SFA-W,2028,SA,,,"Postponed; no new indices.",Billfish SG,
C009,2027-03-15,recode,BUM,2030,SA,,SA upd,"Update instead of a full assessment.",Billfish SG,
```

- **move**: changes the year. `to_code` blank keeps the code. To change only the code in the same year, use recode.
- **add**: creates an entry. `from_year` and `from_code` stay blank.
- **remove**: deletes an entry. `to_year` and `to_code` stay blank.
- **recode**: changes the code in the same year (`to_year` blank). With the same code and only `rec_defined` filled in, it changes the yellow mark.

Codes allowed in `to_code`: `SA` (full assessment), `SA upd` (update), `MSE stck` (status check under an MP), `SA DL` (data-limited), `MP adoption`, `MP rev` (MP review), `MP iter` (MP run), `OM rec` (OM reconditioning), `data review`. To create a new code, add a row to `data/codes.csv`.

### A2. Update the texts, if needed

The code does not rewrite explanations. If the change alters why a stock is assessed in that year, edit its `timing_status` and `timing_basis` in `data/stocks.csv`. Possible `timing_status` values: `Recommendation`, `2026 Commission`, `Depends on TAC decision`, `SCRS proposal`, `2027 meeting calendar`, `Conflicts with Recommendation`, `After the TAC period`, `No plan yet`. If the change opens, closes or alters an open issue, edit `data/open_issues.csv`.

### A3. Rebuild and check

```sh
Rscript run.R
```

The summary shows the number of change-log rows, planned stock assessments and MSE tasks. Then:

- open `output/SCRS_assessment_calendar_dashboard.html` and check the year columns;
- open `output/assessment_schedule_tracked.xlsx`: the new cell has a red border and red bold text, the cell that lost the entry is pink, and both carry a comment with the id, date and reason; the `Changes` sheet lists the whole log.

### A4. Run the tests and commit

```sh
Rscript -e 'testthat::test_dir("tests/testthat")'
git add data/calendar_changes.csv data/stocks.csv data/open_issues.csv
git commit -m "C006: SMT 2028 -> 2032"
```

## Option B: edit in Excel and let the script write the log rows

Use this when several cells change at once, or when the person proposing the change prefers to work in the spreadsheet.

### B1. Make an editable copy of the current calendar

Run `Rscript run.R`, then copy `output/assessment_schedule_tracked.xlsx` to a working folder outside `data/` and `output/` (e.g. `proposals/2027-03_billfish.xlsx`). This copy already contains every change made so far, so you edit the calendar as it stands today.

### B2. Edit the cells

In the calendar block (sheet 1, one row per stock, one column per year):

- write the code in the new year's cell (`SA`, `SA upd`, `MSE stck`, ...); several codes in one cell are separated by `/`;
- clear the cell the entry leaves;
- to mark a year as set by a Recommendation, fill the cell with pure yellow (`#FFFF00`); other shades of yellow are not recognised;
- do not rename stocks, move rows or columns, or rename header cells.

The red borders, pink fills and comments from earlier changes can stay; they do not matter. Save the file as .xlsx.

### B3. Generate the change-log rows

```sh
Rscript propose_changes.R proposals/2027-03_billfish.xlsx
```

The script compares the copy with the current calendar (base + log), prints the differences as change-log rows with the next free ids, checks that applying them reproduces your edit exactly, and writes them to `output/proposed_changes.csv`.

Then either:

- open `output/proposed_changes.csv`, fill in `reason` and `requested_by`, and paste the rows (without the header line) at the end of `data/calendar_changes.csv`; or
- append them directly, with one reason for all rows:

```sh
Rscript propose_changes.R proposals/2027-03_billfish.xlsx --by "Billfish SG" --reason "Agreed at the 2027 intersessional meeting" --append
```

How the script reads the differences: an entry that disappears from one year and appears in another with the same code is a **move**; a cell whose single entry changes code is a **recode**; anything else is an **add** or a **remove**. Review the rows before committing: if, for example, you meant two separate decisions, split the ids or the reasons by hand.

The conditional mark `*` (work that depends on a Commission decision) cannot be recorded in the log. If you change it, the script warns you; that kind of change requires a new base spreadsheet (Option C).

### B4. Continue as in Option A

Update `stocks.csv` / `open_issues.csv` if needed (A2), run `Rscript run.R` (A3), run the tests and commit (A4). Running `propose_changes.R` again on the same copy should now report "No differences from the current calendar".

## Option C: adopt a new version of the base spreadsheet (rare)

Only when the group revises the base file itself (new year columns, new stocks, new measures table).

1. Save the new file in `data/` under a new name (e.g. `data/assessment_schedule_v2.xlsx`). Keep the old one.
2. In `config.R`, set `base_xlsx` to the new file and update `schedule_label` (shown in the dashboard footer).
3. If the new file already includes the changes in the log, archive the log (`git mv data/calendar_changes.csv data/archive/calendar_changes_until_v1.csv`) and start a new `data/calendar_changes.csv` containing only the header line. If not, keep it.
4. Run `Rscript run.R` and the tests, and commit the new file, `config.R` and the log together.

To see what changed between two base versions before archiving the log, you can run `Rscript propose_changes.R data/assessment_schedule_v2.xlsx` while `config.R` still points to v1: the proposed rows are the difference between v2 and the current calendar (v1 plus the log).

## When something goes wrong

| Message | Meaning and fix |
|---|---|
| `Change 'C006': 0 entries match (...)` | The entry in `from_year` / `from_code` does not exist in the current calendar. Check the year, the code spelling, and whether an earlier change already moved it. |
| `Change 'C006': 2 entries match` | Two identical entries in the calendar; should not happen. Report it. |
| `... would duplicate an existing entry` / `add duplicates an existing entry` | The target cell already has that code. |
| `move to the same year; use recode` | You used move to change only the code. |
| `Duplicate change_id '...'` | Two rows share an id. |
| `to_code '...' not in codes.csv` / `Unknown code in spreadsheet` | Typo in the code, or a new code not yet in `data/codes.csv`. |
| `lacks column(s)` | The CSV was saved with semicolons or lost its header. Save as CSV UTF-8 (comma delimited). |
| `rec_defined must be TRUE, FALSE or blank` | Excel translated TRUE (e.g. VERDADEIRO). Type TRUE/FALSE by hand. |
| `not valid UTF-8` | The CSV was saved in another encoding. Save as CSV UTF-8. |
| `Set the working directory to the project folder` | Run from the project folder or open `scrs-calendar.Rproj`. |
| `Stock(s) in the spreadsheet but missing from stocks.csv` (or the reverse) | The spreadsheet and `data/stocks.csv` list different stocks. Add the row to `stocks.csv`. |

## Checklist for each change

1. Row(s) in `data/calendar_changes.csv` with a new id, date, reason and author.
2. `data/stocks.csv` and `data/open_issues.csv` updated if the explanation changed.
3. `Rscript run.R` runs and the summary makes sense.
4. Dashboard and tracked spreadsheet checked.
5. Tests pass.
6. Commit with the id in the message.
