"""Convierte una memoria en Markdown a PDF (markdown -> HTML -> xhtml2pdf).

Uso:  python md_a_pdf.py <entrada.md> <salida.pdf>
"""
import sys

import markdown
from xhtml2pdf import pisa

CSS = """
@page { size: A4; margin: 16mm 15mm; }
body { font-family: Helvetica; font-size: 9.2pt; color: #111; line-height: 1.35; }
h1 { font-size: 16pt; color: #0b3d6b; border-bottom: 2px solid #0b3d6b; padding-bottom: 3px; }
h2 { font-size: 12.5pt; color: #0b3d6b; margin-top: 14px; }
h3 { font-size: 10.5pt; color: #222; margin-top: 10px; }
table { border-collapse: collapse; width: 100%; margin: 6px 0 10px 0; }
th, td { border: 1px solid #888; padding: 3px 5px; font-size: 8.4pt; vertical-align: top; text-align: left; }
th { background-color: #dbe6f0; }
pre { font-family: Courier; font-size: 7.8pt; background-color: #f2f2f2; border: 1px solid #ccc;
      padding: 5px; margin: 5px 0 10px 0; }
code { font-family: Courier; font-size: 8pt; }
ul, ol { margin: 3px 0 8px 16px; }
li { margin-bottom: 2px; }
blockquote { color: #444; font-style: italic; margin-left: 12px; }
"""


def convert(md_path: str, pdf_path: str) -> int:
    with open(md_path, encoding="utf-8") as fh:
        text = fh.read()
    body = markdown.markdown(text, extensions=["tables", "fenced_code", "sane_lists"])
    html = (
        "<html><head><meta charset='utf-8'><style>"
        + CSS
        + "</style></head><body>"
        + body
        + "</body></html>"
    )
    with open(pdf_path, "wb") as out:
        result = pisa.CreatePDF(html, dest=out, encoding="utf-8")
    return result.err


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    errors = convert(sys.argv[1], sys.argv[2])
    print("OK" if errors == 0 else f"ERRORES: {errors}")
    sys.exit(0 if errors == 0 else 1)
