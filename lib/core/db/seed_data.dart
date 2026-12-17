import 'package:drift/drift.dart';

import 'app_database.dart';

/// Pre-seeded default categories, security checklist tasks, and curated
/// security awareness tips inserted when a brand-new vault is initialized.
class SeedData {
  SeedData._();

  static List<CategoriesCompanion> defaultCategories() => [
        CategoriesCompanion.insert(
          id: 'cat-banking',
          name: 'Banking',
          iconName: 'landmark',
          sortOrder: const Value(0),
        ),
        CategoriesCompanion.insert(
          id: 'cat-social',
          name: 'Social Media',
          iconName: 'users',
          sortOrder: const Value(1),
        ),
        CategoriesCompanion.insert(
          id: 'cat-work',
          name: 'Work',
          iconName: 'briefcase',
          sortOrder: const Value(2),
        ),
        CategoriesCompanion.insert(
          id: 'cat-shopping',
          name: 'Shopping',
          iconName: 'shopping-bag',
          sortOrder: const Value(3),
        ),
        CategoriesCompanion.insert(
          id: 'cat-email',
          name: 'Email',
          iconName: 'mail',
          sortOrder: const Value(4),
        ),
        CategoriesCompanion.insert(
          id: 'cat-utilities',
          name: 'Utilities',
          iconName: 'wrench',
          sortOrder: const Value(5),
        ),
      ];

  static List<ChecklistItemsCompanion> defaultChecklistItems() => [
        // Passwords
        ChecklistItemsCompanion.insert(
          id: 'chk-master-unique',
          title: 'Use a unique, high-entropy Master Password',
          description: const Value(
            'Never reuse your Lockr master passphrase on any website or device.',
          ),
          category: 'Passwords',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-replace-reused',
          title: 'Eliminate all reused passwords',
          description: const Value(
            'Generate a unique password for every account so a single breach cannot cascade.',
          ),
          category: 'Passwords',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-upgrade-weak',
          title: 'Replace all weak passwords (score < 50)',
          description: const Value(
            'Upgrade short or predictable passwords to 16+ random characters.',
          ),
          category: 'Passwords',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-rotate-aged',
          title: 'Review passwords older than 6 months',
          description: const Value(
            'Rotate credentials for banking, email, and work accounts that have aged.',
          ),
          category: 'Passwords',
        ),
        // Accounts
        ChecklistItemsCompanion.insert(
          id: 'chk-email-2fa',
          title: 'Enable 2FA on your primary email',
          description: const Value(
            'Your email is the reset hub for most accounts—protect it with an authenticator app or security key.',
          ),
          category: 'Accounts',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-banking-2fa',
          title: 'Enable 2FA on all financial & banking accounts',
          description: const Value(
            'Prefer app-based TOTP or hardware keys over SMS whenever available.',
          ),
          category: 'Accounts',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-recovery-codes',
          title: 'Store 2FA recovery codes safely',
          description: const Value(
            'Keep backup recovery codes inside encrypted notes or an offline printed copy.',
          ),
          category: 'Accounts',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-audit-sessions',
          title: 'Sign out of old or unrecognized devices',
          description: const Value(
            'Review active sessions on Google, Apple, Microsoft, and social accounts.',
          ),
          category: 'Accounts',
        ),
        // Device
        ChecklistItemsCompanion.insert(
          id: 'chk-disk-encryption',
          title: 'Verify full-disk encryption is enabled',
          description: const Value(
            'Ensure BitLocker (Windows), FileVault (macOS), or device encryption (mobile) is active.',
          ),
          category: 'Device',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-os-updates',
          title: 'Enable automatic OS & browser security updates',
          description: const Value(
            'Patching vulnerabilities promptly blocks most automated exploits.',
          ),
          category: 'Device',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-auto-lock',
          title: 'Keep Lockr auto-lock and clipboard clear active',
          description: const Value(
            'Confirm auto-lock is set to 5 minutes or less and clipboard auto-clear is enabled.',
          ),
          category: 'Device',
        ),
        // Backups
        ChecklistItemsCompanion.insert(
          id: 'chk-encrypted-backup',
          title: 'Create your first encrypted .lockr backup',
          description: const Value(
            'Export an encrypted vault backup and store it on an offline USB drive or trusted backup location.',
          ),
          category: 'Backups',
        ),
        ChecklistItemsCompanion.insert(
          id: 'chk-emergency-sheet',
          title: 'Write down an offline emergency recovery hint',
          description: const Value(
            'Because Lockr is zero-knowledge, a forgotten master password cannot be reset.',
          ),
          category: 'Backups',
        ),
      ];

