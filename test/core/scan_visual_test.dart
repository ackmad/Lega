import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/scan_visual.dart';

void main() {
  testWidgets('orbit moves only while active and respects reduced motion', (
    tester,
  ) async {
    Widget screen({required bool paused, required bool reduced}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: ScanVisual(value: .42, paused: paused, processed: 42),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(screen(paused: false, reduced: false));
    final icon = find.byIcon(Icons.photo_rounded);
    final start = tester.getCenter(icon);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getCenter(icon), isNot(start));
    expect(find.text('42%'), findsOneWidget);

    await tester.pumpWidget(screen(paused: true, reduced: false));
    final paused = tester.getCenter(icon);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getCenter(icon), paused);
    expect(find.text('Dijeda'), findsOneWidget);

    await tester.pumpWidget(screen(paused: false, reduced: true));
    final reduced = tester.getCenter(icon);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getCenter(icon), reduced);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown total has no percentage on a narrow screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: ScanVisual(value: null, paused: false, processed: 17),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Memindai'), findsOneWidget);
    expect(find.text('17 file diperiksa'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
