"""Reference parser for the university timetable grid and exam date sheet.
Python prototype of the rules in SPEC section 6.8 / 6.12. Used only to validate the rules
on the real files and to generate expected outputs (test fixtures) for the Dart tests."""
import re, sys, json, datetime as dt
import openpyxl

TIME_RANGE = re.compile(r'(\d{1,2})[:.](\d{2})\s*(am|pm)?\s*[-–~]\s*(\d{1,2})[:.](\d{2})\s*(am|pm)?', re.I)
DAYS = {"mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6, "sun": 7}
CODE = re.compile(r'(?<![A-Za-z])([A-Za-z]{1,4})\s*-?\s*(\d{3})(?!\d)')
ROOM = re.compile(r'(?i)(?<![A-Za-z])(?:R\s?-?\s?(\d{2,3})(?!\d)|LAB\s*-?\s*0?(\d{1,2})(?:\s*/\s*R?(\d{3}))?(?:\s*\+\s*(E\d+))?)')
TITLE = re.compile(r'(?i)\b(Dr|Mr|Ms|Mrs|Miss|Prof|Engr|Eng|Hafiz)\b\.?\s*,?\s*')
NON_CLASS = re.compile(r'(?i)lunch|prayer|meeting|break')


def norm_space(s):
    return re.sub(r'\s+', ' ', str(s)).strip()


def to_minutes(h, m, ampm, ref_pm=False):
    h, m = int(h), int(m)
    if ampm:
        ampm = ampm.lower()
        if ampm == 'pm' and h != 12:
            h += 12
        if ampm == 'am' and h == 12:
            h = 0
    elif 1 <= h <= 7:  # no am/pm written: university hours 8:00-19:59, so 1-7 means pm
        h += 12
    return h * 60 + m


def parse_time_range(text):
    m = TIME_RANGE.search(str(text))
    if not m:
        return None
    h1, m1, ap1, h2, m2, ap2 = m.groups()
    ap1 = ap1 or None
    start = to_minutes(h1, m1, ap1)
    end = to_minutes(h2, m2, ap2)
    if end <= start:
        end += 12 * 60 if end + 12 * 60 > start else 0
    return start, end


def hhmm(mins):
    return f"{mins // 60:02d}:{mins % 60:02d}"


def find_code(text):
    for m in CODE.finditer(text):
        letters, digits = m.group(1), m.group(2)
        if letters.upper() in ('R', 'LAB', 'E'):
            continue
        return (letters.upper() + digits), m
    return None, None


def session_type(text):
    t = text
    if re.search(r'\(\s*T\s*\)|-\s*\(?T\)?(?![a-z])', t):
        return 'lecture'
    if re.search(r'(?i)\(\s*[LP]\s*\)|-\s*\(?L\)?(?![a-z])|\d{3}\s*-?\s*L\b|\bLab\b(?!\s*-?\s*\d)|\bLAB\(|Lab\(|\bPractical', t):
        return 'lab'
    return 'lecture'


def find_room(text):
    rooms = []
    for m in ROOM.finditer(text):
        r, lab, labroom, extra = m.groups()
        if r:
            rooms.append(f"R{int(r):03d}")
        elif lab:
            s = f"Lab {int(lab)}"
            if labroom:
                s += f" (R{labroom})"
            if extra:
                s += f" + {extra}"
            rooms.append(s)
    return rooms[-1] if rooms else None


def find_teacher(text):
    m = TITLE.search(text)
    if not m:
        return None
    title = m.group(1).capitalize()
    rest = text[m.end():]
    name = re.split(r'\s*(?:\(|\)|(?<![A-Za-z])R\s?-?\d{2,3}(?!\d)|Lab|LAB|$)', rest)[0]
    name = norm_space(name).strip(' ,.-')
    return f"{title}. {name}" if name else None


def course_name(text, code_match):
    if code_match.start() > 3:  # code in the middle, e.g. "E-Comerece (SE346) ..."
        name = text[:code_match.start()]
    else:
        name = text[code_match.end():]
    name = re.split(r'(?i)\(\s*(?:dr|mr|ms|prof|engr)\b|\b(?:dr|mr|ms|mrs|prof|engr|hafiz)\.?\s|(?<![A-Za-z])R\s?-?\d{2,3}(?!\d)|\bLAB\s*\d|\bLab\s*-?\d', name)[0]
    name = re.sub(r'\(\s*[TLP]\s*\)|^\s*-?\s*\(?[TL]\)?\s+|^\s*L\s+', ' ', name)
    name = re.sub(r'\(QR\d\)|\(QR\d-.*', '', name)
    name = norm_space(name).strip(' -(,')
    return name or None


def parse_cell_text(raw):
    text = norm_space(raw)
    code, cm = find_code(text)
    if not code:
        return {"kind": "other", "text": text}
    return {"kind": "class", "code": code, "name": course_name(text, cm), "type": session_type(text),
            "room": find_room(text), "teacher": find_teacher(text), "text": text}


def merged_lookup(ws):
    look = {}
    for rng in ws.merged_cells.ranges:
        tl = ws.cell(rng.min_row, rng.min_col).value
        for r in range(rng.min_row, rng.max_row + 1):
            for c in range(rng.min_col, rng.max_col + 1):
                look[(r, c)] = (tl, rng)
    return look


def parse_grid(ws):
    look = merged_lookup(ws)

    def val(r, c):
        if (r, c) in look:
            return look[(r, c)][0]
        return ws.cell(r, c).value

    # header row: the first row with >= 3 time ranges
    header = None
    for r in range(1, min(ws.max_row, 30) + 1):
        times = [c for c in range(1, ws.max_column + 1) if val(r, c) and parse_time_range(val(r, c))]
        if len(times) >= 3:
            header = r
            break
    if header is None:
        return None
    time_cols = {c: parse_time_range(val(header, c)) for c in range(1, ws.max_column + 1)
                 if val(header, c) and parse_time_range(val(header, c))}
    label_cols = [c for c in range(1, min(time_cols) )]
    day_col = next((c for c in label_cols if re.search(r'(?i)day', str(val(header, c) or ''))), label_cols[0])
    batch_col = next((c for c in label_cols if re.search(r'(?i)class|batch|section', str(val(header, c) or ''))), label_cols[-1])

    sessions, others, problems = [], [], []
    current_day = None
    for r in range(header + 1, ws.max_row + 1):
        dv = val(r, day_col)
        if dv:
            key = str(dv).strip().lower()[:3]
            if key in DAYS:
                current_day = DAYS[key]
        batch = val(r, batch_col)
        if not batch or current_day is None:
            continue
        batch = norm_space(batch)
        cols = sorted(time_cols)
        row_items = []
        for c in cols:
            v = val(r, c)
            if v is None or norm_space(v) == '':
                continue
            rng = look.get((r, c), (None, None))[1]
            row_items.append((c, norm_space(v), rng))
        # merge adjacent identical classes (same code + type) and horizontal merged ranges
        merged = []
        for c, text, rng in row_items:
            p = parse_cell_text(text)
            start, end = time_cols[c]
            if p["kind"] == "other":
                if len(text) > 2:
                    # meetings, breaks, prayer: listed as "other items", never imported as classes.
                    # A time written inside the cell ("GRC Meeting (1:15 pm - 2:40 pm)") wins over the column time.
                    own = parse_time_range(text)
                    if own:
                        start, end = own
                    others.append({"batch": batch, "day": current_day, "start": hhmm(start), "end": hhmm(end),
                                   "text": text, "cell": f"{openpyxl.utils.get_column_letter(c)}{r}",
                                   "routine": bool(NON_CLASS.search(text) and re.search(r'(?i)lunch|prayer|break', text))})
                else:
                    problems.append({"cell": f"{openpyxl.utils.get_column_letter(c)}{r}", "text": text,
                                     "reason": "Not a class (too short)"})
                continue
            prev = merged[-1] if merged else None
            adjacent = prev and prev["last_col"] in (c - 1,) and prev["code"] == p["code"] and prev["type"] == p["type"]
            if adjacent:
                prev["end_min"] = end
                prev["last_col"] = c
                prev["cells"].append(f"{openpyxl.utils.get_column_letter(c)}{r}")
                if not prev["room"] and p["room"]:
                    prev["room"] = p["room"]
            else:
                merged.append({**p, "batch": batch, "day": current_day, "start_min": start, "end_min": end,
                               "last_col": c, "cells": [f"{openpyxl.utils.get_column_letter(c)}{r}"]})
        for m in merged:
            sessions.append({"batch": m["batch"], "day": m["day"], "start": hhmm(m["start_min"]),
                             "end": hhmm(m["end_min"]), "code": m["code"], "name": m["name"],
                             "type": m["type"], "room": m["room"], "teacher": m["teacher"],
                             "cells": m["cells"], "text": m["text"]})
    batches = sorted({s["batch"] for s in sessions} | set())
    return {"header_row": header, "time_slots": [[hhmm(a), hhmm(b)] for a, b in time_cols.values()],
            "sessions": sessions, "others": others, "problems": problems, "batches": batches}


BATCH_TOKEN = re.compile(r'(?i)\b(BSCS|BSIT|BSSE|BSAI|BSDS|MSCS|MSDS|PhD\s*CS)\b\s*(F\d{2}|S\d{2})?\s*\(?\s*([A-D])?\s*\)?')


def batch_tokens(text):
    out = []
    for part in re.split(r'/', str(text)):
        m = BATCH_TOKEN.search(part)
        if m:
            prog = re.sub(r'\s+', '', m.group(1).upper())
            out.append((prog, (m.group(2) or '').upper() or None, (m.group(3) or '').upper() or None))
        elif re.search(r'(?i)^\s*miss', part):
            out.append(("MISC", None, None))
    return out


def batch_matches(sheet_batch_text, my_batch):
    """my_batch like 'BSCS F23 A'."""
    m = BATCH_TOKEN.search(my_batch)
    prog, intake, sec = re.sub(r'\s+', '', m.group(1).upper()), (m.group(2) or '').upper(), (m.group(3) or '').upper()
    for p, i, s in batch_tokens(sheet_batch_text):
        if p == prog and (i is None or i == intake) and (s is None or s == sec):
            return True
    return False


DATE = re.compile(r'(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})')


def parse_exam_sheet(ws):
    look = merged_lookup(ws)

    def val(r, c):
        if (r, c) in look:
            rng = look[(r, c)][1]
            # vertical merges in the time/date column carry their value down; horizontal ones too
            return look[(r, c)][0]
        return ws.cell(r, c).value

    header = None
    for r in range(1, 20):
        row = [str(ws.cell(r, c).value or '') for c in range(1, ws.max_column + 1)]
        if any(re.search(r'(?i)course', x) for x in row) and any(re.search(r'(?i)batch', x) for x in row):
            header = r
            cols = {k: next(i + 1 for i, x in enumerate(row) if re.search(pat, x, re.I))
                    for k, pat in {"date": r'date', "course": r'course', "teacher": r'instructor|teacher',
                                   "batch": r'batch', "room": r'room|venue'}.items()
                    if any(re.search(pat, x, re.I) for x in row)}
            break
    title = ' '.join(str(ws.cell(r, c).value or '') for r in range(1, header) for c in range(1, 4))
    kind = 'final' if re.search(r'(?i)final|terminal', title) else 'mid'
    exams, date, slot = [], None, None
    for r in range(header + 1, ws.max_row + 1):
        a = ws.cell(r, cols["date"]).value
        a_merged = val(r, cols["date"])
        if a and DATE.search(str(a)):
            d, mth, y = map(int, DATE.search(str(a)).groups())
            date = dt.date(y, mth, d)
            continue
        tr = parse_time_range(a_merged) if a_merged and not DATE.search(str(a_merged)) else None
        if tr:
            slot = tr
        course = ws.cell(r, cols["course"]).value
        if not course or date is None or slot is None:
            continue
        ctext = norm_space(course)
        code, cm = find_code(ctext)
        name = course_name(ctext, cm) if code else ctext
        exams.append({"kind": kind, "date": date.isoformat(), "start": hhmm(slot[0]), "end": hhmm(slot[1]),
                      "code": code, "name": name, "lab": bool(code and session_type(ctext) == 'lab'),
                      "teachers": norm_space(ws.cell(r, cols["teacher"]).value or '') if "teacher" in cols else None,
                      "batches": norm_space(ws.cell(r, cols["batch"]).value or ''),
                      "room": norm_space(ws.cell(r, cols["room"]).value or '') or None if "room" in cols else None,
                      "row": r})
    return {"kind": kind, "exams": exams}


if __name__ == '__main__':
    mode, path = sys.argv[1], sys.argv[2]
    wb = openpyxl.load_workbook(path, data_only=True)
    if mode == 'grid':
        res = parse_grid(wb.worksheets[0])
        print(json.dumps(res, indent=1)[:200])
    else:
        print(json.dumps(parse_exam_sheet(wb.worksheets[0]), indent=1)[:200])
