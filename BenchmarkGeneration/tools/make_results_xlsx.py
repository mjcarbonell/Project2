"""Build results_comparison.xlsx from every finished run.

Reads CustomDataSet_T1/<genre>/results.txt and CustomDataSet_T2/<genre>/results.txt and writes one
workbook with a Results sheet (TP, FN, FP, recall, precision per run and detector), genre x detector
grids for recall and precision, and Notes. Run from the BenchmarkGeneration folder:

    python tools/make_results_xlsx.py [output.xlsx]

Needs openpyxl (pip install openpyxl). Runs written before Evaluate.rsc printed FN and FP are skipped.
"""
import os
import re
import sys

from openpyxl import Workbook
from openpyxl.formatting.rule import ColorScaleRule
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # BenchmarkGeneration
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "results_comparison.xlsx")
DETECTOR_ORDER = ["NiCad", "CPD", "Duplo", "CloneWorks", "Scorpio", "Tamer", "StoneDetector"]

F = "Arial"
BOLD, NORM, BLUE = Font(name=F, bold=True), Font(name=F), Font(name=F, color="0000FF")
FILL = PatternFill("solid", fgColor="DDE4EE")
LINE = Border(bottom=Side(style="thin", color="BFBFBF"))


def scale():
    return ColorScaleRule(start_type="num", start_value=0, start_color="F8696B",
                          mid_type="num", mid_value=0.5, mid_color="FFEB84",
                          end_type="num", end_value=1, end_color="63BE7B")


def read_runs():
    """List of rows: (clone type, genre, detector, injected, fn, tp, fp, source)."""
    rows, skipped = [], []
    for t in ("T1", "T2"):
        base = os.path.join(ROOT, f"CustomDataSet_{t}")
        if not os.path.isdir(base):
            continue
        for genre in sorted(os.listdir(base)):
            src = f"CustomDataSet_{t}/{genre}/results.txt"
            path = os.path.join(ROOT, src)
            if not os.path.isfile(path):
                continue
            text = open(path, encoding="utf8").read()
            if "(FN):" not in text:
                skipped.append(src)
                continue
            for block in re.split(r"\n== ", "\n" + text)[1:]:
                det = block.split(" ==")[0].strip()

                def num(pat):
                    return int(re.search(pat, block).group(1))

                truth, reported = num(r"ground truth pairs:\s+(\d+)"), num(r"reported pairs:\s+(\d+)")
                tp, fn, fp = num(r"recall:\s+(\d+)/"), num(r"\(FN\):\s+(\d+)"), num(r"\(FP\):\s+(\d+)")
                if tp + fn != truth or tp + fp != reported:
                    print(f"warning: {src} {det}: TP + FN or TP + FP does not add up")
                rows.append((f"Type-{t[1]}", genre, det, truth, fn, tp, fp, src))
    return rows, skipped


def results_sheet(wb, rows):
    ws = wb.active
    ws.title = "Results"
    ws.append(["Clone type", "Genre", "Detector", "Injected pairs = size(truth)", "False Negatives",
               "True Positives", "False Positives", "Recall = TP / (TP + FN)", "Precision = TP / (TP + FP)",
               "Check: TP + FN = Injected", "Source"])
    for c in ws[1]:
        c.font, c.fill = BOLD, FILL
        c.alignment = Alignment(wrap_text=True, vertical="center")
    for ctype, genre, det, truth, fn, tp, fp, src in rows:
        ws.append([ctype, genre, det, truth, fn, tp, fp])
        i = ws.max_row
        ws.cell(i, 8, f'=IF(F{i}+E{i}=0,"",F{i}/(F{i}+E{i}))')
        ws.cell(i, 9, f'=IF(F{i}+G{i}=0,"",F{i}/(F{i}+G{i}))')
        ws.cell(i, 10, f'=IF(F{i}+E{i}=D{i},"OK","MISMATCH")')
        ws.cell(i, 11, src)
        for c in ws[i]:
            c.font, c.border = NORM, LINE
        for col in (4, 5, 6, 7):
            ws.cell(i, col).font = BLUE
            ws.cell(i, col).number_format = "#,##0"
        for col in (8, 9):
            ws.cell(i, col).number_format = "0.0%"
    last = ws.max_row
    for k, w in enumerate([11, 17, 12, 14, 11, 11, 11, 14, 15, 14, 40], 1):
        ws.column_dimensions[get_column_letter(k)].width = w
    ws.row_dimensions[1].height = 45
    ws.freeze_panes = "D2"
    ws.auto_filter.ref = f"A1:K{last}"
    for col in ("H", "I"):
        ws.conditional_formatting.add(f"{col}2:{col}{last}", scale())
    return last