  static List<AwarenessTipsCompanion> defaultAwarenessTips() => [
        AwarenessTipsCompanion.insert(
          id: 'tip-phishing-urgency',
          title: 'Spotting Urgent Phishing Lures',
          category: 'Phishing',
          summary:
              'Attackers manufacture artificial deadlines to rush you past red flags.',
          content:
              'Legitimate banks and services rarely demand immediate login through an email link to avoid account suspension. Always inspect the sender domain carefully—look for subtle misspellings or lookalike TLDs—and navigate to the service manually via your bookmark or Lockr instead of clicking email links.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-verify-urls',
          title: 'How to Verify Suspicious Links Before Clicking',
          category: 'Links',
          summary:
              'Read the real root domain from right to left before entering credentials.',
          content:
              'In a URL like `login.paypal.security-check.example.com`, the actual domain is `example.com`, not `paypal.com`. Hover over links on desktop (or long-press on mobile) to inspect the true destination domain, and beware of shortened URLs in unsolicited messages.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-2fa-hierarchy',
          title: 'Not All 2FA Is Equal: Hardware > App > SMS',
          category: '2FA',
          summary:
              'Move critical accounts off SMS codes to an authenticator app or passkey.',
          content:
              'SMS verification codes can be intercepted through SIM-swapping attacks. Whenever a service supports it, switch to a TOTP authenticator app or a FIDO2 hardware security key, and store your backup recovery codes securely.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-credential-stuffing',
          title: 'Why Reusing One Password Puts Every Account at Risk',
          category: 'Passwords',
          summary:
              'Automated bots test leaked email/password pairs across thousands of sites.',
          content:
              'When a minor forum or store suffers a data breach, attackers immediately run credential-stuffing tools against banking, email, and shopping sites using the leaked list. A unique generated password per site completely neutralizes this attack vector.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-passphrases',
          title: 'When to Use a Diceware Passphrase vs. Random String',
          category: 'Passwords',
          summary:
              'Multi-word passphrases combine high entropy with human memorability.',
          content:
              'For accounts you must type manually on TVs, consoles, or boot screens—and for your Master Password—a 5- or 6-word random passphrase with separators is both easy to type accurately and mathematically resilient against brute-force guessing.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-social-engineering',
          title: 'Defending Against Tech Support & Impersonation Calls',
          category: 'Social Engineering',
          summary:
              'Never read a 2FA code or install remote-access software for an inbound caller.',
          content:
              'Caller ID can be spoofed effortlessly. If someone claiming to be your bank, IT desk, or carrier asks for a one-time code or password, hang up immediately and call the official number listed on the back of your card or official website.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-public-wifi',
          title: 'Staying Safe on Public Wi-Fi Networks',
          category: 'Device',
          summary:
              'Treat café, hotel, and airport Wi-Fi as untrusted networks.',
          content:
              'Ensure websites use HTTPS before logging in, disable automatic Wi-Fi joining and file sharing on public networks, and use a reputable VPN or your phone\'s cellular hotspot when accessing sensitive financial accounts.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-clipboard-hygiene',
          title: 'Why Clipboard Auto-Clear Matters',
          category: 'Device',
          summary:
              'Copied secrets can linger in clipboard history or be read by other apps.',
          content:
              'Leaving a password on your system clipboard risks accidentally pasting it into a chat window or exposing it to clipboard sync tools. Keep Lockr\'s 30-second clipboard clear enabled and disable cloud clipboard sync for sensitive devices.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-mfa-fatigue',
          title: 'Recognizing MFA Push-Fatigue Attacks',
          category: '2FA',
          summary:
              'Never approve an unexpected login notification just to make it stop.',
          content:
              'If your phone suddenly receives repeated login approval prompts you did not initiate, an attacker already has your password and is hoping you tap "Approve" out of frustration. Deny the prompt immediately and rotate that account\'s password.',
        ),
        AwarenessTipsCompanion.insert(
          id: 'tip-backup-discipline',
          title: 'The 3-2-1 Rule for Encrypted Vault Backups',
          category: 'Device',
          summary:
              'Zero-knowledge security means you own your recovery path.',
          content:
              'Because no server stores your Master Password, losing your device without a backup means losing access to your vault. Periodically export an encrypted `.lockr` backup and keep copies across at least two separate storage locations.',
        ),
      ];
}
