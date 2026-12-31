import '../../core/scan_visual.dart';
import 'media_inventory.dart';

enum ScanStageState { waiting, active, paused, complete }

class ScanStageView {
  const ScanStageView(this.label, this.state, {this.detail, this.fraction});

  final String label;
  final ScanStageState state;
  final String? detail;
  final double? fraction;
}

/// MediaStore inventory and exact hashing precede these stages. SAF is an
/// independent, user-initiated scan and never advances with the media worker.
class ScanStages {
  const ScanStages(this.progress, {required this.paused});

  final ScanProgress? progress;
  final bool paused;

  int? get activeIndex {
    final p = progress;
    if (p == null) return null;
    return switch (p.stage) {
      'similar' => 0,
      'matching' => 1,
      'receipts' => 2,
      'verify' => null,
      _ => null,
    };
  }

  String get activeLabel {
    final index = activeIndex;
    if (index == null)
      return progress?.ready == true ? 'Memeriksa hasil' : 'Persiapan media';
    return 'Tahap ${index + 1} dari 4 • ${labels[index]}';
  }

  static const labels = [
    'Foto mirip',
    'Pencocokan foto',
    'OCR lokal',
    'Dokumen lokal',
  ];

  List<ScanStageView> get rows {
    final p = progress;
    final index = activeIndex;
    final visualDone =
        (p?.visualTotal != null &&
        p!.visualChecked == p.visualTotal &&
        p.stage != 'similar');
    final pairsDone = (p?.visualPairs ?? -1) >= 0;
    final ocrDone = p?.ocrTotal != null && p!.ocrChecked == p.ocrTotal;
    ScanStageState state(int i, bool done) => done
        ? ScanStageState.complete
        : index == i
        ? (paused ? ScanStageState.paused : ScanStageState.active)
        : ScanStageState.waiting;
    double? fraction(int? checked, int? total) =>
        checked == null || total == null || total <= 0 ? null : checked / total;
    String? count(int? checked, int? total, String unit) =>
        checked == null || total == null
        ? null
        : '${formatScanCount(checked)} / ${formatScanCount(total)} $unit';
    return [
      ScanStageView(
        labels[0],
        state(0, visualDone),
        detail: count(p?.visualChecked, p?.visualTotal, 'gambar'),
        fraction: fraction(p?.visualChecked, p?.visualTotal),
      ),
      ScanStageView(
        labels[1],
        state(1, pairsDone),
        detail: pairsDone
            ? '${formatScanCount(p!.visualPairs!)} pasangan ditemukan'
            : null,
      ),
      ScanStageView(
        labels[2],
        state(2, ocrDone),
        detail: count(p?.ocrChecked, p?.ocrTotal, 'gambar'),
        fraction: fraction(p?.ocrChecked, p?.ocrTotal),
      ),
      ScanStageView(
        labels[3],
        ScanStageState.waiting,
        detail: 'SAF dipilih terpisah setelah pemindaian media',
      ),
    ];
  }
}
