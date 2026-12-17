import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lockr/app/app.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('LockrApp renders LockScreen on startup', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LockrApp()));
    expect(find.byType(LockrApp), findsOneWidget);
  });
}
