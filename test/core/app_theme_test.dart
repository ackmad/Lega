import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';

double contrast(Color first, Color second) {
  final luminances = [first.computeLuminance(), second.computeLuminance()]
    ..sort((a, b) => b.compareTo(a));
  return (luminances.first + 0.05) / (luminances.last + 0.05);
}

void main() {
  test('small text and default actions meet AA on project surfaces', () {
    final theme = buildAppTheme();
    const surfaces = [
      AppColors.surface,
      AppColors.background,
      Color(0xFFCFFAFE),
      Color(0xFFD1FAE5),
      Color(0xFFEDE9FE),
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
