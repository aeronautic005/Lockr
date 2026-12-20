# Lockr — Personal Digital Security Manager

![Lockr — Personal Digital Security Manager](screenshots/dashboard.png)

A zero-knowledge, offline-first personal password vault and digital security manager built with **Flutter 3.50** and **Dart 3.14**. Lockr helps you store credentials in a locally encrypted **SQLCipher 4** database, audit weak or reused passwords offline, generate high-entropy passwords and passphrases, track personal security hygiene, and export portable encrypted `.lockr` backups — with zero cloud dependency or telemetry.

---

## Description

*Lockr* brings modern fintech-grade clarity to personal digital security. Built around a **Deep Obsidian (`#0E0E10`)** and **Signal Orange (`#FF6B2B`)** visual system with custom vector branding (`LockrLogoMark` and bold `Unbounded` wordmark), Lockr combines a full-featured credential vault, real-time offline password health analytics, a configurable password/passphrase generator, an actionable Security Hub checklist, and an encrypted local audit trail inside a single desktop and mobile app. Everything is encrypted at rest on your device using **Argon2id**, **HKDF-SHA256**, **AES-256-GCM**, and **SQLCipher 4** — your Master Password and vault data never leave your machine.

## Problem Being Addressed

- **Password Reuse & Weak Credentials:** Reusing passwords or relying on short, predictable strings turns a single third-party data breach into a cascading compromise across email, banking, and personal accounts.
- **Cloud Breach Exposure & Subscription Lock-In:** Many mainstream password managers require paid cloud accounts and store encrypted vaults on remote servers, creating an attractive central target and ongoing vendor dependency.
- **Fragmented Security Hygiene:** Users rarely have one unified view that connects password strength, password age, 2FA adoption, security checklists, and vault access logs together.

## Objectives

1. Provide a **zero-knowledge, 100% offline** credential vault protected by modern memory-hard key derivation (**Argon2id**) and authenticated encryption (**AES-256-GCM** + **SQLCipher 4**).
2. Surface actionable security insights through a real-time **Security Score (0–100)**, offline weak/reused/aged/no-2FA auditing, and a built-in **Security Hub** checklist and awareness guide.
3. Deliver a fast, responsive desktop and mobile experience with a collapsible sidebar, global `Ctrl+K` quick search, clipboard auto-clear countdowns, and portable `.lockr` encrypted backup & CSV import workflows.

## Target Users

- Privacy-conscious individuals and developers who prefer **local-first, offline** control over their credentials without third-party cloud servers.
- Everyday users looking to eliminate weak and reused passwords, track 2FA coverage, and build stronger digital security habits.
- Multi-platform users running **Windows Desktop** and **Android** (with cross-platform Flutter readiness for macOS, Linux, and iOS).

## Main Features

- **Master Lock Screen & First-Run Onboarding (`LockScreen`):** Ambient obsidian-and-orange launch screen with stacked brand lockup, guided Master Password setup with live strength meter, brute-force exponential unlock backoff, and optional biometric quick re-unlock after cold-start Master Password verification.
- **Security Dashboard (`DashboardScreen`):** Time-of-day greeting header with quick search pill, **Hero Security Score** card (`0–100`) with clickable `AES-256` crypto status badge and 3-tier breakdown bars, 2×2 KPI quad (*Total Logins*, *Weak/Reused*, *2FA Enabled*, *Aged 90d+*), interactive 7-day **Vault Activity** stacked capsule chart, **Accounts by Category** donut breakdown, **Security Goals**, **Quick Copy** shortcuts, **Recent Activity** table, **Daily Security Brief**, and a 28-tick **Security Score Meter**.

| Master Lock Screen | Security Dashboard |
| :---: | :---: |
| ![Master Lock Screen](screenshots/lock_screen.png) | ![Security Dashboard](screenshots/dashboard.png) |

