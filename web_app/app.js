/* ============================================================================
 * FreeDoc Scan — Interactive App Controller (All Pro Features Free)
 * ============================================================================ */

const STORE_KEY = 'freedoc_scan_pro_v3';
const FOLDERS = ['Semua', 'Kantor', 'KTP / ID', 'Pribadi', 'Favorit'];

let docs = [];
let activeId = null;
let pageIdx = 0;
let activeFolder = 'Semua';
let searchQuery = '';
let addMode = false;
let stream = null;
let sigColor = '#111111';
let drawing = false;

// Crop state (4 normalized corners: TL, TR, BR, BL)
let cropActive = false;
let cropPts = [
  { x: 0.08, y: 0.08 },
  { x: 0.92, y: 0.08 },
  { x: 0.92, y: 0.92 },
  { x: 0.08, y: 0.92 }
];
let draggingCorner = -1;

// Draggable signature overlay state
let pendingSigDataUrl = null;
let sigBox = { x: 0.55, y: 0.72, w: 0.34, h: 0.16 };
let sigDragMode = null; // 'move' | 'resize'
let sigStart = null;

// KTP mode slots
let ktpFrontUrl = null;
let ktpBackUrl = null;
let ktpTargetSlot = 'front';

// PDF Export quality
let pdfQuality = 0.85;
let pdfMaxDim = 1400;

const phone = document.getElementById('phone');
const fileInput = document.getElementById('file-input');
const ktpInput = document.getElementById('ktp-input');
const previewCanvas = document.getElementById('preview-canvas');
const previewCtx = previewCanvas.getContext('2d');
const sigCanvas = document.getElementById('sig-canvas');
const sigCtx = sigCanvas.getContext('2d');

function toast(msg) {
  const el = document.getElementById('toast');
  el.textContent = msg;
  el.classList.add('show');
  clearTimeout(window._t);
  window._t = setTimeout(() => el.classList.remove('show'), 2400);
}

/* Precision Watch-Dial Ring Gauge */
function drawGauge(progress) {
  const c = document.getElementById('gauge-canvas');
  if (!c) return;
  const ctx = c.getContext('2d');
  const cx = 176, cy = 176, outerR = 160, innerR = 116;
  ctx.clearRect(0, 0, c.width, c.height);

  const ticks = 52;
  for (let i = 0; i < ticks; i++) {
    const a = -Math.PI / 2 + (i / ticks) * Math.PI * 2;
    ctx.beginPath();
    ctx.moveTo(cx + Math.cos(a) * innerR, cy + Math.sin(a) * innerR);
    ctx.lineTo(cx + Math.cos(a) * outerR, cy + Math.sin(a) * outerR);
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.34)';
    ctx.lineWidth = 2.2;
    ctx.lineCap = 'round';
    ctx.stroke();
  }

  const midR = (outerR + innerR) / 2;
  const steps = 110;
  const maxSteps = Math.round(steps * progress);
  for (let i = 0; i < maxSteps; i++) {
    const t = i / maxSteps;
    const a1 = -Math.PI / 2 + (i / steps) * Math.PI * 2;
    const a2 = -Math.PI / 2 + ((i + 1.35) / steps) * Math.PI * 2;
    let r, g, b, alpha;
    if (t < 0.55) {
      const k = t / 0.55;
      r = 255; g = Math.round(78 + k * 76); b = Math.round(44 + k * 76); alpha = 0.96;
    } else {
      const k = (t - 0.55) / 0.45;
      r = Math.round(255 - k * 35); g = Math.round(154 + k * 72); b = Math.round(120 + k * 105); alpha = 0.96 - k * 0.48;
    }
    ctx.beginPath();
    ctx.arc(cx, cy, midR, a1, a2);
    ctx.strokeStyle = `rgba(${r},${g},${b},${alpha})`;
    ctx.lineWidth = outerR - innerR;
    ctx.stroke();
  }
}

