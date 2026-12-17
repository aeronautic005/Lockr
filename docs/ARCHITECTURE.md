# Lockr – Technical Architecture & Build Specification

This document records the agreed technical architecture, security model, data schema, and MVP scope for **Lockr**, a cross-platform Personal Digital Security Manager.

---

## 1. Tech Stack & Platform Strategy

- **Framework:** Flutter (single Dart codebase)
- **Primary Development & Testing Targets:** Windows Desktop + Android
- **Secondary Targets (kept ready in project structure):** iOS, macOS, Linux
- **State Management & Routing:** Riverpod + GoRouter
- **Code Organization:** Feature-first Clean Architecture
- **Localization:** English-only for MVP (strings structured cleanly for future i18n)

---

## 2. Security & Cryptography Architecture

### A. Encryption at Rest (Defense-in-Depth)
1. **Master Key Derivation (KDF):**
   - Derive a Key Encryption Key (KEK) from the user's Master Password using **Argon2id** with a random per-vault salt (stored alongside vault metadata).
2. **Wrapped Vault Key (DEK):**
   - Generate a random 256-bit Data Encryption Key (DEK) at vault creation.
   - Encrypt (wrap) the DEK with the KEK using **AES-256-GCM**.
   - **Benefit:** Changing the master password only requires re-wrapping the DEK—no full-vault re-encryption needed.
3. **Full-Database Encryption:**
   - Local database powered by **Drift (SQLite)** backed by **SQLCipher**, keyed from the unwrapped DEK (via HKDF subkey).
4. **Field-Level Encryption:**
   - Sensitive fields (`encrypted_password`, `encrypted_notes`, and password history entries) are additionally encrypted at the application layer with **AES-256-GCM** (unique random nonce per value) using a dedicated HKDF subkey derived from the DEK.
   - Plaintext passwords are only decrypted on demand (reveal, copy, audit) and never persisted to disk.
5. **Safe Password Reuse Detection:**
   - Compute `password_hash_fingerprint` using **HMAC-SHA256** with a dedicated HKDF subkey derived from the DEK.
   - Allows fast local duplicate detection without exposing passwords to offline dictionary/rainbow-table attacks.

### B. Master Access, Biometrics & Lockout Policy
- **Cold App Start:** Always requires the Master Password.
- **Quick Re-Unlock:** Optional device biometrics (Android BiometricPrompt / Windows Hello / Face ID / Touch ID) via `local_auth` + OS Keystore (`flutter_secure_storage`) for unlocking after auto-lock or backgrounding.
- **Failed Attempt Throttling:** Exponential backoff after consecutive failures:
  - 3 failures → 5s cooldown
  - 5 failures → 30s cooldown
  - 7+ failures → 2m cooldown
- **Pre-Unlock Failed Attempt Logging:** Failed unlock attempts occurring while the SQLCipher DB is locked are buffered locally (timestamp + event type only, no password data) and flushed into `activity_logs` on the next successful unlock.
- **Auto-Lock:** Default **5 minutes** of inactivity (configurable: 1m, 5m, 15m, 30m, or immediately on minimize/background).
- **Clipboard Hygiene:** Auto-clear copied passwords after **30 seconds** by default (configurable: 15s, 30s, 60s, Off).

---

## 3. Relational Data Schema (Drift / SQLCipher)

### `categories`
| Column | Type | Notes |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID |
| `name` | `TEXT NOT NULL` | e.g., Banking, Social Media, Work, Shopping, Email, Utilities |
| `icon_name` | `TEXT NOT NULL` | Icon identifier |
| `sort_order` | `INTEGER DEFAULT 0` | Display ordering |

### `credentials`
| Column | Type | Notes |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID |
| `category_id` | `TEXT FK -> categories(id)` | Nullable / default category |
| `title` | `TEXT NOT NULL` | Service name |
| `website_url` | `TEXT` | Optional URL |
| `username` | `TEXT NOT NULL` | Username or email |
| `encrypted_password` | `TEXT NOT NULL` | AES-256-GCM ciphertext + nonce |
| `encrypted_notes` | `TEXT` | AES-256-GCM ciphertext + nonce |
| `is_favorite` | `BOOLEAN DEFAULT 0` | Pinned in Favorites view |
| `is_archived` | `BOOLEAN DEFAULT 0` | Hidden from active vault & score calculations |
| `has_2fa_enabled` | `BOOLEAN DEFAULT 0` | User-tracked 2FA status |
| `strength_score` | `INTEGER DEFAULT 0` | 0–100 |
| `password_hash_fingerprint` | `TEXT` | Keyed HMAC-SHA256 for safe local reuse detection |
| `password_updated_at` | `DATETIME NOT NULL` | Updated only when password changes (for 6-month aging) |
| `created_at` | `DATETIME DEFAULT CURRENT_TIMESTAMP` | |
| `updated_at` | `DATETIME DEFAULT CURRENT_TIMESTAMP` | |

### `tags` & `credential_tags`
- `tags`: `id (TEXT PK)`, `name (TEXT UNIQUE NOT NULL)`
- `credential_tags`: `credential_id (TEXT FK)`, `tag_id (TEXT FK)` — composite primary key `(credential_id, tag_id)`

