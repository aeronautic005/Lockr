import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockr/core/crypto/vault_crypto.dart';
import 'package:lockr/core/db/app_database.dart';
import 'package:lockr/core/security/vault_session_controller.dart';
import 'package:lockr/core/theme/lockr_theme.dart';
import 'package:lockr/features/dashboard/presentation/dashboard_screen.dart';
import 'package:lockr/features/vault/data/vault_repository.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSessionController extends VaultSessionController {
  _FakeSessionController(this._initial);
  final VaultSessionState _initial;

  @override
  VaultSessionState build() => _initial;
}

void main() {
  testWidgets('DashboardScreen renders cleanly on desktop without layout errors',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final keys = await VaultCrypto.deriveVaultKeys(VaultCrypto.generateDek());
    final repo = VaultRepository(db: db, keys: keys);
    await repo.createCredential(
      const CredentialDraft(
        title: 'BDO',
        username: 'atsusari@gmail.com',
        password: r'Str0ng!Pass#2026',
        categoryId: 'cat-banking',
      ),
    );
    await repo.createCredential(
      const CredentialDraft(
        title: 'Gmail',
        username: 'atsusari@gmail.com',
        password: 'weak',
        categoryId: 'cat-email',
      ),
    );

    final fakeState = VaultSessionState(
      status: VaultStatus.unlocked,
      database: db,
      keys: keys,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultSessionProvider
              .overrideWith(() => _FakeSessionController(fakeState)),
        ],
        child: MaterialApp(
          theme: LockrTheme.dark(),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Security Score'), findsOneWidget);
    expect(find.text('Accounts by Category'), findsOneWidget);
    expect(find.text('Security Goals'), findsOneWidget);
    expect(find.text('Quick Copy'), findsOneWidget);
    expect(find.text('Recent Activity'), findsOneWidget);
    expect(find.text('Security Score Meter'), findsOneWidget);

    keys.wipe();
    await db.close();
  });

  testWidgets('DashboardScreen renders cleanly on narrow window without layout errors',
      (tester) async {
    tester.view.physicalSize = const Size(860, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final keys = await VaultCrypto.deriveVaultKeys(VaultCrypto.generateDek());
    final repo = VaultRepository(db: db, keys: keys);
    await repo.createCredential(
      const CredentialDraft(
        title: 'BDO',
        username: 'atsusari@gmail.com',
        password: r'Str0ng!Pass#2026',
        categoryId: 'cat-banking',
      ),
    );

    final fakeState = VaultSessionState(
      status: VaultStatus.unlocked,
      database: db,
      keys: keys,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultSessionProvider
              .overrideWith(() => _FakeSessionController(fakeState)),
        ],
        child: MaterialApp(
          theme: LockrTheme.dark(),
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Security Score'), findsOneWidget);
    expect(find.text('Total accounts'), findsOneWidget);
    expect(find.text('Quick Copy'), findsOneWidget);

    keys.wipe();
    await db.close();
  });
}