- **Account Vault & Credential Inspector (`VaultScreen`, `CredentialDetailPane`, `CredentialFormDialog`):** Split-pane master-detail workspace with audit filter pills (`All`, `Weak`, `Reused`, `Aged`, `No 2FA`), live search, sort toggle (`A–Z`, `Recent`, `Weakest`), category & tag filtering, hero identity header, one-click username/password copy with reveal toggle, inline **Password Health** bar with `Rotate Password`, collapsible **Password History** (`last 5`), and a clean 2-column **New / Edit Account** modal.
- **Password & Passphrase Generator (`GeneratorScreen`, `PasswordGenerator`):** Dual-mode **Random Password** and **Passphrase** generator with one-click presets, smooth tickless length/word-count sliders, character-set and look-alike exclusion toggles, live entropy & crack-time readout, one-click Copy/Regenerate, and a syntax-highlighted **Session History** with tap-to-restore.

| Account Vault & Inspector | Password & Passphrase Generator |
| :---: | :---: |
| ![Account Vault](screenshots/vault.png) | ![Password Generator](screenshots/generator.png) |

- **Security Hub — Checklist & Awareness Tips (`SecurityHubScreen`, `SecurityHubRepository`):** Unified progress tracker with clickable category tiers (*Passwords*, *Accounts*, *Device*, *Backups*), filterable security tasks (`All`, `Pending`, `Done`) with custom task creation that directly contributes to your Security Score, plus a 3-column **Awareness Tips** bento grid covering phishing, 2FA, backups, and device hygiene.
- **Encrypted Security Activity Log (`ActivityLogScreen`):** Local audit trail recording unlocks, failed attempts, vault changes, checklist updates, and backups, complete with category filter pills, segmented time-range selector (`All`, `Today`, `7d`, `30d`), live search, and an aligned `EVENT | TIME | STATUS` table.

| Security Hub (Checklist & Tips) | Encrypted Activity Log |
| :---: | :---: |
| ![Security Hub](screenshots/security_hub.png) | ![Activity Log](screenshots/activity_log.png) |

- **Vault Settings, Encrypted `.lockr` Backup & CSV Import (`SettingsScreen`, `BackupService`):** Single-column settings layout with segmented **Auto-Lock Timeout** (`Min`, `1m`, `5m`, `15m`, `30m`) and **Clipboard Auto-Clear** (`15s`, `30s`, `60s`, `Off`) controls, Biometric Quick Re-Unlock toggle, **Master Password** rotation (re-wraps the Vault Key with a fresh Argon2id salt), portable encrypted **`.lockr` Export & Restore** (Merge or Replace), **CSV Import** (Chrome, Bitwarden, and generic formats), immediate **Lock Now**, and a live Zero-Knowledge Architecture summary.
- **Adaptive Desktop Shell & Quick Search (`AppShell`, `QuickSearchDialog`):** Collapsible desktop navigation sidebar (`248px` ↔ `70px`) with left-accent active states, collapsible **Vault Filters** by category, sunset-orange clipboard auto-clear countdown banner, and an instant `Ctrl+K` command-palette style Quick Search modal.

| Vault Settings & Encrypted Backup |
| :---: |
| ![Vault Settings](screenshots/settings.png) |

## Security & Cryptographic Architecture

Lockr is engineered around a strict local zero-knowledge model. Full design details are documented in [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md).