/* 3D Sculpted Copper-Obsidian Orb */
let orbPhase = 0;
function animateOrb() {
  const c = document.getElementById('orb-canvas');
  if (c && document.getElementById('screen-orb').classList.contains('active')) {
    const ctx = c.getContext('2d');
    const W = c.width, H = c.height, cx = W / 2, cy = H / 2, R = 162;
    ctx.clearRect(0, 0, W, H);

    const halo = ctx.createRadialGradient(cx + 24, cy - 16, R * 0.4, cx, cy, R * 1.25);
    halo.addColorStop(0, 'rgba(255, 130, 92, 0.34)');
    halo.addColorStop(1, 'rgba(255, 130, 92, 0)');
    ctx.fillStyle = halo;
    ctx.beginPath();
    ctx.arc(cx, cy, R * 1.25, 0, Math.PI * 2);
    ctx.fill();

    ctx.save();
    ctx.beginPath();
    for (let i = 0; i <= 96; i++) {
      const a = (i / 96) * Math.PI * 2;
      const wobble = Math.sin(a * 3 + orbPhase * 1.2) * 7 + Math.cos(a * 5 - orbPhase * 0.9) * 4.5;
      const rad = R + wobble;
      const x = cx + Math.cos(a) * rad, y = cy + Math.sin(a) * rad;
      if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
    }
    ctx.closePath();
    ctx.clip();

    const base = ctx.createRadialGradient(cx + 58, cy - 42, 16, cx - 20, cy + 20, R * 1.25);
    base.addColorStop(0, '#5a2419');
    base.addColorStop(0.45, '#1d0a08');
    base.addColorStop(1, '#090304');
    ctx.fillStyle = base;
    ctx.fillRect(0, 0, W, H);

    for (let k = 0; k < 11; k++) {
      const prog = k / 10;
      const yOff = (prog - 0.5) * R * 1.85;
      ctx.beginPath();
      for (let x = -R - 20; x <= R + 20; x += 6) {
        const nx = x / R;
        const wave = Math.sin(nx * 3.1 + orbPhase + k * 0.68) * 34 + Math.cos(nx * 1.8 - orbPhase * 0.7 + k * 0.4) * 22;
        const px = cx + x, py = cy + yOff + wave;
        if (x === -R - 20) ctx.moveTo(px, py); else ctx.lineTo(px, py);
      }
      ctx.strokeStyle = 'rgba(10, 3, 4, 0.86)';
      ctx.lineWidth = 28;
      ctx.lineCap = 'round';
      ctx.stroke();

      const rg = ctx.createLinearGradient(cx - R, cy - R, cx + R, cy + R);
      rg.addColorStop(0, 'rgba(85, 32, 22, 0.25)');
      rg.addColorStop(0.48, 'rgba(218, 108, 74, 0.78)');
      rg.addColorStop(0.75, 'rgba(255, 198, 168, 0.92)');
      rg.addColorStop(1, 'rgba(120, 42, 28, 0.35)');
      ctx.strokeStyle = rg;
      ctx.lineWidth = 8.5 - Math.abs(prog - 0.5) * 4;
      ctx.stroke();
    }
    ctx.restore();
    orbPhase += 0.014;
  }
  requestAnimationFrame(animateOrb);
}

/* Navigation */
function goScreen(name) {
  cancelCrop();
  cancelSigPlacement();
  document.querySelectorAll('.screen').forEach(s => s.classList.remove('active'));
  document.getElementById('screen-' + name).classList.add('active');
  phone.classList.remove('mode-orb', 'mode-detail');
  if (name === 'orb') phone.classList.add('mode-orb');
  if (name === 'detail') phone.classList.add('mode-detail');

  document.getElementById('dock').style.display = name === 'home' ? 'flex' : 'none';
  document.getElementById('tab-home').classList.toggle('active', name === 'home');
  document.getElementById('tab-orb').classList.toggle('active', name === 'orb');
  document.getElementById('tab-detail').classList.toggle('active', name === 'detail');

  if (name === 'home') renderHome();
}

function loadDocs() {
  try { docs = JSON.parse(localStorage.getItem(STORE_KEY) || '[]'); } catch { docs = []; }
  renderFolderChips();
  renderHome();
}

function saveDocs() {
  try { localStorage.setItem(STORE_KEY, JSON.stringify(docs)); } catch {
    toast('Storage browser penuh; dokumen tetap aktif di sesi ini.');
  }
}

function renderFolderChips() {
  const strip = document.getElementById('folder-strip');
  strip.innerHTML = FOLDERS.map(f =>
    `<button class="chip ${activeFolder === f ? 'active' : ''}" onclick="setFolder('${f}')">${f}</button>`
  ).join('');
}

function setFolder(f) {
  activeFolder = f;
  document.getElementById('dock-home').classList.toggle('active', f !== 'Favorit');
  document.getElementById('dock-fav').classList.toggle('active', f === 'Favorit');
  renderFolderChips();
  renderHome();
}

function onSearch(val) {
  searchQuery = (val || '').trim().toLowerCase();
  renderHome();
}

