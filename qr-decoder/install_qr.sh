#!/bin/bash
# تركيب خدمة قراءة QR جنب n8n (ما بتنفتح للإنترنت)
set -e
mkdir -p ~/qr-decoder && cd ~/qr-decoder
cat > app.py <<'PYEOF'
"""
QR decoder for invoices (runs next to n8n, not exposed to the internet).

POST /decode  with the raw file bytes as the body (image or PDF).
Returns JSON:
  {
    "found": true/false,
    "codes": ["raw text of every QR found"],
    "zatca": {seller_name, vat_number, timestamp, total, vat, phase} or null
  }
"""
import base64
import io
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import cv2
import numpy as np
from PIL import Image, ImageOps

try:
    import zxingcpp  # strongest decoder, used first when available
except Exception:  # pragma: no cover
    zxingcpp = None

try:
    import pypdfium2 as pdfium
except Exception:  # pragma: no cover
    pdfium = None

MAX_BYTES = 25 * 1024 * 1024
PDF_PAGES = 3
PDF_SCALE = 200 / 72  # 200 dpi

ZATCA_TAGS = {1: "seller_name", 2: "vat_number", 3: "timestamp", 4: "total", 5: "vat"}


# ---------- reading the file into images ----------
def to_images(data: bytes):
    if data[:5] == b"%PDF-":
        if pdfium is None:
            return []
        pdf = pdfium.PdfDocument(data)
        out = []
        for i in range(min(len(pdf), PDF_PAGES)):
            out.append(pdf[i].render(scale=PDF_SCALE).to_pil().convert("RGB"))
        return out
    img = Image.open(io.BytesIO(data))
    img = ImageOps.exif_transpose(img).convert("RGB")
    return [img]


# ---------- finding QR codes ----------
def _zxing(img):
    if zxingcpp is None:
        return []
    try:
        return [r.text for r in zxingcpp.read_barcodes(img) if r.text]
    except Exception:
        return []


_cv = cv2.QRCodeDetector()


def _opencv(img):
    arr = cv2.cvtColor(np.array(img), cv2.COLOR_RGB2GRAY)
    found = []
    try:
        ok, texts, _, _ = _cv.detectAndDecodeMulti(arr)
        if ok:
            found += [t for t in texts if t]
    except Exception:
        pass
    if not found:
        try:
            t, _, _ = _cv.detectAndDecode(arr)
            if t:
                found.append(t)
        except Exception:
            pass
    return found


def _variants(img):
    """The photo as is, then helpers for small or blurry QR codes."""
    yield img
    w, h = img.size
    if max(w, h) < 2500:
        yield img.resize((w * 2, h * 2), Image.LANCZOS)
    gray = ImageOps.autocontrast(ImageOps.grayscale(img)).convert("RGB")
    yield gray
    if max(w, h) > 3000:
        s = 2000 / max(w, h)
        yield img.resize((int(w * s), int(h * s)), Image.LANCZOS)


def find_codes(images):
    codes = []
    for img in images:
        for v in _variants(img):
            got = _zxing(v) or _opencv(v)
            for t in got:
                if t not in codes:
                    codes.append(t)
            if got:
                break
    return codes


# ---------- reading the Saudi (ZATCA) QR ----------
def parse_tlv(raw: bytes):
    i, out = 0, {}
    while i + 2 <= len(raw):
        tag, length = raw[i], raw[i + 1]
        i += 2
        if tag == 0 or i + length > len(raw):
            return None
        out[tag] = raw[i:i + length]
        i += length
    return out if i == len(raw) else None


def parse_zatca(text: str):
    try:
        raw = base64.b64decode(text.strip() + "=" * (-len(text.strip()) % 4), validate=False)
    except Exception:
        return None
    tlv = parse_tlv(raw)
    if not tlv or not all(t in tlv for t in (1, 2, 4, 5)):
        return None
    res = {}
    for tag, name in ZATCA_TAGS.items():
        if tag in tlv:
            try:
                res[name] = tlv[tag].decode("utf-8").strip()
            except UnicodeDecodeError:
                return None
    for k in ("total", "vat"):
        try:
            res[k] = round(float(res[k].replace(",", "")), 2)
        except Exception:
            res[k] = None
    res["vat_number"] = "".join(ch for ch in res.get("vat_number", "") if ch.isdigit())
    res["phase"] = 2 if 6 in tlv else 1
    return res


def decode(data: bytes):
    codes = find_codes(to_images(data))
    zatca = None
    for c in codes:
        zatca = parse_zatca(c)
        if zatca:
            break
    return {"found": bool(codes), "codes": codes[:5], "zatca": zatca}


# ---------- tiny web server ----------
class Handler(BaseHTTPRequestHandler):
    def _send(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self._send(200, {"ok": True, "zxing": zxingcpp is not None, "pdf": pdfium is not None})
        else:
            self._send(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/decode":
            return self._send(404, {"error": "not found"})
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0 or n > MAX_BYTES:
            return self._send(400, {"error": "empty or too large", "found": False, "codes": [], "zatca": None})
        try:
            self._send(200, decode(self.rfile.read(n)))
        except Exception as e:
            self._send(200, {"error": str(e)[:200], "found": False, "codes": [], "zatca": None})

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
PYEOF
cat > Dockerfile <<'DEOF'
FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends libglib2.0-0 && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir opencv-python-headless pypdfium2 pillow numpy && (pip install --no-cache-dir zxing-cpp || true)
WORKDIR /app
COPY app.py .
USER nobody
EXPOSE 8000
CMD ["python", "app.py"]
DEOF
echo "== Building (takes 2-5 minutes) =="
sudo docker build -t qr-decoder .
N8N=$(sudo docker ps --format '{{.Names}} {{.Image}}' | awk 'tolower($0) ~ /n8n/ {print $1; exit}')
NET=$(sudo docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{"\n"}}{{end}}' "$N8N" | head -1)
echo "n8n container: $N8N   network: $NET"
sudo docker rm -f qr-decoder >/dev/null 2>&1 || true
sudo docker run -d --name qr-decoder --restart unless-stopped --network "$NET" --memory 512m qr-decoder
sleep 3
echo "== Test from n8n =="
sudo docker exec "$N8N" wget -qO- http://qr-decoder:8000/health && echo && echo "✅ DONE"