| Security Layer | Mechanism | Purpose |
| :--- | :--- | :--- |
| **Key Derivation (KDF)** | `Argon2id` (19 MiB memory, 2 iterations, 1 lane, random 16-byte salt) | Derives a 256-bit Master Key from the Master Password while resisting GPU/ASIC brute-force attacks. |
| **Key Hierarchy** | `HKDF-SHA256` subkey separation | Splits the Master Key into isolated keys for SQLCipher DB encryption, AES-GCM field encryption, and HMAC blind indexing. |
| **Database Encryption** | `SQLCipher 4` (`sqlite3` + Drift) | Full-file authenticated encryption for the local SQLite database at rest. |
| **Field-Level Encryption** | `AES-256-GCM` (random 96-bit nonce per write) | Encrypts sensitive fields (passwords, notes, history) with authenticated integrity tags. |
| **Blind Reuse Detection** | Keyed `HMAC-SHA256` password fingerprints | Detects duplicate passwords across vault entries without storing or comparing plaintext. |
| **Brute-Force Defense** | Exponential unlock backoff (`3 → 5s`, `5 → 30s`, `7+ → 2m`) | Throttles repeated failed Master Password attempts on the lock screen. |
| **Memory & Session Hygiene** | Auto-lock timer + explicit RAM key zeroing | Closes SQLCipher, wipes clipboard, and zeroes in-memory decryption keys on lock or inactivity. |
| **Clipboard Protection** | Configurable auto-clear (`15s` / `30s` / `60s`) with live countdown | Automatically clears copied secrets from the system clipboard after use. |
| **Biometric Policy** | Cold-start Master Password required + OS `local_auth` | Enables fast biometric re-unlock within an active session without bypassing cold-start key derivation. |
| **Portable Backups** | `.lockr` v1 container (`Argon2id` + `AES-256-GCM`) | Cross-platform encrypted backup snapshots verifiable and restorable on Windows, Android, macOS, Linux, and iOS. |

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl + K` | Open global **Quick Search** vault palette |
| `Ctrl + L` | Immediately **Lock Vault** and wipe keys & clipboard |
| `F5` *(VS Code)* | Run Lockr on Windows Desktop (auto-cleans stale `lockr.exe` processes via `.vscode/tasks.json`) |

## Technologies Used

Built with **Dart (`^3.14.3`)** and **Flutter (`3.50.3`)**:

- **UI, Typography & Navigation:** `flutter`, `material_ui: ^1.1.0`, `google_fonts: ^9.0.0` (*Inter*, *JetBrains Mono*, *Unbounded*), `go_router: ^18.2.1`.
- **State Management:** `flutter_riverpod: ^3.5.0`.
- **Cryptography & Local Security:** `cryptography: ^2.9.0` (Argon2id, HKDF-SHA256, AES-256-GCM, HMAC-SHA256), `local_auth: ^3.0.4`, `flutter_secure_storage: ^11.2.0`.
- **Encrypted Local Database:** `drift: ^2.36.0`, `sqlite3: ^3.9.3` (compiled with `sqlcipher` native hook), `path_provider: ^2.1.6`, `path: ^1.9.1`, `uuid: ^4.7.0`.
- **Tooling & Testing:** `flutter_test`, `drift_dev`, `build_runner`, `flutter_lints`.

## Architecture & Engineering Highlights

- **Feature-First Modular Architecture:** Clean separation between `lib/core/` (cryptography, encrypted Drift DB, session/clipboard/biometric services, theme, custom vector logo) and `lib/features/` (`auth`, `dashboard`, `vault`, `generator`, `audit`, `checklist`, `activity_log`, `settings`).
- **Persistent Navigation with Reactive Auth Guards (`lib/app/router.dart`):** Uses a persistent `GoRouter` instance driven by `refreshListenable` rather than rebuilding the router on state changes, ensuring rock-solid Flutter Hot Reloads and clean lock/unlock route transitions.
- **Offline Password Strength & Audit Engine (`lib/features/audit/domain/password_strength_engine.dart`):** Scores credentials (`0–100`) using entropy estimation, common-pattern/dictionary penalties, password age (`>90d`), 2FA status, and HMAC-based reuse detection — entirely offline.
- **Encrypted Backup & Multi-Format CSV Migration (`lib/features/settings/data/backup_service.dart`):** Exports self-contained `.lockr` encrypted archives and supports Merge/Replace restoration plus CSV import from Chrome, Bitwarden, and generic password spreadsheets.
- **Automated Unit & Widget Test Suite (`test/`):** **18 passing tests** across 6 test files verifying cryptographic key derivation/encryption round-trips, backup export/restore integrity, password strength scoring, vault CRUD & reuse detection, and responsive Dashboard rendering with zero analyzer issues.

## Instructions for Running & Building the App

Requires **Flutter SDK 3.50+** (**Dart 3.14+**). For Windows Desktop builds, install **Visual Studio 2022** with the *Desktop development with C++* workload.

### 1. Install Dependencies
```bash
flutter pub get
```

### 2. Run on Windows Desktop
```bash
flutter run -d windows
```
*(Or open the project in VS Code and press **`F5`** — the included `.vscode/launch.json` and `.vscode/tasks.json` automatically stop any stale `lockr.exe` before building.)*

### 3. Run on Android
```bash
flutter run -d android
```

### 4. Run Automated Tests & Static Analysis
```bash
flutter test
flutter analyze
```

### 5. Build Release Binaries
- **Windows Release Executable** (`build\windows\x64\runner\Release\lockr.exe`):
  ```bash
  flutter build windows --release
  ```
- **Android Release APK**:
  ```bash
  flutter build apk --release
  ```

## Project Structure

```text
pubspec.yaml                        Flutter dependencies, SQLCipher hook & asset config
docs/
  ARCHITECTURE.md                   Detailed zero-knowledge cryptography & database spec
