part of 'media_inventory.dart';

enum PhotoCategory {
  all('Semua foto'),
  screenshots('Screenshot'),
  receipts('Bukti transfer'),
  duplicates('Duplikat'),
  similar('Foto mirip'),
  large('File besar');

  const PhotoCategory(this.label);
  final String label;
}

enum PhotoSource {
  all('Semua sumber'),
  whatsapp('WhatsApp'),
  camera('Kamera'),
  unknown('Sumber tak dikenal');

  const PhotoSource(this.label);
  final String label;
}

enum PhotoDate { all, range, unknown }

class PhotoCounts {
  PhotoCounts(Map data, int images)
    : receipts = data['receipts'] == null
          ? null
          : ReceiptCounts(data['receipts'] as Map, images),
      whatsapp = data['whatsapp'] as int,
      screenshots = data['screenshots'] as int {
    if (whatsapp < 0 ||
        whatsapp > images ||
        screenshots < 0 ||
        screenshots > images)
      throw const FormatException();
  }
  final int whatsapp, screenshots;
  ReceiptCounts? receipts;
}

class ReceiptCounts {
  ReceiptCounts(Map data, int images)
    : checked = data['checked'] as int,
      likely = data['likely'] as int,
      uncertain = data['uncertain'] as int,
      failed = data['failed'] as int {
    if (likely < 0 ||
        uncertain < 0 ||
        failed < 0 ||
        likely + uncertain + failed > checked ||
        checked > images) {
      throw const FormatException();
    }
  }
  final int checked, likely, uncertain, failed;
}

class ReceiptStatus {
  ReceiptStatus(Map data)
    : state = data['receipt'] as String?,
      reasons = data['reasons'] as int? ?? 0,
      locked = data['locked'] as bool? ?? false {
    if (!const {
          null,
          'likely',
          'uncertain',
          'failed',
          'clear',
        }.contains(state) ||
        reasons < 0 ||
        reasons > 63 ||
        (flagged && data['locked'] is! bool) ||
        (!flagged && locked)) {
      throw const FormatException();
    }
  }
  final String? state;
  final int reasons;
  final bool locked;
  bool get flagged => state != null && state != 'clear';
  String get title => switch (state) {
    'likely' => 'Kemungkinan bukti transfer',
    'uncertain' => 'Hasil meragukan. Periksa gambar.',
    'failed' => 'Teks gagal dibaca. Periksa gambar.',
    'clear' => 'Belum ada indikasi kuat.',
    _ => 'Teks belum diperiksa.',
  };
  String get protection =>
      locked ? 'Bukti dilindungi' : 'Perlindungan bukti dibuka';
  String get explanation {
    const labels = [
      'nominal rupiah',
      'status transaksi',
      'nomor referensi',
      'waktu',
      'penyedia pembayaran',
      'kata terkait transaksi',
    ];
    return [
      for (var i = 0; i < labels.length; i++)
        if ((reasons & (1 << i)) != 0) labels[i],
    ].join(' · ');
  }
}

class TaggedPhoto {
  TaggedPhoto(Map data)
    : entry = MediaEntry(data),
      source = PhotoSource.values.byName(data['source'] as String),
      sourceHint = data['sourceHint'] as String?,
      shotHint = data['shotHint'] as String?,
      screenShape = data['screenShape'] == true,
      stamp = data['stamp'] as int?,
      dateKind = data['dateKind'] as String {
    const hints = {'name', 'folder', 'both', null};
    if (entry.video ||
        entry.id == null ||
        source == PhotoSource.all ||
        !hints.contains(sourceHint) ||
        !hints.contains(shotHint) ||
        (source == PhotoSource.unknown) != (sourceHint == null) ||
        !const {'taken', 'modified', 'unknown'}.contains(dateKind) ||
        (dateKind == 'unknown') != (stamp == null) ||
        (stamp != null && (stamp! <= 0 || stamp! > 253402300799999)))
      throw const FormatException();
  }
  final MediaEntry entry;
  final PhotoSource source;
  final String? sourceHint, shotHint;
  final bool screenShape;
  final String dateKind;
  final int? stamp;
}

class PhotoPage {
  PhotoPage(Map data)
    : offset = data['offset'] as int,
      limit = data['limit'] as int,
      count = data['count'] as int,
      rows = (data['rows'] as List).cast<Map>().map(TaggedPhoto.new).toList() {
    if (count < 0 ||
        limit <= 0 ||
        offset < 0 ||
        offset % limit != 0 ||
        (offset > 0 && offset >= count) ||
        rows.length != (count - offset).clamp(0, limit) ||
        rows
                .map((photo) => (photo.entry.volume, photo.entry.id))
                .toSet()
                .length !=
            rows.length) {
      throw const FormatException();
    }
  }
  final int offset, limit, count;
  final List<TaggedPhoto> rows;
}
