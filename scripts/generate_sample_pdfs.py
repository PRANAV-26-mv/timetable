"""Generate realistic sample college timetable PDFs for testing Smart Timetable AI."""
from __future__ import annotations

from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.pagesizes import landscape, A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle


SAMPLES_DIR = Path(__file__).resolve().parent.parent / "samples"


def generate_grid_timetable(output_path: Path) -> Path:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    doc = SimpleDocTemplate(
        str(output_path),
        pagesize=landscape(A4),
        leftMargin=24,
        rightMargin=24,
        topMargin=24,
        bottomMargin=24,
    )
    styles = getSampleStyleSheet()
    elements = [
        Paragraph("<b>Department of Computer Science — Semester IV Timetable</b>", styles["Title"]),
        Spacer(1, 10),
    ]

    data = [
        ["Day", "8:45 AM - 10:25 AM", "10:40 AM - 12:40 PM", "12:40 PM - 1:40 PM", "1:40 PM - 3:10 PM", "3:25 PM - 4:30 PM"],
        [
            "Monday",
            "Mathematics\nMAT201\nRoom 204\nDr. Rao",
            "Data Structures\nCS202\nLH-3\nProf. Nair",
            "LUNCH BREAK",
            "Python Programming\nCS203\nLab 2\nMr. Kumar",
            "Software Engineering\nCS204\nRoom 201\nMs. Priya",
        ],
        [
            "Tuesday",
            "Database Systems\nCS205\nRoom 302\nDr. Menon",
            "Operating Systems\nCS206\nLH-1\nProf. Iyer",
            "LUNCH BREAK",
            "Data Structures Lab\nCS202L\nLab 1\nProf. Nair",
            "FREE",
        ],
        [
            "Wednesday",
            "Mathematics\nMAT201\nRoom 204\nDr. Rao",
            "Data Structures\nCS202\nLH-3\nProf. Nair",
            "LUNCH BREAK",
            "Python Programming\nCS203\nLab 2\nMr. Kumar",
            "Software Engineering\nCS204\nRoom 201\nMs. Priya",
        ],
        [
            "Thursday",
            "Operating Systems\nCS206\nLH-1\nProf. Iyer",
            "Database Systems Lab\nCS205L\nLab 3\nDr. Menon",
            "LUNCH BREAK",
            "Computer Networks\nCS207\nRoom 305\nDr. Das",
            "Mathematics Tutorial\nMAT201\nRoom 204\nDr. Rao",
        ],
        [
            "Friday",
            "Software Engineering\nCS204\nRoom 201\nMs. Priya",
            "Computer Networks\nCS207\nRoom 305\nDr. Das",
            "LUNCH BREAK",
            "Python Lab\nCS203L\nLab 2\nMr. Kumar",
            "FREE",
        ],
        [
            "Saturday",
            "Database Systems\nCS205\nRoom 302\nDr. Menon",
            "Operating Systems\nCS206\nLH-1\nProf. Iyer",
            "LUNCH BREAK",
            "FREE",
            "FREE",
        ],
    ]

    col_widths = [80, 148, 148, 92, 148, 148]
    tbl = Table(data, colWidths=col_widths, repeatRows=1)
    tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#1e293b")),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, 0), 9),
                ("BACKGROUND", (0, 1), (0, -1), colors.HexColor("#f1f5f9")),
                ("FONTNAME", (0, 1), (0, -1), "Helvetica-Bold"),
                ("BACKGROUND", (3, 1), (3, -1), colors.HexColor("#fef3c7")),
                ("FONTSIZE", (0, 1), (-1, -1), 8),
                ("ALIGN", (0, 0), (-1, -1), "CENTER"),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("GRID", (0, 0), (-1, -1), 0.7, colors.HexColor("#94a3b8")),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    elements.append(tbl)
    doc.build(elements)
    return output_path


def generate_list_timetable(output_path: Path) -> Path:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    doc = SimpleDocTemplate(str(output_path), pagesize=A4, leftMargin=28, rightMargin=28, topMargin=28, bottomMargin=28)
    styles = getSampleStyleSheet()
    elements = [Paragraph("<b>Class Schedule — Tabular Format</b>", styles["Title"]), Spacer(1, 10)]
    data = [
        ["Day", "Time", "Code", "Subject", "Room", "Faculty"],
        ["Monday", "09:00 AM - 10:30 AM", "CS301", "Algorithms", "Room 101", "Dr. Kapoor"],
        ["Monday", "11:00 AM - 12:30 PM", "CS302", "Computer Architecture", "LH-2", "Prof. Verma"],
        ["Tuesday", "09:00 AM - 11:00 AM", "CS303L", "Networks Lab", "Lab 4", "Mr. Joshi"],
        ["Wednesday", "10:00 AM - 11:30 AM", "CS304", "Machine Learning", "Room 208", "Dr. Sen"],
    ]
    tbl = Table(data, repeatRows=1)
    tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#2563eb")),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("GRID", (0, 0), (-1, -1), 0.6, colors.grey),
                ("ALIGN", (0, 0), (-1, -1), "CENTER"),
                ("TOPPADDING", (0, 0), (-1, -1), 7),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
            ]
        )
    )
    elements.append(tbl)
    doc.build(elements)
    return output_path


if __name__ == "__main__":
    p1 = generate_grid_timetable(SAMPLES_DIR / "sample_timetable.pdf")
    p2 = generate_list_timetable(SAMPLES_DIR / "sample_list_timetable.pdf")
    print(f"Generated: {p1}")
    print(f"Generated: {p2}")
