<p align="center">
  <img src="assets/branding/zhot_logo.jpg" alt="Zhot Logo" width="88" style="border-radius: 20px;" />
</p>

<h1 align="center">Zhot</h1>

<p align="center">
  <strong>100% Offline Screenshot Intelligence for Android</strong><br/>
  A product by <a href="https://thephylax.com">ThePhylax</a>
</p>

<p align="center">
  <a href="https://thephylax.com/products/zhot/">Download &amp; Product Page</a> &middot;
  <a href="https://thephylax.com">thephylax.com</a>
</p>

---

## Overview

**Zhot** turns your cluttered Android Screenshots folder into an instant, searchable, private local vault. Every OCR scan, visual object tag, full-text search query, payment summary, reminder, and junk cleanup runs **100% on-device** with zero cloud uploads, zero accounts, and zero server cost.

## Key Features

- **100% On-Device Privacy** — Screenshots never leave the device; search and categorization work completely offline (including Airplane Mode).
- **Android Home Screen Quick Search Widget** — Add the native matte Zhot search bar widget directly to your Android home screen to jump straight into instant screenshot search without opening the app first.
- **App Lock (4-Digit PIN + Fingerprint / Face)** — Enable full App Lock from Settings with salted SHA-256 PIN protection, biometric unlock (`local_auth`), and configurable auto-lock delay (*Instant / 1 min / 5 min*).
- **Dual Offline AI Pipeline** — Extracts readable text via on-device ML Kit OCR (`google_mlkit_text_recognition`) and visual object tags (`google_mlkit_image_labeling`).
- **Millisecond Local Search (SQLite FTS5)** — Full-text prefix search with BM25 ranking and substring fallback across extracted text, visual labels, and filenames.
- **Smart Auto-Buckets** — Automatically organizes screenshots into *Payments*, *OTPs & Codes*, *Links & Shop*, *Contacts & Wi-Fi*, and *Visuals*.
- **Instant Action Chips & Screenshot Reminders** — One-tap *Copy OTP*, *Open Link*, *Call / Copy Phone*, *Copy Email*, *Copy Reference*, *Copy Wi-Fi Password*, *Copy All Text*, and *Remind Me* (local scheduled notifications for bills, flight tickets, or timetables).
- **Safe Junk Auto-Cleaner** — Identifies expired OTP screenshots (configurable 3 / 7 / 14 / 30 days) and exact SHA-256 duplicate copies (keeping originals safe), using Android's native Scoped Storage single-popup Batch Trash.
- **Background Indexing & Smart Resumable Updates** — Battery-safe WorkManager continues scans when minimized, notifies users when a new release is live at `https://thephylax.com/zhot/version.json`, caches downloaded APKs so cancelled installs resume instantly without re-downloading, and supports HTTP Range resume.
- **In-App Privacy Policy** — Transparent, self-contained Privacy Policy readable directly inside Settings and Onboarding with zero external redirects.
- **Soft UI Evolution Design** — Matte Light & Dark themes, separated pinned top bar + search bar, parallax Smart Buckets sheet, single seamless `from ThePhylax` launch screen, monochrome Lucide icons, and responsive grid breakpoints.

## Architecture

```text
lib/
├── core/
│   ├── theme/          # Matte Light & Dark Soft UI palettes and Material 3 theme
│   └── utils/          # Responsive grid breakpoints and byte-size formatters
├── data/
│   ├── db/             # Direct sqlite3 + FTS5 index (schema v4) & Reminders
│   └── models/         # ScreenshotRecord, ScreenshotCategory, ExtractedEntity, ScreenshotReminder
├── features/
│   ├── cleaner/        # Expired OTP & exact duplicate review + Batch Trash flow
│   ├── detail/         # Zoomable viewer + Instant Action Chips + Reminders + OCR inspector
│   ├── home/           # Separated top bar, parallax stats, Smart Buckets, Monthly Payments summary, grid
│   ├── lock/           # Soft UI 4-digit PIN + Biometric App Lock screen
│   ├── onboarding/     # Privacy-first Screenshots permission screen
│   ├── search/         # Instant millisecond local FTS5 search (also launched via Home Screen Widget)
│   └── settings/       # App Lock (PIN + Biometric), theme, OTP age, rebuild index, version & updates
├── services/           # Gallery, AI Indexer, Regex Classifier, PaymentSummary, AppLock, Biometric, Notifications, AppUpdate, BackgroundSync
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
| App Lock & Biometrics | `local_auth`, `crypto` (salted SHA-256 PIN) |
| Home Screen Search Widget | Native Android `AppWidgetProvider` + `MethodChannel` |
| Local Reminders & Alerts | `flutter_local_notifications`, `timezone` |
| Background Delta Sync | `workmanager` |
| Icons | `lucide_icons_flutter` |
| State Management | `provider` |
| In-App Updates | `package_info_plus`, `http`, `open_filex` |

## Getting Started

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
