import 'package:flutter/services.dart';

class StorageStats {
  const StorageStats({
    required this.volumePath,
    required this.totalBytes,
    required this.freeBytes,
    required this.availableBytes,
    required this.measuredAt,
  });

  final String volumePath;
  final int totalBytes;
  final int freeBytes;
  final int availableBytes;
  final DateTime measuredAt;

  int get usedBytes => totalBytes - freeBytes;

  factory StorageStats.fromMap(Map<String, Object?> values) {
    final volumePath = values['volumePath'];
    final totalBytes = values['totalBytes'];
    final freeBytes = values['freeBytes'];
    final availableBytes = values['availableBytes'];
    final measuredAtEpochMillis = values['measuredAtEpochMillis'];

    if (volumePath is! String || volumePath.trim().isEmpty) {
      throw const FormatException('Volume penyimpanan tidak diketahui.');
    }
    if (totalBytes is! int ||
        freeBytes is! int ||
        availableBytes is! int ||
        measuredAtEpochMillis is! int) {
      throw const FormatException('Data kapasitas penyimpanan tidak lengkap.');
    }
    if (totalBytes <= 0 ||
        freeBytes < 0 ||
        availableBytes < 0 ||
        freeBytes > totalBytes ||
        availableBytes > freeBytes ||
        measuredAtEpochMillis <= 0) {
      throw const FormatException('Data kapasitas penyimpanan tidak valid.');
    }

    return StorageStats(
      volumePath: volumePath,
      totalBytes: totalBytes,
      freeBytes: freeBytes,
      availableBytes: availableBytes,
      measuredAt: DateTime.fromMillisecondsSinceEpoch(
        measuredAtEpochMillis,
      ).toLocal(),
    );
  }
}

class StorageStatsService {
  const StorageStatsService({
    this.channel = const MethodChannel('com.mycleaningmemories/storage'),
  });

  final MethodChannel channel;

  Future<StorageStats> read() async {
    final values = await channel.invokeMapMethod<String, Object?>(
      'getStorageStats',
    );
    if (values == null) {
      throw const FormatException('Data kapasitas penyimpanan tidak tersedia.');
    }
    return StorageStats.fromMap(values);
  }
}

String formatStorageBytes(int bytes) {
  if (bytes < 0) {
    throw ArgumentError.value(bytes, 'bytes', 'Tidak boleh negatif.');
  }

  const kibibyte = 1024;
  const mebibyte = kibibyte * 1024;
  const gibibyte = mebibyte * 1024;

  if (bytes >= gibibyte) {
    return '${_oneDecimal(bytes / gibibyte)} GB';
  }
  if (bytes >= mebibyte) {
    return '${_oneDecimal(bytes / mebibyte)} MB';
  }
  if (bytes >= kibibyte) {
    return '${(bytes / kibibyte).round()} KB';
  }
  return '$bytes B';
}

String _oneDecimal(double value) =>
    value.toStringAsFixed(1).replaceFirst('.', ',');
