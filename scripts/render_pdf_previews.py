import fitz # PyMuPDF
import os

folder = r"C:\Project\Proyecto_de_tesis_TP1\docs\REPORTE pdf CLINICO"
out_dir = r"C:\Project\Proyecto_de_tesis_TP1\docs\REPORTE pdf CLINICO\extracted_previews"
os.makedirs(out_dir, exist_ok=True)

pdf_files = sorted([f for f in os.listdir(folder) if f.endswith(".pdf")])

for fname in pdf_files:
    doc = fitz.open(os.path.join(folder, fname))
    print(f"=== {fname} ({len(doc)} pages) ===")
    for pno in range(min(len(doc), 3)):
        page = doc[pno]
        pix = page.get_pixmap(dpi=150)
        img_name = f"{fname.replace('.pdf', '')}_p{pno+1}.png"
        img_path = os.path.join(out_dir, img_name)
        pix.save(img_path)
        print(f"  Saved page {pno+1} preview: {img_name} ({pix.width}x{pix.height})")