### `password_history`
| Column | Type | Notes |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID |
| `credential_id` | `TEXT FK -> credentials(id)` | `ON DELETE CASCADE` |
| `encrypted_password` | `TEXT NOT NULL` | AES-256-GCM encrypted previous password |
| `changed_at` | `DATETIME DEFAULT CURRENT_TIMESTAMP` | Retain last 5 entries per credential |

### `checklist_items`
| Column | Type | Notes |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID |
| `title` | `TEXT NOT NULL` | |
| `description` | `TEXT` | |
| `category` | `TEXT NOT NULL` | `Passwords`, `Accounts`, `Device`, `Backups` |
| `is_completed` | `BOOLEAN DEFAULT 0` | |
| `completed_at` | `DATETIME` | |

### `activity_logs`
| Column | Type | Notes |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID |
| `event_type` | `TEXT NOT NULL` | `UNLOCK_SUCCESS`, `UNLOCK_FAIL`, `ITEM_CREATED`, `ITEM_UPDATED`, `PASSWORD_UPDATED`, `ITEM_DELETED`, `VAULT_EXPORTED`, `VAULT_IMPORTED`, `MASTER_PASSWORD_CHANGED` |
| `description` | `TEXT NOT NULL` | Human-readable summary |
| `related_credential_id` | `TEXT FK -> credentials(id)` | `ON DELETE SET NULL` |
| `created_at` | `DATETIME DEFAULT CURRENT_TIMESTAMP` | |

### `awareness_tips`
| Column | Type | Notes |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID |
| `title` | `TEXT NOT NULL` | |
| `category` | `TEXT NOT NULL` | `Phishing`, `Links`, `2FA`, `Social Engineering`, `Passwords`, `Device` |
| `summary` | `TEXT NOT NULL` | |
| `content` | `TEXT NOT NULL` | Markdown/rich body |
| `is_read` | `BOOLEAN DEFAULT 0` | |

---

## 4. Password Strength Engine & Security Score

### Password Strength Checker (100% Offline)
- **zxcvbn-style heuristic engine** evaluating:
  - Character set entropy and length
  - Pattern detection (keyboard walks, sequences, repeated characters, dates, l33t substitutions)
  - Bundled offline common-password dictionary (top 10k)
- Outputs a normalized **0–100 score** plus actionable feedback hints.
- **Vulnerability Flags:**
  - **Weak:** `strength_score < 50`
  - **Reused:** Matching `password_hash_fingerprint` across 2+ active credentials
  - **Aged:** `password_updated_at` older than 6 months (180 days)
  - **Missing 2FA:** `has_2fa_enabled == false`

### Overall Security Score (0–100)
Calculated across **active (non-archived)** credentials and checklist items:
- **40%** — Average password strength (`avg(strength_score)`)
- **25%** — Password uniqueness (`% of active credentials with a unique password`)
- **15%** — Freshness & 2FA coverage (50/50 split between `% non-aged` and `% with 2FA enabled`)
- **20%** — Security Checklist completion rate

*Empty vault state:* Display a guided onboarding/baseline state rather than a misleading `0` or `100`.

---

## 5. Backup, Restore & Import

### Encrypted `.lockr` Backup Format
- Portable, versioned JSON payload encrypted with **AES-256-GCM** + **Argon2id** (using either the current master password or a user-chosen backup passphrase).
- Works across all platforms (Windows, Android, iOS, macOS, Linux).
- **Restore Modes:**
  - **Replace:** Wipes current vault and restores backup contents.
  - **Merge:** Imports non-duplicate categories, credentials, tags, and checklist progress.

### CSV Import
- Supports importing logins from **Chrome**, **Bitwarden**, and **generic CSV** (with column mapping preview).
- Automatically computes strength scores and keyed reuse fingerprints on import and logs a `VAULT_IMPORTED` event.

---

## 6. Project Structure (Feature-First Clean Architecture)

```text
lib/
├── app/
│   ├── app.dart                 # MaterialApp.router & theme wiring
│   └── router.dart              # GoRouter routes & lock-state redirect guard
├── core/
│   ├── crypto/                  # Argon2id KDF, HKDF, AES-256-GCM, HMAC, DEK manager
│   ├── db/                      # Drift database, SQLCipher setup, DAOs, seed data
│   ├── security/                # Auto-lock timer, clipboard manager, backoff tracker
│   ├── theme/                   # Design tokens & themes (TBD in UI/UX discussion)
│   └── utils/                   # Shared helpers & extensions
└── features/
    ├── auth/                    # Onboarding, Unlock screen, Biometrics, Change Master Password
    ├── dashboard/               # Security Score calculation, Alert cards, Home view
    ├── vault/                   # Account list, Search/Filters, Detail, Add/Edit, History, Tags
    ├── generator/               # Random password & Passphrase generator + live strength meter
    ├── audit/                   # Offline zxcvbn-style strength engine & vulnerability queries
    ├── checklist/               # Security Checklist tasks & progress tracking
    ├── awareness/               # Curated Security Awareness Tips & contextual nudges
    ├── activity_log/            # Audit trail feed & filters
    └── settings/                # Timers, Biometrics toggle, .lockr Backup/Restore, CSV Import
```

