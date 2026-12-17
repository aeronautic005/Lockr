import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/lockr_theme.dart';
import 'router.dart';

class LockrApp extends ConsumerWidget {
  const LockrApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Lockr',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: LockrTheme.dark(),
      routerConfig: router,
    );
  }
}
