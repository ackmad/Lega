import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';
import 'package:my_cleaning_memories/core/pastel.dart';

double contrast(Color first, Color second) {
  final luminances = [first.computeLuminance(), second.computeLuminance()]
    ..sort((a, b) => b.compareTo(a));
  return (luminances.first + 0.05) / (luminances.last + 0.05);
}

void main() {
  testWidgets('welcome art and scan progress respect reduced motion', (
    tester,
  ) async {
    for (final scanning in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: scanning
                  ? const ScanVisual(value: null, paused: false)
                  : const LayerArt(),
            ),
          ),
        ),
      );
      if (scanning) {
        expect(find.byType(ScanVisual), findsOneWidget);
        expect(find.byType(LayerArt), findsNothing);
        expect(find.text('Memindai'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        continue;
      }
      final art = find.byType(LayerArt);
      final layers = tester.widgetList<Image>(
        find.descendant(of: art, matching: find.byType(Image)),
      );
      const folder = '01_Selamat_Datang';
      expect(
        layers.map(
          (image) => ((image.image as ResizeImage).imageProvider as AssetImage)
              .assetName,
        ),
        orderedEquals([
          for (final name in LayerArt.welcome) 'assets/$folder/layer_$name.png',
        ]),
      );
      for (final animation in tester.widgetList<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>),
      )) {
        expect(animation.duration, Duration.zero);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  test('small text and default actions meet AA on project surfaces', () {
    final theme = buildAppTheme();
    const surfaces = [
      AppColors.surface,
      AppColors.background,
      Color(0xFFE0F7FF),
      Color(0xFFDCFCE7),
      Color(0xFFEFEAFF),
      Color(0xFFFFEDD5),
      Color(0xFFE0F2FE),
      Color(0xFFFCE7F3),
      Color(0xFFDCFCE7),
      AppColors.infoSurface,
      AppColors.safeSurface,
      AppColors.cautionSurface,
      AppColors.errorSurface,
    ];

    for (final surface in surfaces) {
      expect(
        contrast(theme.textTheme.bodyMedium!.color!, surface),
        greaterThanOrEqualTo(4.5),
        reason: 'body text on $surface',
      );
      expect(
        contrast(theme.textTheme.labelMedium!.color!, surface),
        greaterThanOrEqualTo(4.5),
        reason: 'label text on $surface',
      );
      expect(
        contrast(theme.colorScheme.primary, surface),
        greaterThanOrEqualTo(4.5),
        reason: 'default action text on $surface',
      );
    }
  });
}
