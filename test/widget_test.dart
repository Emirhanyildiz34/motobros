import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:motobros/app/app.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('karşılama ekranı açılır', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MotobrosApp()),
    );
    await tester.pump();
    expect(find.textContaining('MOTO'), findsWidgets);
    expect(find.text('Kaskı tak, gir'), findsOneWidget);
  });
}
