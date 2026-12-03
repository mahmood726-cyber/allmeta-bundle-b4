"""Figure 1 assembly: stack the two Edge captures (A above B) with panel labels, downscale to at most 3000 px wide,
save Figure1.png (for the Word file) and Figure1.tif (RGB, LZW, 300 dpi); then re-open and verify.
python figures/totif.py   (from the archive root)"""
import json
from PIL import Image, ImageDraw, ImageFont
A, B = Image.open("figures/out/fig1A.png").convert("RGB"), Image.open("figures/out/fig1B.png").convert("RGB")
W, pad, lab = max(A.width, B.width), 40, 110
canvas = Image.new("RGB", (W, A.height + B.height + 2 * lab + pad), "white")
d = ImageDraw.Draw(canvas)
try: font = ImageFont.truetype("arialbd.ttf", 80)
except OSError: font = ImageFont.load_default()
d.text((20, 15), "A", fill="black", font=font); canvas.paste(A, (0, lab))
y = lab + A.height + pad
d.text((20, y + 15), "B", fill="black", font=font); canvas.paste(B, (0, y + lab))
if canvas.width > 3000:
    canvas = canvas.resize((3000, round(canvas.height * 3000 / canvas.width)), Image.LANCZOS)
canvas.save("figures/Figure1.png", dpi=(300, 300))
canvas.save("figures/Figure1.tif", compression="tiff_lzw", dpi=(300, 300))
t = Image.open("figures/Figure1.tif")
rep = {"file": "figures/Figure1.tif", "mode": t.mode, "size": t.size, "dpi": [float(x) for x in t.info.get("dpi", (0, 0))],
       "compression": t.info.get("compression"), "width_in": round(t.size[0] / 300, 2)}
ok = rep["mode"] == "RGB" and rep["compression"] == "tiff_lzw" and min(rep["dpi"]) >= 300
rep["check"] = "PASS" if ok else "FAIL"
open("figures/figure_check.json", "w", newline="\n").write(json.dumps(rep, indent=1) + "\n")
print(json.dumps(rep))
