"""Synthetic Microsoft To Do tables for the isolated macOS smoke test."""
import csv
import pathlib
import sys
import zipfile
from xml.sax.saxutils import escape

root = pathlib.Path("build")
header = "清单 任务 状态 重要性 截止时间 提醒时间 创建时间 完成时间 步骤 备注 附件 清单ID 任务ID".split()
rows = [
    ["工作", "确认下周会议安排", "未完成", "高", "2026-12-25", "2026-12-24 08:00",
     "2026-12-15", "", "☑ 确认时间\n☐ 发邀请", '议程, "一月"\n第二行', "计划.pdf", "L1", "id1"],
    ["生活", "整理照片", "completed", "normal", "", "", "", "2026-12-11", "", "", "", "L2", "id2"],
    ["阅读", "借阅新书", "notStarted", "low", "", "", "", "", "", "", "", "L3", "id3"],
]
if "--english" in sys.argv:
    header = ["List", "Task", "Status", "Importance", "Due Date", "Reminder", "Created", "Completed Date",
              "Steps", "Notes", "Attachments", "List ID", "Task ID"]
    rows = [
        ["Work", "Confirm next week's meeting", "notStarted", "high", "2026-12-25", "2026-12-24 08:00",
         "2026-12-15", "", "☑ Confirm the time\n☐ Send invites", 'Agenda, "January"\nSecond line', "plan.pdf", "L1", "id1"],
        ["Home", "Sort photos", "completed", "normal", "", "", "", "2026-12-11", "", "", "", "L2", "id2"],
        ["Reading", "Borrow a new book", "notStarted", "low", "", "", "", "", "", "", "", "L3", "id3"],
    ]
shared = rows[0][0]
with (root / "Microsoft To Do.csv").open("w", encoding="utf-8-sig", newline="") as f:
    csv.writer(f).writerows([header, *rows, rows[0]])
with zipfile.ZipFile(root / "import.xlsx", "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("xl/workbook.xml", '<workbook xmlns:r="urn:relationships"><sheets><sheet name="任务" r:id="rId1"/></sheets></workbook>')
    z.writestr("xl/_rels/workbook.xml.rels", '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>')
    z.writestr("xl/sharedStrings.xml", f"<sst><si><r><t>{shared[0]}</t></r><r><t>{shared[1:]}</t></r></si></sst>")
    document = ["<worksheet><sheetData>"]
    for i, row in enumerate([header, *rows], 1):
        document.append("<row>")
        for j, value in enumerate(row):
            ref = f"{chr(65+j)}{i}"
            if i == 2 and j == 0:
                document.append('<c r="A2" t="s"><v>0</v></c>')
            elif i == 2 and j == 4:
                document.append('<c r="E2"><v>45292</v></c>')
            elif value:
                document.append(f'<c r="{ref}" t="inlineStr"><is><t>{escape(value)}</t></is></c>')
        document.append("</row>")
    document.append("</sheetData></worksheet>")
    z.writestr("xl/worksheets/sheet1.xml", "".join(document))
