# FreeDoc Scan (Android & iOS)

Aplikasi pemindai dokumen lintas platform berbasis **Flutter** yang menghadirkan fitur lengkap ala CamScanner / Adobe Scan secara **100% gratis dan tanpa watermark**.

## Fitur Utama
- **Auto Edge Detection & Perspective Crop**: Menggunakan native scanner (Google ML Kit di Android & Apple VisionKit di iOS) melalui `cunning_document_scanner`.
- **Multi-Page Scan & Impor Galeri**: Pindai hingga puluhan halaman sekaligus atau impor foto dari galeri.
- **Filter Peningkatan Gambar**: Asli, Magic Color, Abu-abu, Hitam Putih (B&W), dan Cerahkan, plus putar 90°.
- **OCR Gratis (Ekstrak Teks)**: Menggunakan `google_mlkit_text_recognition` langsung di perangkat (offline) untuk menyalin teks dari dokumen.
- **Tanda Tangan Digital (E-Signature)**: Gambar tanda tangan dengan warna hitam/biru/merah dan tempelkan langsung ke halaman dokumen.
- **Ekspor PDF & JPG Tanpa Watermark**: Buat PDF multi-halaman, pratinjau/cetak, atau bagikan langsung.
- **Pencarian & Favorit**: Cari dokumen berdasarkan judul maupun teks hasil OCR.

## Cara Build

### Opsi 1: Otomatis via GitHub Actions (Tanpa perlu Mac / SDK lokal)
1. Upload folder `free_doc_scan` ini ke repository GitHub Anda.
2. Buka tab **Actions** di GitHub, lalu jalankan workflow **Build Android & iOS**.
3. Setelah selesai, unduh file `.apk` (Android) dan `.ipa` unsigned (iOS) dari bagian **Artifacts**.

### Opsi 2: Build Lokal (Jika Flutter SDK sudah terpasang)
```bash
flutter create . --platforms=android,ios --project-name free_doc_scan --org com.freedocscan
flutter pub get
flutter build apk --release
```
*(Catatan: Build iOS lokal memerlukan macOS + Xcode).*
