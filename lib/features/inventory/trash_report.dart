part of 'media_inventory.dart';

class TrashReport {
  TrashReport(Map data)
    : operation = data['operation'] as String,
      count = data['count'] as int,
      bytes = data['bytes'] as int,
      verified = data['verified'] as int,
      verifiedBytes = data['verifiedBytes'] as int,
      failed = data['failed'] as int,
      cancelled = data['cancelled'] as int,
      unknown = data['unknown'] as int,
      skipped = data['skipped'] as int,
      keepers = data['keepers'] as bool?,
      available = data['available'] as int?,
      finished = data['finished'] as int?,
      offset = data['offset'] as int,
      limit = data['limit'] as int,
      rows = (data['rows'] as List)
          .cast<Map>()
          .map(
            (r) => (
              position: r['position'] as int,
              size: r['size'] as int,
              status: r['status'] as String,
            ),
          )
          .toList() {
    if (operation.isEmpty ||
        count <= 0 ||
        bytes <= 0 ||
        verifiedBytes > bytes ||
        [
          verified,
          verifiedBytes,
          failed,
          cancelled,
          unknown,
          skipped,
          available ?? 0,
          offset,
        ].any((n) => n < 0) ||
        verified + failed + cancelled + unknown + skipped != count ||
        (verified == 0) != (verifiedBytes == 0) ||
        limit <= 0 ||
        offset >= count ||
        offset % limit != 0 ||
        rows.length != (count - offset).clamp(0, limit)) {
      throw const FormatException();
    }
    for (final (i, row) in rows.indexed) {
      if (row.position != i + offset + 1 ||
          row.size <= 0 ||
          !const {
            'trashed',
            'failed',
            'cancelled',
            'unknown',
            'skipped',
          }.contains(row.status)) {
        throw const FormatException();
      }
    }
  }
  final String operation;
  final int count,
      bytes,
      verified,
      verifiedBytes,
      failed,
      cancelled,
      unknown,
      skipped,
      offset,
      limit;
  final int? available, finished;
  final bool? keepers;
  final List<({int position, int size, String status})> rows;
}
