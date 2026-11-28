import os
import pypdf

folder = r"C:\Project\Proyecto_de_tesis_TP1\docs\REPORTE pdf CLINICO"
pdf_files = sorted([f for f in os.listdir(folder) if f.endswith(".pdf")])

for fname in pdf_files:
    fpath = os.path.join(folder, fname)
    print(f"\n==========================================")
    print(f"FILE: {fname}")
    try:
        reader = pypdf.PdfReader(fpath)
        print(f"Total Pages: {len(reader.pages)}")
        info = reader.metadata
        if info:
            print(f"Title: {info.title}")
            print(f"Author: {info.author}")
        for idx, page in enumerate(reader.pages):
            text = page.extract_text() or ""
            lines = [l.strip() for l in text.split("\n") if l.strip()]
            print(f"--- Page {idx + 1} ({len(lines)} lines) ---")
            print("Preview first 15 lines:")
            for l in lines[:15]:
                print(f"  {l}")
            # Look for common clinical sections
            keywords = ["informe", "paciente", "radiograf", "hallazgo", "diagnostico", "conclusi", "fdi", "pieza", "zona", "maxilar", "mandibula", "interpretacion", "observacion", "recomendaci"]
            found_sec = [l for l in lines if any(k in l.lower() for k in keywords) and len(l) < 80]
            print(f"Key Section Headings detected ({len(found_sec)}):")
            for s in found_sec[:10]:
                print(f"    * {s}")
    except Exception as e:
        print(f"Error reading {fname}: {e}")