---

## 7. Pre-Seeded Defaults

- **Categories (6):** Banking, Social Media, Work, Shopping, Email, Utilities
- **Security Checklist (~12–15 tasks):** Grouped under Passwords, Accounts, Device, and Backups
- **Security Awareness Tips (~10–12 guides):** Covering Phishing, Suspicious Links, 2FA Hygiene, Social Engineering, Password Reuse, and Public Wi-Fi
- **Timers:** Auto-lock = 5 min; Clipboard clear = 30s

---

## 8. Phased MVP Roadmap

1. **Phase 1 — Security Foundation & Local Storage:** Flutter scaffold, Drift + SQLCipher, Argon2id + DEK wrapping, Unlock/Onboarding flow, auto-lock, exponential backoff.
2. **Phase 2 — Account Vault Core:** CRUD credentials, categories, tags, Favorites/Archive, password masking, one-tap copy + clipboard auto-clear, password history.
3. **Phase 3 — Password Generator & Strength Engine:** Random + passphrase generator, offline zxcvbn-style scorer, keyed HMAC reuse detection, 6-month aging detection.
4. **Phase 4 — Security Dashboard & Checklist:** Weighted 0–100 Security Score, clickable alert cards, interactive seeded Security Checklist.
5. **Phase 5 — Activity Log, Awareness Hub, Backup/Import & Responsive Polish:** Event logging & filtering, Awareness Tips library, `.lockr` backup/restore, CSV import, desktop/mobile responsive polish.
6. **Phase 6 — Security Testing & Release Prep:** Crypto/lockout/clipboard/backup edge-case testing, Windows & Android release builds.

---

## 9. UI/UX & Visual Design System

### A. Colorway & Aesthetic Direction (Dark-Only / Pitch-Black + Selective Muted Accents)
Inspired by matte obsidian bento dashboards and minimal technical workspaces:
- **Canvas & Surfaces:**
  - App Background (OLED / Pitch Black): `#0A0A0C`
  - Primary Card / Tile Surface: `#141417`
  - Elevated / Hover Surface: `#1C1C21`
  - Hairline Borders (`1px`, no heavy drop shadows): `#26262B`
- **Typography & High-Contrast Focus:**
  - Primary Text & Active Buttons/Pills: `#F5F5F7` / `#FFFFFF` (with `#0A0A0C` text on white surfaces)
  - Secondary Text: `#8E8E98`
  - Muted / Meta Text: `#5C5C66`
  - Font Pairing: **Inter** (UI labels & body) + **JetBrains Mono** (passwords, Security Score digits, counts, timestamps, telemetry)
- **Selective Muted Accents (Bento Highlight Blocks):**
  - Muted Slate Blue: `#52678A` (Featured Dashboard tile — Next Recommended Checklist Action & Security Score ring)
  - Warm Stone / Sand: `#C2C0B6` (Contrasting secondary highlight tile — Daily Awareness Tip)
- **Desaturated Semantic Status Indicators (Dots, Thin Bars & Pills Only):**
  - Strong / 2FA Enabled: Muted Sage `#5E9E7A`
  - Fair / Aged Warning: Muted Amber `#C49A52`
  - Weak / Reused / Failed Unlock: Muted Crimson `#C25A5A`

### B. Responsive Layout & Element Placement
- **Desktop (≥ 900px):**
  - Collapsible left navigation rail (~240px) with Lockr mark, `Ctrl+K` quick search, `+ Add` white CTA, 5 primary nav items (`Dashboard`, `Vault`, `Generator`, `Security Hub`, `Activity Log`), collapsible Vault filter tree (`Favorites`, `Archive`, and `Categories | Tags` segmented switch with count badges), and bottom-pinned `Settings` + `Lock Vault`.
  - **Dashboard:** Top monospace telemetry strip (`ACCOUNTS`, `2FA COVERAGE`, `REUSED`, `AUTO-LOCK`) + 2-row bento grid (Security Score radial ring, Slate-Blue next-action card, clickable Alert Stack, monochrome Password Health chart + recent logs, Warm Stone Daily Tip card).
  - **Vault:** 3-pane master-detail layout (Left Sidebar → Center searchable account list with audit filter chips → Right Credential Detail inspector with reveal/copy, live clipboard countdown, strength breakdown, and collapsible last-5 password history).
- **Mobile (< 900px):**
  - Pitch-black bottom navigation bar (`Dashboard`, `Vault`, `Generator`, `Hub`, `Logs`) with `Settings` & `Lock` in the top app bar.
  - Dashboard stacks into a 2-column compact top bento + single-column cards; Vault uses full-screen list → full-screen Credential Detail.

---

## 10. Local Toolchain Readiness

- Verify/install Flutter SDK, Windows C++ desktop build tools (Visual Studio), and Android SDK/emulator before Phase 1 scaffolding.
