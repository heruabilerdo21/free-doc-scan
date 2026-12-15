/* ============================================================================
 * FreeDoc Scan — Pure-JS Document Processing, Perspective Warp, PDF & OCR
 * ============================================================================ */

window.ScanEngines = (() => {
  function clamp(v) {
    return v < 0 ? 0 : v > 255 ? 255 : v;
  }

  function loadImage(src) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.crossOrigin = 'anonymous';
      img.onload = () => resolve(img);
      img.onerror = reject;
      img.src = src;
    });
  }

  /* 1. Gaussian Elimination Solver for 8x8 Homography Matrix */
  function solveLinear8(A, b) {
    const n = 8;
    const M = A.map((row, i) => [...row, b[i]]);
    for (let i = 0; i < n; i++) {
      let maxRow = i;
      for (let k = i + 1; k < n; k++) {
        if (Math.abs(M[k][i]) > Math.abs(M[maxRow][i])) maxRow = k;
      }
      [M[i], M[maxRow]] = [M[maxRow], M[i]];
      const pivot = M[i][i] || 1e-12;
      for (let j = i; j <= n; j++) M[i][j] /= pivot;
      for (let k = 0; k < n; k++) {
        if (k === i) continue;
        const factor = M[k][i];
        for (let j = i; j <= n; j++) M[k][j] -= factor * M[i][j];
      }
    }
    return M.map(r => r[n]);
  }

  function computeHomography(dstPts, srcPts) {
    const A = [];
    const b = [];
    for (let i = 0; i < 4; i++) {
      const x = dstPts[i].x, y = dstPts[i].y;
      const u = srcPts[i].x, v = srcPts[i].y;
      A.push([x, y, 1, 0, 0, 0, -u * x, -u * y]);
      b.push(u);
      A.push([0, 0, 0, x, y, 1, -v * x, -v * y]);
      b.push(v);
    }
    const h = solveLinear8(A, b);
    return [h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], 1];
  }

  /* Real 4-Corner Perspective Warp (Homography + Bilinear Interpolation) */
  function warpPerspective(srcCanvas, normCorners) {
    const sw = srcCanvas.width;
    const sh = srcCanvas.height;
    const srcPts = normCorners.map(c => ({ x: c.x * sw, y: c.y * sh }));

    const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
    const outW = Math.max(120, Math.round(Math.max(dist(srcPts[0], srcPts[1]), dist(srcPts[3], srcPts[2]))));
    const outH = Math.max(120, Math.round(Math.max(dist(srcPts[0], srcPts[3]), dist(srcPts[1], srcPts[2]))));

    const maxDim = 1100;
    const scale = Math.min(1, maxDim / Math.max(outW, outH));
    const dw = Math.round(outW * scale);
    const dh = Math.round(outH * scale);

    const dstPts = [
      { x: 0, y: 0 },
      { x: dw - 1, y: 0 },
      { x: dw - 1, y: dh - 1 },
      { x: 0, y: dh - 1 }
    ];

    const H = computeHomography(dstPts, srcPts);
    const srcData = srcCanvas.getContext('2d').getImageData(0, 0, sw, sh).data;
    const outCanvas = document.createElement('canvas');
    outCanvas.width = dw;
    outCanvas.height = dh;
    const outCtx = outCanvas.getContext('2d');
    const outImg = outCtx.createImageData(dw, dh);
    const dst = outImg.data;

    for (let y = 0; y < dh; y++) {
      for (let x = 0; x < dw; x++) {
        const denom = H[6] * x + H[7] * y + 1;
        const sx = (H[0] * x + H[1] * y + H[2]) / denom;
        const sy = (H[3] * x + H[4] * y + H[5]) / denom;
        const outIdx = (y * dw + x) * 4;

        if (sx >= 0 && sx < sw - 1 && sy >= 0 && sy < sh - 1) {
          const x0 = sx | 0, y0 = sy | 0;
          const dx = sx - x0, dy = sy - y0;
          const i00 = (y0 * sw + x0) * 4;
          const i10 = i00 + 4;
          const i01 = i00 + sw * 4;
          const i11 = i01 + 4;

          for (let c = 0; c < 3; c++) {
            const top = srcData[i00 + c] * (1 - dx) + srcData[i10 + c] * dx;
            const bot = srcData[i01 + c] * (1 - dx) + srcData[i11 + c] * dx;
            dst[outIdx + c] = clamp(top * (1 - dy) + bot * dy);
          }
          dst[outIdx + 3] = 255;
        } else {
          dst[outIdx] = dst[outIdx + 1] = dst[outIdx + 2] = 255;
          dst[outIdx + 3] = 255;
        }
      }
    }

    outCtx.putImageData(outImg, 0, 0);
    return outCanvas.toDataURL('image/jpeg', 0.92);
  }

  /* 2. Document Filters + Shadow Removal + Brightness/Contrast */
  function applyFilters(ctx, w, h, filter, brightness = 0, contrast = 0) {
    const imgData = ctx.getImageData(0, 0, w, h);
    const d = imgData.data;

    // Shadow removal via downsampled background illumination map
    let bgMap = null;
    if (filter === 'shadow') {
      const small = document.createElement('canvas');
      small.width = Math.max(16, Math.round(w / 24));
      small.height = Math.max(16, Math.round(h / 24));
      const sctx = small.getContext('2d');
      sctx.drawImage(ctx.canvas, 0, 0, small.width, small.height);
      const up = document.createElement('canvas');
      up.width = w;
      up.height = h;
      const uctx = up.getContext('2d');
      uctx.imageSmoothingEnabled = true;
      uctx.drawImage(small, 0, 0, w, h);
      bgMap = uctx.getImageData(0, 0, w, h).data;
    }

    const cFactor = (259 * (contrast + 255)) / (255 * (259 - contrast));

    for (let i = 0; i < d.length; i += 4) {
      let r = d[i], g = d[i + 1], b = d[i + 2];

      if (filter === 'magic') {
        r = clamp((r - 128) * 1.25 + 138);
        g = clamp((g - 128) * 1.25 + 138);
        b = clamp((b - 128) * 1.25 + 138);
      } else if (filter === 'shadow' && bgMap) {
        const br = Math.max(40, bgMap[i]);
        const bg = Math.max(40, bgMap[i + 1]);
        const bb = Math.max(40, bgMap[i + 2]);
        r = clamp((r / br) * 242);
        g = clamp((g / bg) * 242);
        b = clamp((b / bb) * 242);
        r = clamp((r - 128) * 1.18 + 134);
        g = clamp((g - 128) * 1.18 + 134);
        b = clamp((b - 128) * 1.18 + 134);
      } else if (filter === 'gray') {
        const lum = clamp(((0.299 * r + 0.587 * g + 0.114 * b) - 128) * 1.24 + 135);
        r = g = b = lum;
      } else if (filter === 'bw') {
        const lum = 0.299 * r + 0.587 * g + 0.114 * b;
        r = g = b = lum > 144 ? 255 : 18;
      } else if (filter === 'bright') {
        r = clamp(r * 1.16 + 15);
        g = clamp(g * 1.16 + 15);
        b = clamp(b * 1.16 + 15);
      }

      if (brightness !== 0 || contrast !== 0) {
        r = clamp(cFactor * (r + brightness - 128) + 128);
        g = clamp(cFactor * (g + brightness - 128) + 128);
        b = clamp(cFactor * (b + brightness - 128) + 128);
      }

      d[i] = r;
      d[i + 1] = g;
      d[i + 2] = b;
    }

    ctx.putImageData(imgData, 0, 0);
  }

  /* 3. Compose Front + Back KTP / ID Card onto Single A4 Page */
  async function composeIdCardA4(frontSrc, backSrc) {
    const c = document.createElement('canvas');
    c.width = 1240;
    c.height = 1754; // A4 @ 150 DPI
    const ctx = c.getContext('2d');
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, c.width, c.height);

    const cardW = 780;
    const cardH = 492; // ISO ID-1 ratio (85.6 x 54 mm)
    const x = Math.round((c.width - cardW) / 2);

    const drawCard = async (src, y, label) => {
      if (!src) return;
      const img = await loadImage(src);
      ctx.save();
      ctx.strokeStyle = '#d4d4d8';
      ctx.lineWidth = 2;
      ctx.strokeRect(x - 2, y - 2, cardW + 4, cardH + 4);
      ctx.drawImage(img, x, y, cardW, cardH);
      ctx.restore();
      ctx.fillStyle = '#9ca3af';
      ctx.font = '20px sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText(label, c.width / 2, y + cardH + 34);
    };

    await drawCard(frontSrc, 250, 'Sisi Depan');
    await drawCard(backSrc, 920, 'Sisi Belakang');

    return c.toDataURL('image/jpeg', 0.92);
  }

  /* 4. Re-encode DataURL at Target Compression Quality & Scale */
  async function compressJpegDataUrl(dataUrl, quality = 0.85, maxDim = 1400) {
    const img = await loadImage(dataUrl);
    const scale = Math.min(1, maxDim / Math.max(img.width, img.height));
    const c = document.createElement('canvas');
    c.width = Math.round(img.width * scale);
    c.height = Math.round(img.height * scale);
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    const outUrl = c.toDataURL('image/jpeg', quality);
    const bin = atob(outUrl.split(',')[1]);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return { bytes, w: c.width, h: c.height };
  }

  /* 5. Pure-JS Multi-Page PDF Builder (Zero Watermark, Offline) */
  async function buildCompressedPdf(pages, quality = 0.85, maxDim = 1400) {
    const items = [];
    for (const p of pages) {
      items.push(await compressJpegDataUrl(p.processed || p.original, quality, maxDim));
    }

    const enc = new TextEncoder();
    const chunks = [];
    const offsets = [0];
    let off = 0;
    const pushS = s => { const b = enc.encode(s); chunks.push(b); off += b.length; };
    const pushB = b => { chunks.push(b); off += b.length; };

    pushS('%PDF-1.4\n%\xFF\xFF\xFF\xFF\n');
    const pageIds = [];
    const objs = [];
    let nid = 3;

    items.forEach((im, idx) => {
      const imgId = nid++, cId = nid++, pId = nid++;
      pageIds.push(pId);
      const pw = 595.28, ph = 841.89, m = 22;
      const r = Math.min((pw - m * 2) / im.w, (ph - m * 2) / im.h);
      const dw = (im.w * r).toFixed(2), dh = (im.h * r).toFixed(2);
      const x = ((pw - dw) / 2).toFixed(2), y = ((ph - dh) / 2).toFixed(2);
      const st = `q\n${dw} 0 0 ${dh} ${x} ${y} cm\n/Im${idx} Do\nQ\n`;
      objs.push({
        id: imgId,
        h: `${imgId} 0 obj\n<< /Type /XObject /Subtype /Image /Width ${im.w} /Height ${im.h} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${im.bytes.length} >>\nstream\n`,
        b: im.bytes,
        t: `\nendstream\nendobj\n`
      });
      objs.push({ id: cId, h: `${cId} 0 obj\n<< /Length ${st.length} >>\nstream\n${st}endstream\nendobj\n` });
      objs.push({ id: pId, h: `${pId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pw} ${ph}] /Resources << /XObject << /Im${idx} ${imgId} 0 R >> >> /Contents ${cId} 0 R >>\nendobj\n` });
    });

    const all = [
      { id: 1, h: `1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n` },
      { id: 2, h: `2 0 obj\n<< /Type /Pages /Kids [${pageIds.map(i => i + ' 0 R').join(' ')}] /Count ${pageIds.length} >>\nendobj\n` },
      ...objs
    ];

    all.forEach(o => {
      offsets[o.id] = off;
      pushS(o.h);
      if (o.b) { pushB(o.b); pushS(o.t); }
    });

    const xref = off;
    pushS(`xref\n0 ${all.length + 1}\n0000000000 65535 f \n`);
    for (let i = 1; i <= all.length; i++) {
      pushS(String(offsets[i]).padStart(10, '0') + ' 00000 n \n');
    }
    pushS(`trailer\n<< /Size ${all.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF`);

    const out = new Uint8Array(chunks.reduce((s, b) => s + b.length, 0));
    let pos = 0;
    chunks.forEach(b => { out.set(b, pos); pos += b.length; });
    return out;
  }

  /* 6. Export OCR text to Word (.doc) or Plain Text (.txt) */
  function downloadWordDoc(title, text) {
    const safeHtml = text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/\n/g, '<br/>');
    const html = `<html xmlns:o='urn:schemas-microsoft-com:office:office' xmlns:w='urn:schemas-microsoft-com:office:word'><head><meta charset='utf-8'><title>${title}</title></head><body style='font-family:Calibri,sans-serif;font-size:12pt;line-height:1.5;'><h2>${title}</h2><p>${safeHtml}</p></body></html>`;
    const blob = new Blob(['\ufeff', html], { type: 'application/msword' });
    triggerDownload(blob, (title.replace(/[^\w\-]+/g, '_') || 'dokumen') + '.doc');
  }

  function downloadTxt(title, text) {
    const blob = new Blob([text], { type: 'text/plain;charset=utf-8' });
    triggerDownload(blob, (title.replace(/[^\w\-]+/g, '_') || 'dokumen') + '.txt');
  }

  function triggerDownload(blob, filename) {
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 4000);
  }

  /* 7. Real Web OCR via Tesseract.js (dynamic load with graceful offline fallback) */
  let tesseractPromise = null;
  function loadTesseract() {
    if (window.Tesseract) return Promise.resolve(window.Tesseract);
    if (!tesseractPromise) {
      tesseractPromise = new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = 'https://cdn.jsdelivr.net/npm/tesseract.js@5/dist/tesseract.min.js';
        s.onload = () => resolve(window.Tesseract);
        s.onerror = () => reject(new Error('Offline / CDN tidak terjangkau'));
        document.head.appendChild(s);
      });
    }
    return tesseractPromise;
  }

  async function runWebOcr(imageDataUrl, onProgress) {
    const Tesseract = await loadTesseract();
    const res = await Tesseract.recognize(imageDataUrl, 'eng+ind', {
      logger: m => {
        if (m.status === 'recognizing text' && onProgress) {
          onProgress(Math.round((m.progress || 0) * 100));
        }
      }
    });
    return (res.data.text || '').trim();
  }

  return {
    loadImage,
    warpPerspective,
    applyFilters,
    composeIdCardA4,
    buildCompressedPdf,
    downloadWordDoc,
    downloadTxt,
    triggerDownload,
    runWebOcr
  };
})();