function renderHome() {
  const totalPages = docs.reduce((s, d) => s + d.pages.length, 0);
  document.getElementById('stat-scans').textContent = docs.length;
  document.getElementById('stat-pages').textContent = totalPages;
  document.getElementById('gauge-score').textContent = docs.length ? docs.length : '100%';
  document.getElementById('gauge-label').textContent = docs.length ? 'Dokumen' : 'Pro Gratis';
  drawGauge(docs.length ? Math.min(0.94, 0.45 + docs.length * 0.1) : 0.78);

  const filtered = docs.filter(d => {
    if (activeFolder === 'Favorit' && !d.starred) return false;
    if (activeFolder !== 'Semua' && activeFolder !== 'Favorit' && (d.folder || 'Kantor') !== activeFolder) return false;
    if (searchQuery) {
      const inTitle = d.title.toLowerCase().includes(searchQuery);
      const inOcr = d.pages.some(p => (p.ocr || '').toLowerCase().includes(searchQuery));
      return inTitle || inOcr;
    }
    return true;
  });

  const stack = document.getElementById('doc-stack');
  if (!filtered.length) {
    stack.innerHTML = `
      <div class="doc-card glass-surface" onclick="createDemoDoc()">
        <div class="glass-circle coral-circle" style="width:40px;height:40px;">
          <svg class="ico" viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>
        </div>
        <div style="flex:1;">
          <div style="font-size:13.5px; font-weight:600;">Coba Dokumen Contoh (Gratis)</div>
          <div style="font-size:11.5px; color:var(--text-soft); margin-top:2px;">Tes 4-Corner Crop, OCR nyata, TTD &amp; Kompres PDF</div>
        </div>
      </div>`;
    return;
  }

  stack.innerHTML = filtered.map(d => `
    <div class="doc-card glass-surface" onclick="openDoc('${d.id}')">
      <img class="doc-thumb" src="${d.pages[0].processed || d.pages[0].original}" alt="" />
      <div style="flex:1; min-width:0;">
        <div style="font-size:13.5px; font-weight:600; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${esc(d.title)}</div>
        <div style="font-size:11.5px; color:var(--text-soft); margin-top:2px;">${d.folder || 'Kantor'} • ${d.pages.length} hal • ${d.date}</div>
      </div>
      <button class="glass-circle" style="width:32px;height:32px;" onclick="event.stopPropagation(); toggleStar('${d.id}')" title="Favorit">
        <svg class="ico" style="width:14px;height:14px;${d.starred ? 'fill:#ff9a76;stroke:#ff9a76;' : ''}" viewBox="0 0 24 24">
          <path d="M20.84 4.61a5.5 5.5 0 0 0-7.78 0L12 5.67l-1.06-1.06a5.5 5.5 0 0 0-7.78 7.78l1.06 1.06L12 21.23l7.78-7.78 1.06-1.06a5.5 5.5 0 0 0 0-7.78z"/>
        </svg>
      </button>
      <button class="glass-circle" style="width:32px;height:32px;" onclick="event.stopPropagation(); deleteDoc('${d.id}')" title="Hapus">
        <svg class="ico" style="width:14px;height:14px;" viewBox="0 0 24 24"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/></svg>
      </button>
    </div>
  `).join('');
}

