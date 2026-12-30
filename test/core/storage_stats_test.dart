import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/storage_stats.dart';

void main() {
  const gibibyte = 1024 * 1024 * 1024;

  group('StorageStats', () {
    test('keeps used, free, and available bytes distinct', () {
      final stats = StorageStats.fromMap({
        'volumePath': '/storage/emulated/0',
        'totalBytes': 256 * gibibyte,
        'freeBytes': 100 * gibibyte,
        'availableBytes': 98 * gibibyte,
        'measuredAtEpochMillis': 1_798_614_000_000,
      });

      expect(stats.usedBytes, 156 * gibibyte);
      expect(stats.availableBytes, 98 * gibibyte);
      expect(stats.volumePath, '/storage/emulated/0');
    });

    test('formats capacity using consistent binary units', () {
      expect(formatStorageBytes(1024 * 1024), '1,0 MB');
      expect(formatStorageBytes(1536 * 1024 * 1024), '1,5 GB');
      expect(formatStorageBytes(768), '768 B');
    });

    test(
      'rejects inconsistent values instead of rendering misleading stats',
      () {
        expect(
          () => StorageStats.fromMap({
            'volumePath': '/storage/emulated/0',
            'totalBytes': 10,
            'freeBytes': 11,
            'availableBytes': 12,
            'measuredAtEpochMillis': 0,
          }),
          throwsFormatException,
        );
      },
    );
  });
}