screenshots/
  lock_screen.png                   Master Lock Screen showcase
  dashboard.png                     Security Dashboard showcase
  vault.png                         Account Vault & Credential Inspector showcase
  generator.png                     Password & Passphrase Generator showcase
  security_hub.png                  Security Hub checklist showcase
  activity_log.png                  Encrypted Activity Log showcase
  settings.png                      Vault Settings & Encrypted Backup showcase
.vscode/
  launch.json                       VS Code Windows debug launch configuration
  tasks.json                        Pre-launch task to stop stale lockr.exe builds
lib/
  main.dart                         App entrypoint & ProviderScope bootstrap
  app/
    app.dart                        Root MaterialApp.router, LockrTheme & shortcuts
    router.dart                     GoRouter configuration with lock-state redirect guard
    shell/
      app_shell.dart                Collapsible desktop sidebar, mobile nav & clipboard banner
      quick_search_dialog.dart      Ctrl+K command-palette quick search modal
  core/
    crypto/
      vault_crypto.dart             Argon2id, HKDF-SHA256, AES-256-GCM & HMAC-SHA256 engine
      vault_metadata.dart           Vault salt, KDF params & wrapped-key persistence
    db/
      app_database.dart             Drift schema & SQLCipher 4 encrypted database opener
      app_database.g.dart           Generated Drift database code
      seed_data.dart                Default Security Hub checklist tasks & awareness tips
    security/
      biometric_service.dart        OS biometric quick re-unlock wrapper (local_auth)
      clipboard_manager.dart        Timed clipboard copy & auto-clear countdown controller
      vault_session_controller.dart Vault lifecycle, unlock backoff, auto-lock & RAM zeroing
    theme/
      lockr_theme.dart              Deep Obsidian & Signal Orange design tokens & typography
    widgets/
      lockr_logo.dart               Custom vector LockrLogoMark, LockrWordmark & sidebar icon
  features/
    activity_log/presentation/      activity_log_screen.dart
    audit/domain/                   password_strength_engine.dart
    auth/presentation/              lock_screen.dart
    checklist/                      data/security_hub_repository.dart, presentation/security_hub_screen.dart
    dashboard/presentation/         dashboard_screen.dart
    generator/                      domain/password_generator.dart, presentation/generator_screen.dart
    settings/                       data/backup_service.dart, presentation/settings_screen.dart
    vault/                          data/vault_repository.dart, presentation/{vault_screen,
                                    credential_detail_pane, credential_form_dialog, vault_filter_provider}.dart
test/
  core/vault_crypto_test.dart       Crypto KDF, AES-GCM & HMAC verification tests
  features/
    backup_service_test.dart        Encrypted .lockr export/restore & CSV import tests
    dashboard_screen_test.dart      Dashboard widget & responsive layout tests
    password_engine_test.dart       Strength scoring, generator & passphrase tests
    vault_repository_test.dart      Encrypted CRUD, history & reuse detection tests
  widget_test.dart                  App bootstrap smoke test
windows/                            Native Win32 runner, titlebar & multi-res app_icon.ico
android/                            Android manifest, Gradle config & mipmap launcher icons
```

## Known Limitations & Future Improvements

- **Local-Only by Design:** Lockr intentionally does not sync to a remote server; moving your vault between devices currently uses encrypted `.lockr` backup files.
- **No Browser Autofill Extension Yet:** Credentials are copied via one-click copy (with automatic clipboard clearing) rather than injected directly into browser forms.
- **Planned Enhancements:** Built-in TOTP (2FA) authenticator code generation, optional end-to-end encrypted multi-device sync, browser extension companion, and a web-hosted vault mode backed by IndexedDB or zero-knowledge cloud storage.