function esc(s) { return s.replace(/[&<>"']/g, m => ({ '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;' }[m])); }
function toggleStar(id) { const d = docs.find(x => x.id === id); if (d) { d.starred = !d.starred; saveDocs(); renderHome(); } }
function deleteDoc(id) { docs = docs.filter(x => x.id !== id); saveDocs(); renderHome(); toast('Dokumen dihapus'); }

function triggerUpload() { addMode = false; fileInput.value = ''; fileInput.click(); }
function addPageUpload() { addMode = true; fileInput.value = ''; fileInput.click(); }

function readDataUrl(file) {
  return new Promise(res => { const r = new FileReader(); r.onload = () => res(r.result); r.readAsDataURL(file); });
}

fileInput.addEventListener('change', async (e) => {
  const files = Array.from(e.target.files || []);
  if (!files.length) return;
  const urls = await Promise.all(files.map(readDataUrl));
  if (addMode && activeId) {
    const d = getDoc();
    if (d) {
      urls.forEach(u => d.pages.push(makePage(u)));
      pageIdx = d.pages.length - 1;
      saveDocs();
      await renderPage();
      toast(files.length + ' halaman ditambahkan');
    }
  } else {
    createDoc(urls, null, activeFolder === 'Semua' || activeFolder === 'Favorit' ? 'Kantor' : activeFolder);
  }
});

function makePage(url) {
  return { original: url, processed: url, filter: 'magic', rotation: 0, brightness: 0, contrast: 0, signatures: [], ocr: '' };
}

function createDoc(urls, title, folder = 'Kantor') {
  const now = new Date();
  const dateStr = now.toLocaleDateString('id-ID', { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit' });
  const doc = {
    id: 'd_' + Date.now(),
    title: title || ('Scan ' + dateStr),
    folder,
    date: dateStr,
    starred: false,
    pages: urls.map(makePage)
  };
  docs.unshift(doc);
  saveDocs();
  openDoc(doc.id);
}

/* Demo Document with Slight Tilt & Shadow to Test 4-Corner Crop & Shadow Clean */
function createDemoDoc() {
  const c = document.createElement('canvas');
  c.width = 760; c.height = 1000;
  const ctx = c.getContext('2d');
  // Table backdrop
  ctx.fillStyle = '#4a3d3b';
  ctx.fillRect(0, 0, c.width, c.height);

  // Slightly tilted paper
  ctx.save();
  ctx.translate(c.width / 2, c.height / 2);
  ctx.rotate(-0.045);
  ctx.fillStyle = '#f8f4ec';
  ctx.fillRect(-310, -420, 620, 840);
  // Subtle diagonal shadow on bottom-right
  const sh = ctx.createLinearGradient(0, 120, 310, 420);
  sh.addColorStop(0, 'rgba(0,0,0,0)');
  sh.addColorStop(1, 'rgba(0,0,0,0.22)');
  ctx.fillStyle = sh;
  ctx.fillRect(-310, -420, 620, 840);

  ctx.fillStyle = '#ff6542';
  ctx.fillRect(-265, -370, 530, 8);
  ctx.fillStyle = '#1b1620';
  ctx.font = 'bold 30px sans-serif';
  ctx.fillText('SURAT PERJANJIAN KERJA', -265, -310);
  ctx.font = '18px sans-serif';
  ctx.fillStyle = '#383140';
  [
    'Nomor: 042/FDS/XII/2026',
    '',
    'Dokumen ini dapat diluruskan dengan fitur',
    '4-Corner Perspective Crop, dibersihkan dengan',
    'filter Hapus Bayangan, dibaca teksnya via OCR,',
    'ditandatangani bebas (drag & resize), lalu',
    'dikompres menjadi PDF tanpa watermark.',
    '',
    'Jakarta, 15 Desember 2026',
    'Hormat kami,'
  ].forEach((l, i) => ctx.fillText(l, -265, -245 + i * 42));
  ctx.restore();

  createDoc([c.toDataURL('image/jpeg', 0.92)], 'Kontrak_Kerja_2026', 'Kantor');
  toast('Dokumen contoh siap! Coba Crop 4 sudut, Hapus Bayangan & OCR.');
}

function openFirstOrDemo(act) {
  if (!docs.length) createDemoDoc(); else openDoc(docs[0].id);
  setTimeout(() => { if (act === 'ocr') openOcr(); if (act === 'sign') openSignModal(); }, 220);
}

/* Camera */
async function startCamera() {
  try {
    stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' } });
    document.getElementById('camera-video').srcObject = stream;
    document.getElementById('orb-stage').style.display = 'none';
    document.getElementById('camera-shell').classList.add('open');
  } catch {
    toast('Kamera tidak tersedia — gunakan tombol Upload');
  }
}
function stopCamera() {
  if (stream) { stream.getTracks().forEach(t => t.stop()); stream = null; }
  document.getElementById('camera-shell').classList.remove('open');
  document.getElementById('orb-stage').style.display = 'flex';
}
function capturePhoto() {
  const v = document.getElementById('camera-video');
  const c = document.createElement('canvas');
  c.width = v.videoWidth || 1080; c.height = v.videoHeight || 1440;
  c.getContext('2d').drawImage(v, 0, 0, c.width, c.height);
  stopCamera();
  createDoc([c.toDataURL('image/jpeg', 0.92)]);
}

/* Document Editor */
function getDoc() { return docs.find(d => d.id === activeId); }
function getPage() { const d = getDoc(); return d ? d.pages[pageIdx] : null; }

async function openDoc(id) {
  activeId = id; pageIdx = 0;
  goScreen('detail');
  await renderPage();
}

function renameDoc() {
  const d = getDoc(); if (!d) return;
  const n = prompt('Ubah nama dokumen:', d.title);
  if (n && n.trim()) {
    d.title = n.trim();
    saveDocs();
    document.getElementById('detail-title').textContent = d.title;
  }
}

function cycleFolder() {
  const d = getDoc(); if (!d) return;
  const choices = ['Kantor', 'KTP / ID', 'Pribadi'];
  const idx = choices.indexOf(d.folder || 'Kantor');
  d.folder = choices[(idx + 1) % choices.length];
  saveDocs();
  renderPage();
  toast('Dipindah ke folder: ' + d.folder);
}

function stepPage(delta) {
  const d = getDoc(); if (!d) return;
  pageIdx = (pageIdx + delta + d.pages.length) % d.pages.length;
  renderPage();
}

function movePageOrder(dir) {
  const d = getDoc(); if (!d || d.pages.length < 2) return;
  const next = pageIdx + dir;
  if (next < 0 || next >= d.pages.length) return;
  [d.pages[pageIdx], d.pages[next]] = [d.pages[next], d.pages[pageIdx]];
  pageIdx = next;
  saveDocs();
  renderPage();
  toast('Urutan halaman diubah');
}

function deleteCurrentPage() {
  const d = getDoc(); if (!d) return;
  if (d.pages.length <= 1) { toast('Minimal harus ada 1 halaman'); return; }
  d.pages.splice(pageIdx, 1);
  pageIdx = Math.min(pageIdx, d.pages.length - 1);
  saveDocs();
  renderPage();
  toast('Halaman dihapus');
}

async function renderPage() {
  const d = getDoc(), p = getPage();
  if (!d || !p) return;

  const labels = { original: 'Asli', magic: 'Magic Color', shadow: 'Hapus Bayangan', gray: 'Abu-abu', bw: 'Hitam Putih', bright: 'Cerahkan' };
  document.getElementById('detail-title').textContent = d.title;
  document.getElementById('detail-sub').textContent = `${d.folder || 'Kantor'} • Hal ${pageIdx + 1}/${d.pages.length} • ${labels[p.filter] || 'Asli'}`;
  document.getElementById('page-nav').style.display = d.pages.length > 1 ? 'flex' : 'none';
  document.getElementById('page-ind').textContent = `Hal ${pageIdx + 1} / ${d.pages.length}`;
  document.querySelectorAll('#filter-row .chip').forEach(b => b.classList.toggle('active', b.dataset.f === p.filter));

  document.getElementById('rng-bright').value = p.brightness || 0;
  document.getElementById('rng-contrast').value = p.contrast || 0;

  const img = await ScanEngines.loadImage(p.original);
  const rot = ((p.rotation || 0) % 360 + 360) % 360;
  const swap = rot === 90 || rot === 270;
  const sc = Math.min(1, 960 / Math.max(img.width, img.height));
  const w = Math.round(img.width * sc), h = Math.round(img.height * sc);

  previewCanvas.width = swap ? h : w;
  previewCanvas.height = swap ? w : h;

  previewCtx.save();
  previewCtx.translate(previewCanvas.width / 2, previewCanvas.height / 2);
  previewCtx.rotate((rot * Math.PI) / 180);
  previewCtx.drawImage(img, -w / 2, -h / 2, w, h);
  previewCtx.restore();

  ScanEngines.applyFilters(previewCtx, previewCanvas.width, previewCanvas.height, p.filter, p.brightness || 0, p.contrast || 0);

  // Render stamped signatures
  const sigs = p.signatures || [];
  for (const s of sigs) {
    const sImg = await ScanEngines.loadImage(s.dataUrl);
    previewCtx.drawImage(
      sImg,
      s.x * previewCanvas.width,
      s.y * previewCanvas.height,
      s.w * previewCanvas.width,
      s.h * previewCanvas.height
    );
  }

  p.processed = previewCanvas.toDataURL('image/jpeg', 0.9);
  saveDocs();
}

function setFilter(f) { const p = getPage(); if (p) { p.filter = f; renderPage(); } }
function rotatePage() { const p = getPage(); if (p) { p.rotation = ((p.rotation || 0) + 90) % 360; renderPage(); } }
function toggleAdjust() { document.getElementById('adjust-panel').classList.toggle('open'); }
function onAdjustChange() {
  const p = getPage(); if (!p) return;
  p.brightness = parseInt(document.getElementById('rng-bright').value, 10) || 0;
  p.contrast = parseInt(document.getElementById('rng-contrast').value, 10) || 0;
  renderPage();
}

/* ============================================================================
 * 4-CORNER PERSPECTIVE CROP OVERLAY
 * ============================================================================ */
function startCrop() {
  cancelSigPlacement();
  cropActive = true;
  cropPts = [
    { x: 0.10, y: 0.10 },
    { x: 0.90, y: 0.10 },
    { x: 0.90, y: 0.90 },
    { x: 0.10, y: 0.90 }
  ];
  document.getElementById('crop-overlay').classList.add('open');
  document.getElementById('crop-banner').classList.add('open');
  updateCropVisuals();
}

function cancelCrop() {
  cropActive = false;
  document.getElementById('crop-overlay').classList.remove('open');
  document.getElementById('crop-banner').classList.remove('open');
}

function updateCropVisuals() {
  const poly = document.getElementById('crop-poly');
  const ptsStr = cropPts.map(p => `${p.x * 100},${p.y * 100}`).join(' ');
  poly.setAttribute('points', ptsStr);
  cropPts.forEach((p, i) => {
    const h = document.getElementById('ch-' + i);
    h.style.left = (p.x * 100) + '%';
    h.style.top = (p.y * 100) + '%';
  });
}

for (let i = 0; i < 4; i++) {
  const el = document.getElementById('ch-' + i);
  const startDrag = (e) => { e.preventDefault(); draggingCorner = i; };
  el.addEventListener('mousedown', startDrag);
  el.addEventListener('touchstart', startDrag, { passive: false });
}

const moveCrop = (e) => {
  if (draggingCorner < 0) return;
  e.preventDefault();
  const overlay = document.getElementById('crop-overlay');
  const r = overlay.getBoundingClientRect();
  const pt = e.touches ? e.touches[0] : e;
  cropPts[draggingCorner] = {
    x: Math.max(0.01, Math.min(0.99, (pt.clientX - r.left) / r.width)),
    y: Math.max(0.01, Math.min(0.99, (pt.clientY - r.top) / r.height))
  };
  updateCropVisuals();
};
window.addEventListener('mousemove', moveCrop);
window.addEventListener('touchmove', moveCrop, { passive: false });
window.addEventListener('mouseup', () => draggingCorner = -1);
window.addEventListener('touchend', () => draggingCorner = -1);

async function applyPerspectiveCrop() {
  const p = getPage(); if (!p) return;
  toast('Meluruskan perspektif dokumen...');
  const warped = ScanEngines.warpPerspective(previewCanvas, cropPts);
  p.original = warped;
  p.rotation = 0;
  p.signatures = [];
  cancelCrop();
  await renderPage();
  toast('Crop perspektif berhasil!');
}

/* ============================================================================
 * DRAGGABLE & RESIZABLE DIGITAL SIGNATURE (TTD)
 * ============================================================================ */
function openSignModal() {
  cancelCrop();
  clearSig();
  document.getElementById('sign-modal').classList.add('open');
}
function clearSig() { sigCtx.clearRect(0, 0, sigCanvas.width, sigCanvas.height); }
function sigPos(e) {
  const r = sigCanvas.getBoundingClientRect(), pt = e.touches ? e.touches[0] : e;
  return { x: (pt.clientX - r.left) * (sigCanvas.width / r.width), y: (pt.clientY - r.top) * (sigCanvas.height / r.height) };
}
['mousedown', 'touchstart'].forEach(ev => sigCanvas.addEventListener(ev, e => {
  e.preventDefault(); drawing = true; const p = sigPos(e); sigCtx.beginPath(); sigCtx.moveTo(p.x, p.y);
}));
['mousemove', 'touchmove'].forEach(ev => sigCanvas.addEventListener(ev, e => {
  if (!drawing) return; e.preventDefault(); const p = sigPos(e);
  sigCtx.lineWidth = 4; sigCtx.lineCap = 'round'; sigCtx.strokeStyle = sigColor;
  sigCtx.lineTo(p.x, p.y); sigCtx.stroke();
}));
['mouseup', 'mouseleave', 'touchend'].forEach(ev => sigCanvas.addEventListener(ev, () => drawing = false));

function beginSigPlacement() {
  pendingSigDataUrl = sigCanvas.toDataURL('image/png');
  closeModals();
  sigBox = { x: 0.56, y: 0.72, w: 0.34, h: 0.16 };
  const boxEl = document.getElementById('sig-drag-box');
  document.getElementById('sig-drag-img').src = pendingSigDataUrl;
  boxEl.classList.add('open');
  document.getElementById('sig-banner').classList.add('open');
  updateSigBoxStyle();
}

function updateSigBoxStyle() {
  const el = document.getElementById('sig-drag-box');
  el.style.left = (sigBox.x * 100) + '%';
  el.style.top = (sigBox.y * 100) + '%';
  el.style.width = (sigBox.w * 100) + '%';
  el.style.height = (sigBox.h * 100) + '%';
}

function cancelSigPlacement() {
  pendingSigDataUrl = null;
  document.getElementById('sig-drag-box').classList.remove('open');
  document.getElementById('sig-banner').classList.remove('open');
}

async function commitSigPlacement() {
  const p = getPage();
  if (!p || !pendingSigDataUrl) return;
  p.signatures = p.signatures || [];
  p.signatures.push({ dataUrl: pendingSigDataUrl, ...sigBox });
  cancelSigPlacement();
  await renderPage();
  toast('TTD ditempel di posisi pilihan!');
}

const sigDragEl = document.getElementById('sig-drag-box');
const sigResizeEl = document.getElementById('sig-resize');

const startSigMove = (e) => {
  if (e.target === sigResizeEl) return;
  e.preventDefault();
  sigDragMode = 'move';
  const pt = e.touches ? e.touches[0] : e;
  sigStart = { cx: pt.clientX, cy: pt.clientY, box: { ...sigBox } };
};
const startSigResize = (e) => {
  e.preventDefault(); e.stopPropagation();
  sigDragMode = 'resize';
  const pt = e.touches ? e.touches[0] : e;
  sigStart = { cx: pt.clientX, cy: pt.clientY, box: { ...sigBox } };
};
sigDragEl.addEventListener('mousedown', startSigMove);
sigDragEl.addEventListener('touchstart', startSigMove, { passive: false });
sigResizeEl.addEventListener('mousedown', startSigResize);
sigResizeEl.addEventListener('touchstart', startSigResize, { passive: false });

const onSigPointerMove = (e) => {
  if (!sigDragMode || !sigStart) return;
  e.preventDefault();
  const rect = previewCanvas.getBoundingClientRect();
  const pt = e.touches ? e.touches[0] : e;
  const dx = (pt.clientX - sigStart.cx) / rect.width;
  const dy = (pt.clientY - sigStart.cy) / rect.height;
  if (sigDragMode === 'move') {
    sigBox.x = Math.max(0, Math.min(1 - sigBox.w, sigStart.box.x + dx));
    sigBox.y = Math.max(0, Math.min(1 - sigBox.h, sigStart.box.y + dy));
  } else {
    sigBox.w = Math.max(0.12, Math.min(1 - sigBox.x, sigStart.box.w + dx));
    sigBox.h = Math.max(0.06, Math.min(1 - sigBox.y, sigStart.box.h + dy));
  }
  updateSigBoxStyle();
};
window.addEventListener('mousemove', onSigPointerMove);
window.addEventListener('touchmove', onSigPointerMove, { passive: false });
window.addEventListener('mouseup', () => sigDragMode = null);
window.addEventListener('touchend', () => sigDragMode = null);

/* ============================================================================
 * MODE KTP / ID CARD (Depan + Belakang -> 1 Halaman A4)
 * ============================================================================ */
function openKtpModal() {
  ktpFrontUrl = null; ktpBackUrl = null;
  document.getElementById('ktp-front-slot').innerHTML = '<span>+ Upload Sisi Depan KTP</span>';
  document.getElementById('ktp-back-slot').innerHTML = '<span>+ Upload Sisi Belakang KTP</span>';
  document.getElementById('ktp-modal').classList.add('open');
}

function pickKtpSlot(slot) {
  ktpTargetSlot = slot;
  ktpInput.value = '';
  ktpInput.click();
}

ktpInput.addEventListener('change', async (e) => {
  const file = (e.target.files || [])[0];
  if (!file) return;
  const url = await readDataUrl(file);
  if (ktpTargetSlot === 'front') {
    ktpFrontUrl = url;
    document.getElementById('ktp-front-slot').innerHTML = `<img src="${url}" alt="Depan" />`;
  } else {
    ktpBackUrl = url;
    document.getElementById('ktp-back-slot').innerHTML = `<img src="${url}" alt="Belakang" />`;
  }
});

async function generateKtpA4() {
  if (!ktpFrontUrl && !ktpBackUrl) {
    toast('Upload minimal 1 sisi KTP dulu');
    return;
  }
  toast('Menyusun KTP Depan & Belakang ke A4...');
  const a4Url = await ScanEngines.composeIdCardA4(ktpFrontUrl, ktpBackUrl);
  closeModals();
  createDoc([a4Url], 'KTP_A4_' + new Date().toLocaleDateString('id-ID'), 'KTP / ID');
  toast('KTP A4 siap dicetak atau ekspor PDF!');
}

/* ============================================================================
 * REAL WEB OCR (Tesseract.js) + EXPORT WORD / TXT
 * ============================================================================ */
function openOcr() {
  const p = getPage(); if (!p) return;
  document.getElementById('ocr-status').textContent = 'Ketuk "Jalankan OCR" untuk membaca teks dari gambar.';
  document.getElementById('ocr-box').value = p.ocr || '';
  document.getElementById('ocr-modal').classList.add('open');
}

async function runRealOcr() {
  const p = getPage(); if (!p) return;
  const st = document.getElementById('ocr-status');
  st.textContent = 'Memuat mesin OCR (Tesseract.js)...';
  try {
    const text = await ScanEngines.runWebOcr(p.processed || p.original, pct => {
      st.textContent = `Membaca teks... ${pct}%`;
    });
    p.ocr = text;
    document.getElementById('ocr-box').value = text || '(Tidak ada teks yang terdeteksi)';
    st.textContent = 'OCR selesai (100% gratis)!';
    saveDocs();
  } catch (err) {
    st.textContent = 'Gagal memuat Tesseract.js (butuh internet pertama kali). Anda tetap bisa edit teks manual.';
  }
}

function saveOcr() { const p = getPage(); if (p) { p.ocr = document.getElementById('ocr-box').value; saveDocs(); } closeModals(); toast('Teks OCR disimpan'); }
function copyOcr() { navigator.clipboard?.writeText(document.getElementById('ocr-box').value); toast('Teks disalin ke clipboard'); }
function exportWord() { const d = getDoc(); ScanEngines.downloadWordDoc(d ? d.title : 'Dokumen', document.getElementById('ocr-box').value); toast('File Word (.doc) diunduh!'); }
function exportTxt() { const d = getDoc(); ScanEngines.downloadTxt(d ? d.title : 'Dokumen', document.getElementById('ocr-box').value); toast('File TXT diunduh!'); }

/* ============================================================================
 * MERGE PDF TOOLKIT
 * ============================================================================ */
function openMergeModal() {
  if (docs.length < 2) {
    toast('Minimal perlu 2 dokumen untuk digabung');
    return;
  }
  const list = document.getElementById('merge-list');
  list.innerHTML = docs.map(d => `
    <label style="display:flex; align-items:center; gap:10px; padding:9px 10px; border-radius:14px; background:rgba(255,255,255,0.08); cursor:pointer;">
      <input type="checkbox" value="${d.id}" style="accent-color:#ff6b4a; width:16px; height:16px;" />
      <span style="flex:1; font-size:13px;">${esc(d.title)}</span>
      <span style="font-size:11px; color:var(--text-soft);">${d.pages.length} hal</span>
    </label>
  `).join('');
  document.getElementById('merge-modal').classList.add('open');
}

function executeMerge() {
  const checked = Array.from(document.querySelectorAll('#merge-list input:checked')).map(i => i.value);
  if (checked.length < 2) { toast('Pilih minimal 2 dokumen'); return; }
  const mergedPages = [];
  checked.forEach(id => {
    const d = docs.find(x => x.id === id);
    if (d) d.pages.forEach(p => mergedPages.push(JSON.parse(JSON.stringify(p))));
  });
  const now = new Date();
  const doc = {
    id: 'd_' + Date.now(),
    title: 'Gabungan_' + checked.length + '_Dokumen',
    folder: 'Kantor',
    date: now.toLocaleDateString('id-ID', { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit' }),
    starred: false,
    pages: mergedPages
  };
  docs.unshift(doc);
  saveDocs();
  closeModals();
  openDoc(doc.id);
  toast('Berhasil digabung (' + mergedPages.length + ' halaman)!');
}

/* ============================================================================
 * COMPRESS & EXPORT PDF MODAL
 * ============================================================================ */
async function openExportModal() {
  document.getElementById('export-modal').classList.add('open');
  await setPdfPreset(0.85, 1400, 'hd');
}

async function setPdfPreset(q, maxDim, btnId) {
  pdfQuality = q; pdfMaxDim = maxDim;
  document.querySelectorAll('.pdf-preset').forEach(b => b.classList.remove('active'));
  document.getElementById('preset-' + btnId)?.classList.add('active');
  const d = getDoc(); if (!d) return;
  document.getElementById('pdf-size-est').textContent = 'Menghitung ukuran file...';
  const bytes = await ScanEngines.buildCompressedPdf(d.pages, pdfQuality, pdfMaxDim);
  const kb = (bytes.length / 1024).toFixed(1);
  const label = bytes.length > 1024 * 1024 ? (bytes.length / (1024 * 1024)).toFixed(2) + ' MB' : kb + ' KB';
  document.getElementById('pdf-size-est').textContent = `Perkiraan ukuran PDF: ${label} (${d.pages.length} halaman • Tanpa Watermark)`;
}

async function downloadCompressedPdf() {
  const d = getDoc(); if (!d) return;
  const bytes = await ScanEngines.buildCompressedPdf(d.pages, pdfQuality, pdfMaxDim);
  ScanEngines.triggerDownload(new Blob([bytes], { type: 'application/pdf' }), (d.title.replace(/[^\w\-]+/g, '_') || 'dokumen') + '.pdf');
  closeModals();
  toast('PDF tanpa watermark berhasil diunduh!');
}

function downloadCurrentJpg() {
  const d = getDoc(), p = getPage();
  if (!d || !p) return;
  const a = document.createElement('a');
  a.href = p.processed || p.original;
  a.download = `${d.title.replace(/[^\w\-]+/g, '_')}_hal${pageIdx + 1}.jpg`;
  a.click();
  closeModals();
  toast('Gambar JPG diunduh!');
}

function closeModals() {
  document.querySelectorAll('.modal-bg').forEach(m => m.classList.remove('open'));
}

loadDocs();
requestAnimationFrame(animateOrb);
