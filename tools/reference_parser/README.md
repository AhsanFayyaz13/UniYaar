# Reference parser (Python): for checking only, not part of the app

`ref_parser.py` is a small Python prototype of the import rules in `docs/SPEC.md` §6.8 (class timetable) and §6.12 (exam date sheet). It was run on the university's real files to prove the rules work, and `make_fixture.py` produced `test/fixtures/expected_iiui_fcit_fall2026.json`.

The app's Dart code (`lib/logic/timetable_parser.dart`, `lib/logic/exam_sheet_parser.dart`) must follow the same rules. Its unit tests must give the same results as that JSON file for BSCS F23 A, B and C, and for the BSCS F23 midterms.

Results on the real files (Fall 2026, v2.1 timetable and v1.5 midterm sheet):

| Check | Result |
|---|---|
| Header row found | Row 7: 12 time slots, 08:30 to 19:15 (lunch 13:05–13:45 is a slot too) |
| Batches found | 18 (BSCS/BSIT F23–F26 A/B/C, plus BS MISC) |
| Class sessions found | 215, after merging double slots |
| Cells that couldn't be read | 1 (`I77` contains just "1") |
| BSCS F23 A | 10 weekly sessions in 5 courses: CS363 PDC, GC120 TBW, IT332 MAD, CS411 Compiler Construction, GC152 Introduction to Management |
| Other items in BSCS F23 rows | Faculty Meeting (Tue), GRC Meeting (Wed 13:15–14:40, time taken from the cell text) |
| Midterm sheet | 59 exam rows; 5 match BSCS F23; 6 rows have no course code and are matched by name |

To re-run it (needs Python 3 + `openpyxl`):

```
pip install openpyxl
python make_fixture.py <timetable.xlsx> <datesheet.xlsx> <output.json>
```