def grid_sheet(wb, title, col, last, genres, detectors):
    sh = wb.create_sheet(title)
    sh["A1"] = f"{title} by genre and detector (from 'Results')"
    sh["A1"].font = Font(name=F, bold=True, size=12)
    row = 3
    for t in ("Type-1", "Type-2"):
        sh.cell(row, 1, t).font = BOLD
        row += 1
        hdr = row
        sh.cell(row, 1, "Genre")
        for j, d in enumerate(detectors, 2):
            sh.cell(row, j, d)
        for j in range(1, len(detectors) + 2):
            sh.cell(row, j).font, sh.cell(row, j).fill = BOLD, FILL
        for g in genres:
            row += 1
            sh.cell(row, 1, g).font = NORM
            for j in range(2, len(detectors) + 2):
                c = get_column_letter(j)
                cell = sh.cell(row, j, f'=IFERROR(INDEX(Results!${col}$2:${col}${last},MATCH(1,INDEX('
                                        f'(Results!$A$2:$A${last}="{t}")*(Results!$B$2:$B${last}=$A{row})'
                                        f'*(Results!$C$2:$C${last}={c}${hdr}),0),0)),"n/a")')
                cell.number_format, cell.font = "0.0%", NORM
                cell.alignment = Alignment(horizontal="center")
        sh.conditional_formatting.add(f"B{hdr + 1}:{get_column_letter(len(detectors) + 1)}{row}", scale())
        row += 2
    sh.cell(row, 1, "n/a: no run for that clone type and genre (Duplo is run for Type-1 only).").font = \
        Font(name=F, italic=True)
    sh.column_dimensions["A"].width = 18
    for j in range(2, len(detectors) + 2):
        sh.column_dimensions[get_column_letter(j)].width = 13


def notes_sheet(wb, pairs, skipped):
    nt = wb.create_sheet("Notes")
    notes = [
        ("Built by", "tools/make_results_xlsx.py from every CustomDataSet_T1|T2/<genre>/results.txt."),
        ("Confidence level", 0.95),
        ("Z (two-sided)", "=NORMSINV(1-(1-B2)/2)"),
        ("Injected pairs per run", pairs),
        ("Worst-case recall margin (p = 0.5)", "=B3*SQRT(0.25/B4)"),
        ("Margin source", "Cochran (1977): e = Z * sqrt(p(1-p)/n). Covers recall only."),
        ("TP, FN, FP", "Copied from each results.txt (blue). TP = injected pairs found, FN = injected pairs missed, "
                       "FP = reported pairs that are not a new injected clone (wrong reports and duplicate reports)."),
        ("FP and precision", "FP is an upper bound: accidental clones between generated methods count as false "
                             "positives, so precision is a lower bound."),
        ("Duplo", "Type-1 only. Recall underestimated: it reports a wrong line number in one file when matching "
                  "lines sit at different positions."),
        ("Scorpio", "Patched TinyPDG (method coverage, see tools/scorpio-method-coverage.patch). Not the stock tool."),
        ("Generation settings", "Not recorded in results.txt; see the experiment log in README.md."),
        ("Skipped (old format)", ", ".join(skipped) or "none"),
    ]
    for i, (k, v) in enumerate(notes, 1):
        nt.cell(i, 1, k).font = BOLD
        c = nt.cell(i, 2, v)
        c.font = BLUE if i in (2, 4) else NORM
        c.alignment = Alignment(wrap_text=True, vertical="top")
    nt["B2"].number_format = "0%"
    nt["B3"].number_format = "0.000"
    nt["B5"].number_format = "0.0%"
    nt.column_dimensions["A"].width = 34
    nt.column_dimensions["B"].width = 110


def main():
    rows, skipped = read_runs()
    if not rows:
        sys.exit("No results.txt with FN and FP found under CustomDataSet_T1 or CustomDataSet_T2.")
    genres = sorted({r[1] for r in rows})
    found = {r[2] for r in rows}
    detectors = [d for d in DETECTOR_ORDER if d in found] + sorted(found - set(DETECTOR_ORDER))
    pairs = max(r[3] for r in rows)
    wb = Workbook()
    last = results_sheet(wb, rows)
    grid_sheet(wb, "Recall", "H", last, genres, detectors)
    grid_sheet(wb, "Precision", "I", last, genres, detectors)
    notes_sheet(wb, pairs, skipped)
    wb.save(OUT)
    print(f"wrote {OUT}: {len(rows)} rows from {len({(r[0], r[1]) for r in rows})} runs")
    for s in skipped:
        print(f"skipped (old format, rerun to include): {s}")
    if len({r[3] for r in rows}) > 1:
        print("note: runs have different numbers of injected pairs; the margin in Notes uses the largest")


if __name__ == "__main__":
    main()
