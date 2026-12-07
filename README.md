<p align="center">
  <img src="assets/branding/zhot_logo.jpg" alt="Zhot Logo" width="88" style="border-radius: 20px;" />
</p>

<h1 align="center">Zhot</h1>

<p align="center">
  <strong>100% Offline Visual Memory &amp; Study Vault for Android</strong><br/>
  A product by <a href="https://thephylax.com">ThePhylax</a>
</p>

<p align="center">
  <a href="https://thephylax.com/products/zhot/">Download &amp; Product Page</a> &middot;
  <a href="https://thephylax.com">thephylax.com</a>
</p>

<p align="center">
  <img src="assets/branding/zhot_showcase.jpg" alt="Zhot App Showcase" width="100%" />
</p>

---

## Overview

**Zhot** turns your cluttered Android Screenshots folder and university/school whiteboard photos into an instant, searchable local vault. Every OCR scan, visual object tag, full-text search query, Short Notes summary, Study PDF export, reminder, and junk cleanup runs **100% on-device** with zero cloud uploads, zero accounts, and zero server cost.

## Key Features

- **100% On-Device Privacy** — Photos and screenshots never leave the device; search, categorization, and Short Notes work completely offline (including Airplane Mode).
- **Study Packs & Offline Short Notes** — Smart selfie-filtering Camera Board Scanner detects whiteboards, projector slides, and notebook pages, auto-clusters 60-minute lecture sessions into Subject Packs, generates offline Revision Short Notes (Definitions, Bullets, Key Terms), and exports clean A4 Study PDFs in one tap.
- **Dual Offline AI Pipeline** — Extracts readable text via on-device ML Kit OCR (`google_mlkit_text_recognition`) and visual object tags (`google_mlkit_image_labeling`).
- **Millisecond Local Search (SQLite FTS5)** — Full-text prefix search with BM25 ranking and substring fallback across screenshots, board photos, visual labels, and filenames.
- **Smart Auto-Buckets & Monthly Payment Summary** — Deterministic regex classifier automatically organizes screenshots into *Payments*, *OTPs & Codes*, *Links & Shop*, *Contacts & Wi-Fi*, *Study & Notes*, and *Visuals*, plus auto-calculates monthly `LKR / Rs. / INR / USD / EUR` receipt totals offline.
- **Instant Action Chips** — One-tap actions extracted directly from screenshots: *Copy OTP*, *Open Link*, *Call / Copy Phone*, *Copy Email*, *Copy Reference*, *Copy Wi-Fi Password*, *Remind Me*, and *Copy All Text*.
- **Biometric Private Vault** — Protect sensitive bank slips, ID cards, and Wi-Fi passwords behind Fingerprint, Face Unlock, or Device PIN (`local_auth`), hiding them from the main Vault and search.
- **Screenshot Reminders** — Schedule local offline notifications on bills, flight tickets, or exam timetables (*In 2 Hours*, *Tonight 8 PM*, *Tomorrow 9 AM*, or custom date/time); tapping opens that exact screenshot.
- **Safe Junk Auto-Cleaner** — Identifies expired OTP screenshots (configurable 3 / 7 / 14 / 30 days) and exact SHA-256 duplicate copies (keeping originals safe), using Android's native Scoped Storage single-popup Batch Trash.
- **Background Indexing & Update Notifications** — Battery-safe WorkManager continues scans when the app is minimized and notifies users when a new release is published at `https://thephylax.com/zhot/version.json`.
- **Soft UI Evolution Design** — Matte Light & Dark themes, separated pinned top bar + search bar, parallax Vault & Study Packs sheets, single seamless `from ThePhylax` launch screen, monochrome Lucide icons, and responsive grid breakpoints.

## Architecture

```text
lib/
├── core/
│   ├── theme/          # Matte Light & Dark Soft UI palettes and Material 3 theme
│   └── utils/          # Responsive grid breakpoints and byte-size formatters
├── data/
│   ├── db/             # Direct sqlite3 + FTS5 index (schema v3), Study Packs, Private Vault & Reminders
│   └── models/         # ScreenshotRecord, ScreenshotCategory, ExtractedEntity, StudyPack, ScreenshotReminder
├── features/
│   ├── cleaner/        # Expired OTP & exact duplicate review + Batch Trash flow
│   ├── detail/         # Zoomable viewer + Instant Action Chips + Reminders + Lock + OCR inspector
│   ├── home/           # Separated top bar, Vault | Study Packs switcher, parallax stats, Smart Buckets, Payments summary
│   ├── onboarding/     # Privacy-first Screenshots & Gallery permission screen
│   ├── search/         # Instant millisecond local FTS5 search across Vault and Study Boards
│   ├── settings/       # Theme, OTP age, camera scan range, Private Vault, rebuild index, version & updates
│   ├── study/          # Study Packs parallax workspace & Lecture Pack detail (Short Notes + Board Photos + PDF)
│   └── vault/          # Biometric-protected Private Vault screen
├── services/           # Gallery, AI Indexer, Regex Classifier, StudyNoteDetector, ShortNotes, StudyPdf, PaymentSummary, BiometricVault, Notifications, AppUpdate, BackgroundSync
├── state/              # ZhotController (ChangeNotifier)
└── widgets/            # Shared Soft UI kit, bounded-concurrency thumbnail pipeline, update sheet
```

## Tech Stack

| Layer | Package / Technology |
| :--- | :--- |
| Framework | Flutter (Dart 3) |
| Gallery & Scoped Storage | `photo_manager` |
| Offline OCR | `google_mlkit_text_recognition` |
| Offline Visual Tagging | `google_mlkit_image_labeling` |
| Local Search Database | `sqlite3` (SQLite FTS5) |
| Offline Study PDF Export | `pdf` |
| Biometric Private Vault | `local_auth` |
| Local Reminders & Alerts | `flutter_local_notifications`, `timezone` |
| Duplicate Hashing | `crypto` (SHA-256) |
| Background Delta Sync | `workmanager` |
| Icons | `lucide_icons_flutter` |
| State Management | `provider` |
| In-App Updates | `package_info_plus`, `http`, `open_filex` |

## Getting Started

### Prerequisites

- Flutter SDK `3.47+` (Dart `3.13+`)
- Android SDK (API 24+, compileSdk 37)

### Run Locally

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Build Optimized Release APKs

```bash
flutter build apk --release --split-per-abi
```

## About ThePhylax

Zhot is designed and built by **ThePhylax** ([thephylax.com](https://thephylax.com)).
