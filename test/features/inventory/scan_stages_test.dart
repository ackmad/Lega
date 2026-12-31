import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/features/inventory/media_inventory.dart';
import 'package:my_cleaning_memories/features/inventory/scan_stages.dart';

ScanProgress progress(
  String stage, {
  int checked = 0,
  int pairs = -1,
  int? ocrChecked,
  int? ocrTotal,
}) => ScanProgress({
  'session': 'test',
  'processed': 100,
  'stage': stage,
  'ready': stage == 'verify',
  'visualTotal': 20,
  'visualChecked': checked,
  'visualPairs': pairs,
  'ocrTotal': ocrTotal,
  'ocrChecked': ocrChecked,
});

void main() {
  test('persiapan tidak berpura-pura menjalankan tahap visual', () {
    final stages = ScanStages(
      ScanProgress({
        'session': 'test',
        'processed': 7,
        'stage': 'image',
        'ready': false,
      }),
      paused: false,
    );
    expect(stages.activeLabel, 'Persiapan media');
    expect(stages.rows.every((r) => r.state == ScanStageState.waiting), isTrue);
  });

  test('tahap aktif, jeda dan selesai mengikuti hasil nyata', () {
    var stages = ScanStages(progress('similar', checked: 10), paused: false);
    expect(stages.activeLabel, 'Tahap 1 dari 4 • Foto mirip');
    expect(stages.rows[0].fraction, .5);
    expect(stages.rows[1].state, ScanStageState.waiting);
    stages = ScanStages(progress('matching', checked: 20), paused: true);
    expect(stages.rows[0].state, ScanStageState.complete);
    expect(stages.rows[1].state, ScanStageState.paused);
    stages = ScanStages(
      progress('receipts', checked: 20, pairs: 3, ocrChecked: 4, ocrTotal: 8),
      paused: false,
    );
    expect(stages.activeLabel, 'Tahap 3 dari 4 • OCR lokal');
    expect(stages.rows.map((r) => r.state), [
      ScanStageState.complete,
      ScanStageState.complete,
      ScanStageState.active,
      ScanStageState.waiting,
    ]);
    expect(stages.rows[2].fraction, .5);
    stages = ScanStages(
      progress('verify', checked: 20, pairs: 3, ocrChecked: 8, ocrTotal: 8),
      paused: false,
    );
    expect(stages.rows[2].state, ScanStageState.complete);
    expect(stages.rows[3].state, ScanStageState.waiting);
  });
}
