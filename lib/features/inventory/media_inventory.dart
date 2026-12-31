import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/android_app_service.dart';

part 'trash_report.dart';
part 'photo_page.dart';

class MediaEntry {
  MediaEntry(Map data)
    : receipt = ReceiptStatus(data),
      id = data['id'] as int?,
      favorite = data['favorite'] == true,
      decision = data['decision'] as String? ?? 'none',
      name = data['name'] as String?,
      folder = data['folder'] as String?,
      volume = data['volume'] as String,
      video = data['video'] as bool,
      size = data['size'] as int? {
    if (data.containsKey('documentKey') ||
        data.containsKey('kind') ||
        data.containsKey('uri') ||
        volume.isEmpty ||
        (size ?? 0) < 0) {
      throw const FormatException();
    }
  }

  final ReceiptStatus receipt;
  final int? id;
  final bool favorite;
  final String decision;
  final String? name;
  final String? folder;
  final String volume;
  final bool video;
  final int? size;
}

class DuplicateSummary {
  DuplicateSummary(Map data)
    : groups = data['groups'] as int,
      files = data['files'] as int,
      bytes = data['bytes'] as int,
      failed = data['failed'] as int,
      skipped = data['skipped'] as int {
    if (groups < 0 ||
        files < groups * 2 ||
        bytes < 0 ||
        failed < 0 ||
        skipped < 0 ||
        (groups == 0) != (files == 0) ||
        (files == 0) != (bytes == 0)) {
      throw const FormatException();
    }
  }

  final int groups, files, bytes, failed, skipped;
}

class DuplicateGroup {
  DuplicateGroup(Map data)
    : copies = data['copies'] as int,
      size = data['size'] as int,
      offset = data['offset'] as int,
      limit = data['limit'] as int,
      rows = (data['rows'] as List).cast<Map>().map(MediaEntry.new).toList() {
    if (copies < 2 ||
        size <= 0 ||
        limit < 1 ||
        offset < 0 ||
        offset >= copies ||
        offset % limit != 0 ||
        rows.length != (copies - offset).clamp(0, limit) ||
        rows.any((entry) => entry.size != size))
      throw const FormatException();
  }
  final int copies, size, offset, limit;
  final List<MediaEntry> rows;
}

class ProtectionPage {
  ProtectionPage(Map data, this.offset)
    : mask = data['mask'] as bool,
      more = data['more'] as bool,
      limit = data['limit'] as int,
      missing = data['missing'] as int,
      rows = (data['rows'] as List).cast<Map>().map(MediaEntry.new).toList() {
    if (data['offset'] != offset ||
        limit <= 0 ||
        offset < 0 ||
        offset % limit != 0 ||
        missing < 0 ||
        rows.length > limit ||
        (more && rows.length != limit) ||
        rows.any(
          (e) =>
              e.id == null ||
              !(e.favorite ||
                  e.receipt.locked ||
                  e.decision == 'save' ||
                  e.decision == 'ambiguous'),
        ) ||
        rows.map((e) => (e.volume, e.id)).toSet().length != rows.length) {
      throw const FormatException();
    }
  }

  final int offset, limit, missing;
  final bool mask, more;
  final List<MediaEntry> rows;
}

class SelectionPage {
  SelectionPage(Map data)
    : revision = data['revision'] as String,
      count = data['count'] as int,
      bytes = data['bytes'] as int,
      unknown = data['unknown'] as int,
      offset = data['offset'] as int,
      limit = data['limit'] as int,
      rows = (data['rows'] as List).cast<Map>().map(MediaEntry.new).toList() {
    if (revision.isEmpty ||
        count < 0 ||
        bytes < 0 ||
        unknown < 0 ||
        unknown > count ||
        limit <= 0 ||
        offset < 0 ||
        offset % limit != 0 ||
        (offset > 0 && offset >= count) ||
        rows.length != (count - offset).clamp(0, limit) ||
        rows.any((row) => row.id == null || row.decision != 'select') ||
        rows.map((row) => (row.volume, row.id)).toSet().length != rows.length) {
      throw const FormatException();
    }
  }
  final String revision;
  final int count, bytes, unknown, offset, limit;
  final List<MediaEntry> rows;
}

class SimilarSummary {
  SimilarSummary(Map data)
    : pairs = data['pairs'] as int,
      total = data['total'] as int,
      failed = data['failed'] as int,
      skipped = data['skipped'] as int {
    if (total < 0 ||
        pairs < 0 ||
        failed < 0 ||
        skipped < 0 ||
        failed + skipped > total ||
        (pairs > 0 && pairs >= total - failed - skipped))
      throw const FormatException();
  }
  final int pairs, total, failed, skipped;
}

class SimilarPhoto {
  SimilarPhoto(Map data)
    : entry = MediaEntry(data),
      preview = data['preview'] as Uint8List?,
      width = data['width'] as int?,
      height = data['height'] as int? {
    if (entry.video || entry.id == null) throw const FormatException();
  }
  final MediaEntry entry;
  final Uint8List? preview;
  final int? width, height;
}

class SimilarPair {
  SimilarPair(Map data)
    : distance = data['distance'] as int,
      photos = (data['rows'] as List)
          .cast<Map>()
          .map(SimilarPhoto.new)
          .toList() {
    if (distance < 0 ||
        distance > 10 ||
        photos.length != 2 ||
        photos.map((p) => (p.entry.volume, p.entry.id)).toSet().length != 2)
      throw const FormatException();
  }
  final int distance;
  final List<SimilarPhoto> photos;
}

class InventoryPage {
  InventoryPage(Map data)
    : session = data['session'] as String,
      finished = DateTime.fromMillisecondsSinceEpoch(data['finished'] as int),
      partial = data['partial'] as bool,
      images = data['images'] as int,
      videos = data['videos'] as int,
      bytes = data['bytes'] as int,
      unknown = data['unknown'] as int,
      photos = data['photos'] == null
          ? null
          : PhotoCounts(data['photos'] as Map, data['images'] as int),
      similar = data['similar'] == null
          ? null
          : SimilarSummary(data['similar'] as Map),
      duplicates = data['duplicates'] == null
          ? null
          : DuplicateSummary(data['duplicates'] as Map),
      offset = data['offset'] as int,
      limit = data['limit'] as int,
      rows = (data['rows'] as List).cast<Map>().map(MediaEntry.new).toList() {
    if ((similar?.total ?? 0) > images) throw const FormatException();
    final summary = duplicates;
    if (summary != null &&
        (summary.files + summary.failed + summary.skipped > total ||
            summary.bytes > bytes))
      throw const FormatException();
    if (session.isEmpty ||
        images < 0 ||
        videos < 0 ||
        bytes < 0 ||
        unknown < 0 ||
        unknown > total ||
        limit <= 0 ||
        offset < 0 ||
        offset % limit != 0 ||
        (offset > 0 && offset >= total) ||
        rows.length != (total - offset).clamp(0, limit)) {
      throw const FormatException();
    }
  }

  final String session;
  final DateTime finished;
  final DuplicateSummary? duplicates;
  final SimilarSummary? similar;
  final PhotoCounts? photos;
  final bool partial;
  final int images, videos, bytes, unknown, offset, limit;
  final List<MediaEntry> rows;
  int get total => images + videos;
}

class ScanProgress {
  ScanProgress(Map data)
    : session = data['session'] as String,
      processed = data['processed'] as int,
      reused = data['reused'] as int? ?? 0,
      stage = data['stage'] as String?,
      pauseReason = data['pauseReason'] as String?,
      masked = data['mask'] == true,
      item = data['mask'] == false ? data['item'] as String? : null,
      skipped =
          data[switch (data['stage']) {
                'duplicates' => 'hashSkipped',
                'similar' => 'visualSkipped',
                'receipts' => 'ocrSkipped',
                _ => 'skipped',
              }]
              as int?,
      visualFailed = data['visualFailed'] as int? ?? 0,
      ocrTotal = data['ocrTotal'] as int?,
      ocrChecked = data['ocrChecked'] as int?,
      visualTotal = data['visualTotal'] as int?,
      visualChecked = data['visualChecked'] as int?,
      visualPairs = data['visualPairs'] as int?,
      visualSkipped = data['visualSkipped'] as int? ?? 0,
      hashChecked = data['hashChecked'] as int?,
      hashTotal = data['hashTotal'] as int?,
      hashFailed = data['hashFailed'] as int? ?? 0,
      ready = data['ready'] as bool {
    if ((skipped ?? 0) < 0 ||
        (skipped ?? 0) > processed ||
        visualFailed < 0 ||
        visualFailed > (visualChecked ?? 0))
      throw const FormatException();
    if ((ocrTotal == null) != (ocrChecked == null) ||
        (ocrTotal != null &&
            (ocrTotal! > processed ||
                ocrChecked! < 0 ||
                ocrChecked! > ocrTotal! ||
                (ready && ocrChecked != ocrTotal)))) {
      throw const FormatException();
    }
    if ((visualTotal == null) != (visualChecked == null) ||
        (visualTotal != null &&
            (visualTotal! > processed ||
                visualChecked! < 0 ||
                visualChecked! > visualTotal! ||
                (ready && visualChecked != visualTotal))))
      throw const FormatException();
    final total = hashTotal;
    final checked = hashChecked;
    if ((total == null) != (checked == null) ||
        hashFailed < 0 ||
        hashFailed > (checked ?? 0) ||
        (total != null &&
            checked != null &&
            (checked < 0 ||
                checked > total ||
                total > processed ||
                (ready && checked != total))))
      throw const FormatException();
    if (session.isEmpty || processed < 0 || reused < 0 || reused > processed) {
      throw const FormatException();
    }
  }
  final String session;
  final int processed, reused, hashFailed, visualSkipped;
  final int? ocrTotal,
      ocrChecked,
      hashChecked,
      hashTotal,
      visualTotal,
      visualChecked,
      visualPairs;
  final String? stage, item, pauseReason;
  final bool ready, masked;
  final int? skipped;
  final int visualFailed;
  (int, int, String)? get counts => switch (stage) {
    'duplicates' when hashTotal != null => (
      hashChecked!,
      hashTotal!,
      'kandidat duplikat',
    ),
    'similar' when visualTotal != null => (
      visualChecked!,
      visualTotal!,
      'gambar',
    ),
    'receipts' when ocrTotal != null => (ocrChecked!, ocrTotal!, 'gambar'),
    _ => null,
  };
  String get title => switch (stage) {
    'duplicates' => 'Memeriksa duplikat',
    'similar' => 'Memeriksa foto mirip',
    'receipts' => 'Memeriksa bukti transfer di perangkat',
    'matching' => 'Menyusun pasangan foto',
    'video' => 'Memeriksa video',
    'image' => 'Memeriksa gambar',
    'verify' => 'Memeriksa hasil pindai…',
    _ => 'Menyiapkan pemindaian',
  };
}

enum ScanAction { pause, cancel }

class MediaInventory extends ChangeNotifier {
  MediaInventory({
    this.onHome,
    AndroidAppService appService = const AndroidAppService(),
    Duration backgroundPollInterval = const Duration(milliseconds: 700),
  }) : _appService = appService,
       _backgroundPollInterval = backgroundPollInterval;

  static const _channel = MethodChannel('com.mycleaningmemories/inventory');
  final VoidCallback? onHome;
  final AndroidAppService _appService;
  final Duration _backgroundPollInterval;
  MediaAccess _access = MediaAccess.unknown;
  int _revision = 0;
  final _decisions = <(String, int), String>{};
  final _receipts = <(String, int), ReceiptStatus>{};
  void _clearReview() {
    _selectedSession = null;
    _decisions.clear();
    _receipts.clear();
  }

  ReceiptStatus receiptFor(MediaEntry entry) =>
      _receipts[(entry.volume, entry.id)] ?? entry.receipt;

  InventoryPage? page;
  bool _masked = false;
  bool get masked => _masked;
  bool savingMask = false;
  int selected = 0;
  String? _selectedSession;
  int selectedFor(String session) => _selectedSession == session ? selected : 0;
  TrashReport? report;
  bool submitting = false;
  bool _disposed = false;

  Future<TrashReport> confirmTrash(
    String session,
    String revision,
    String plan,
  ) async {
    if (!_canRequestReview(session) || plan.isEmpty)
      throw const FormatException();
    submitting = true;
    try {
      final data = await _channel.invokeMapMethod<String, Object?>(
        'confirmTrash',
        {'session': session, 'revision': revision, 'plan': plan},
      );
      if (data == null) throw const FormatException();
      final next = TrashReport(data);
      if (!_disposed) {
        report = next;
        if (next.verified > 0 || next.unknown > 0) {
          page = null;
          selected = 0;
          _clearReview();
        }
      }
      return next;
    } on PlatformException catch (e) {
      if (!_disposed && e.code == 'access_changed')
        setAccess(MediaAccess.unknown);
      rethrow;
    } finally {
      submitting = false;
      if (!_disposed) {
        if (allowed && page == null && !loading && !running) {
          await _run((revision) async {
            await _recover(revision);
            if (revision == _revision) await _readPage(revision);
          });
        } else {
          notifyListeners();
        }
      }
    }
  }

  Future<TrashReport> reportPage(String operation, int offset) async {
    final data = await _channel.invokeMapMethod<String, Object?>(
      'getCleanupResult',
      {'operation': operation, 'offset': offset},
    );
    if (data == null ||
        data['operation'] != operation ||
        data['offset'] != offset)
      throw const FormatException();
    return TrashReport(data);
  }

  Future<Map<String, Object?>> _sessionRequest(
    String method,
    String session,
    Map<String, Object?> args,
  ) async {
    final revision = _revision;
    if (!_canRequestReview(session)) throw const FormatException();
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(method, {
        'session': session,
        ...args,
      });
      if (revision != _revision ||
          result == null ||
          result['session'] != session ||
          !canReviewSession(session)) {
        throw const FormatException();
      }
      return result;
    } on PlatformException catch (e) {
      if (e.code == 'access_changed' && revision == _revision) {
        page = null;
        _clearReview();
        selected = 0;
        error = 'Akses media berubah. Periksa izin di Beranda.';
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<ProtectionPage> readProtections(String session, int offset) async {
    final data = await _sessionRequest('readProtections', session, {
      'offset': offset,
    });
    return ProtectionPage(data, offset);
  }

  Future<void> setProtectionMask(String session, bool mask) async {
    if (!allowed || busy || savingMask || page?.session != session)
      throw const FormatException();
    savingMask = true;
    notifyListeners();
    try {
      if (await _channel.invokeMethod<bool>('setProtectionMask', {
            'session': session,
            'mask': mask,
          }) !=
          true)
        throw const FormatException();
      _masked = mask;
    } finally {
      savingMask = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> clearMediaIndex() async {
    if (busy || _disposed) throw const FormatException();
    final revision = ++_revision;
    loading = true;
    notifyListeners();
    try {
      if (await _channel.invokeMethod<bool>('clearMediaIndex') != true) {
        throw const FormatException();
      }
      if (revision != _revision) return;
      _clearReview();
      page = null;
      selected = 0;
      progress = null;
      pendingAction = null;
      error = null;
      notice =
          'Indeks media dihapus. Pindai ulang untuk melihat hasil terbaru.';
    } finally {
      if (revision == _revision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<SelectionPage> readSelection(
    String session, {
    int offset = 0,
    String? revision,
    MediaEntry? remove,
  }) async {
    final result = await _sessionRequest(
      remove == null ? 'readSelection' : 'removeSelection',
      session,
      {
        'offset': offset,
        'revision': revision,
        if (remove != null) ...{'volume': remove.volume, 'id': remove.id},
      },
    );
    final next = SelectionPage(result);
    if (remove == null && revision != null && next.revision != revision)
      throw const FormatException();
    if (remove != null) _decisions[(remove.volume, remove.id!)] = 'none';
    selected = next.count;
    _selectedSession = session;
    notifyListeners();
    return next;
  }

  Future<Map<String, Object?>> prepareCleanup(
    String session,
    SelectionPage list,
  ) async {
    final result = await _sessionRequest('prepareCleanup', session, {
      'revision': list.revision,
    });
    if (result['revision'] != list.revision ||
        result['count'] != list.count ||
        result['bytes'] != list.bytes ||
        result['unknown'] != list.unknown ||
        ((result['reason'] == null) &&
            (list.count == 0 ||
                list.unknown != 0 ||
                result['plan'] is! String ||
                (result['plan'] as String).isEmpty))) {
      throw const FormatException();
    }
    return result;
  }

  String decisionFor(MediaEntry entry) =>
      _decisions[(entry.volume, entry.id)] ?? entry.decision;

  Future<Map<String, Object?>> review(
    String session,
    MediaEntry entry, {
    String? action,
  }) async {
    final revision = _revision;
    if (!_canRequestReview(session) || entry.id == null) {
      throw const FormatException();
    }
    if (action != null && decisionFor(entry) == 'ambiguous') {
      throw const FormatException();
    }
    final receiptAction = action == 'checkReceipt' || action == 'unlockReceipt';
    if (receiptAction && entry.video) throw const FormatException();
    final result = await _channel.invokeMapMethod<String, Object?>(
      action == null ? 'getPreview' : 'setDecision',
      {
        'session': session,
        'volume': entry.volume,
        'id': entry.id,
        if (action != null) ...{
          'action': action,
          'expected': decisionFor(entry),
        },
      },
    );
    if (revision != _revision ||
        !canReviewSession(session) ||
        result == null ||
        result['session'] != session ||
        result['id'] != entry.id ||
        result['volume'] != entry.volume ||
        result['video'] != entry.video ||
        !const {
          'none',
          'save',
          'select',
          'skip',
          'ambiguous',
        }.contains(result['decision']) ||
        (action != null &&
            !receiptAction &&
            result['decision'] != (action == 'clear' ? 'none' : action))) {
      throw const FormatException();
    }
    final status = ReceiptStatus(result);
    if (receiptAction &&
        (status.state == null ||
            action == 'unlockReceipt' && (!status.flagged || status.locked) ||
            result['decision'] == 'select' && decisionFor(entry) != 'select')) {
      throw const FormatException();
    }
    if (status.locked) result['block'] = 'receipt_locked';
    if (result['receipts'] case final Map counts
        when page?.session == session) {
      page!.photos?.receipts = ReceiptCounts(counts, page!.images);
    }
    if (result['selected'] case final int count) {
      selected = count;
      _selectedSession = session;
    }
    final decision = result['decision'] as String;
    final old = receiptFor(entry);
    if (receiptAction ||
        old.state != status.state ||
        old.locked != status.locked ||
        decisionFor(entry) != decision) {
      _receipts[(entry.volume, entry.id!)] = status;
      _decisions[(entry.volume, entry.id!)] = decision;
      notifyListeners();
    }
    return result;
  }

  ScanProgress? progress;
  String? error;
  String? notice;
  ScanAction? pendingAction;
  bool loading = false;
  bool running = false;
  bool publishing = false;
  bool backgroundServiceActive = false;

  bool get allowed =>
      _access == MediaAccess.full || _access == MediaAccess.partial;
  bool get busy => loading || running || submitting;
  bool get stageReviewAvailable =>
      allowed &&
      _access == MediaAccess.full &&
      (progress?.visualPairs ?? -1) >= 0 &&
      progress?.ocrTotal != null;
  bool canReviewSession(String session) =>
      allowed &&
      (page?.session == session ||
          (stageReviewAvailable && progress?.session == session));
  bool _canRequestReview(String session) =>
      canReviewSession(session) &&
      !loading &&
      !submitting &&
      (!running || (stageReviewAvailable && progress?.session == session));
  bool get paused => progress != null && !running;
  bool get canStop =>
      !publishing && pendingAction == null && (running || (paused && !loading));

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }

  void setAccess(MediaAccess value) {
    if (_access == value) return;
    _revision++;
    _access = value;
    selected = 0;
    _clearReview();
    page = null;
    error = null;
    notice = null;
    progress = null;
    pendingAction = null;
    backgroundServiceActive = loading = running = publishing = false;
    if (allowed && !submitting) {
      _run(_restore);
    } else {
      notifyListeners();
    }
  }

  Future<void> _recover(int revision) async {
    final state = await _channel.invokeMapMethod<String, Object?>(
      'getScanState',
    );
    if (revision != _revision) return;
    if (state?['cleanup'] case final Map data) report = TrashReport(data);
    final scan = state?.containsKey('progress') == true
        ? state!['progress'] as Map?
        : state;
    if (scan?['state'] == 'cancelled') {
      progress = null;
      notice = 'Pemindaian dibatalkan. File asli tetap utuh.';
      return;
    }
    progress = scan == null ? null : ScanProgress(scan);
  }

  Future<void> _readPage(
    int revision, {
    String? session,
    int offset = 0,
    int? expected,
  }) async {
    final data = await _channel.invokeMapMethod<String, Object?>('readPage', {
      'session': session,
      'offset': offset,
    });
    if (revision != _revision) return;
    final next = data == null ? null : InventoryPage(data);
    if ((session != null && session != next?.session) ||
        (next != null &&
            (next.offset != offset ||
                next.partial != (_access == MediaAccess.partial) ||
                (expected != null && next.total != expected)))) {
      page = null;
      throw const FormatException();
    }
    if (next?.session != page?.session) _clearReview();
    selected = data?['selected'] as int? ?? 0;
    _selectedSession = next?.session;
    if (!savingMask && data?['mask'] is bool) _masked = data!['mask'] as bool;
    page = next;
    if (page == null && report != null && notice == null) {
      notice = 'Pindai ulang untuk melihat isi penyimpanan terbaru.';
    }
  }

  Future<PhotoPage> readPhotos(
    String session,
    PhotoCategory category,
    PhotoSource source,
    PhotoDate date, {
    required int offset,
    int? start,
    int? end,
  }) async {
    final revision = _revision;
    if (!allowed ||
        page?.session != session ||
        offset < 0 ||
        (date == PhotoDate.range
            ? start == null || end == null || start >= end
            : start != null || end != null)) {
      throw const FormatException();
    }
    final args = {
      'session': session,
      'category': category.name,
      'source': source.name,
      'date': date.name,
      'start': start,
      'end': end,
      'offset': offset,
    };
    final data = await _channel.invokeMapMethod<String, Object?>(
      'readPhotos',
      args,
    );
    if (revision != _revision ||
        !allowed ||
        page?.session != session ||
        data == null ||
        args.entries.any((arg) => data[arg.key] != arg.value))
      throw const FormatException();
    final result = PhotoPage(data);
    if (result.count > page!.images ||
        result.rows.any(
          (row) =>
              (source != PhotoSource.all && row.source != source) ||
              (category == PhotoCategory.screenshots && row.shotHint == null) ||
              (date == PhotoDate.unknown && row.stamp != null) ||
              (date == PhotoDate.range &&
                  (row.stamp == null ||
                      row.stamp! < start! ||
                      row.stamp! >= end!)),
        )) {
      throw const FormatException();
    }
    return result;
  }

  Future<SimilarPair> readSimilar(String session, int pair) async {
    final revision = _revision;
    if (!allowed ||
        !canReviewSession(session) ||
        pair < 0 ||
        pair >=
            (page?.session == session
                ? page?.similar?.pairs ?? 0
                : progress?.visualPairs ?? 0)) {
      throw const FormatException();
    }
    final result = await _channel.invokeMapMethod<String, Object?>(
      'readSimilar',
      {'session': session, 'pair': pair},
    );
    if (revision != _revision ||
        !canReviewSession(session) ||
        result == null ||
        result['session'] != session ||
        result['pair'] != pair)
      throw const FormatException();
    return SimilarPair(result);
  }

  Future<DuplicateGroup> readDuplicates(
    String session,
    int group,
    int offset,
  ) async {
    final revision = _revision;
    final count = page?.duplicates?.groups ?? 0;
    if (!allowed ||
        page?.session != session ||
        group < 0 ||
        group >= count ||
        offset < 0) {
      throw const FormatException();
    }
    final data = await _channel.invokeMapMethod<String, Object?>(
      'readDuplicates',
      {'session': session, 'group': group, 'offset': offset},
    );
    if (revision != _revision ||
        data == null ||
        data['session'] != session ||
        data['group'] != group ||
        data['offset'] != offset)
      throw const FormatException();
    return DuplicateGroup(data);
  }

  Future<void> turnPage(int offset) => _run(
    (revision) => _readPage(revision, session: page?.session, offset: offset),
  );

  void pause() {
    if (!running || !canStop) return;
    error = null;
    pendingAction = ScanAction.pause;
    _sendPendingControl();
    notifyListeners();
  }

  void cancel() {
    if (!canStop) return;
    error = null;
    pendingAction = ScanAction.cancel;
    if (running) {
      _sendPendingControl();
      notifyListeners();
    } else {
      _run(_stop);
    }
  }

  Future<void> _stop(int revision) async {
    final current = progress!;
    final args = {'session': current.session};
    if (pendingAction == ScanAction.cancel) {
      final ok = await _channel.invokeMethod<bool>('cancelScan', args);
      if (revision != _revision) return;
      if (ok != true) throw const FormatException();
      progress = null;
      notice = 'Pemindaian dibatalkan. File asli tetap utuh.';
    } else {
      final saved = await _channel.invokeMapMethod<String, Object?>(
        'pauseScan',
        args,
      );
      if (revision != _revision) return;
      if (saved == null || saved['session'] != current.session)
        throw const FormatException();
      progress = ScanProgress(saved);
      notice = null;
    }
  }

  bool _sentControl = false;

  void _sendPendingControl() {
    final current = progress;
    final action = pendingAction;
    if (!backgroundServiceActive ||
        current == null ||
        action == null ||
        _sentControl)
      return;
    _sentControl = true;
    unawaited(_controlBackground(action.name, current.session, _revision));
  }

  Future<void> _controlBackground(
    String action,
    String session,
    int revision,
  ) async {
    try {
      if (await _appService.controlBackgroundScan(
        action: action,
        source: 'media',
        session: session,
      ))
        return;
    } on Exception {
      // Leave the running session attached so the user can retry.
    }
    if (revision != _revision || !backgroundServiceActive) return;
    _sentControl = false;
    pendingAction = null;
    error = 'Kontrol pemindaian belum diterima. Coba lagi.';
    notifyListeners();
  }

  Future<void> openBackgroundScan() => _run(_restore);

  Future<void> _restore(int revision) async {
    final service = await _appService.getBackgroundScanState();
    if (revision != _revision) return;
    if (service?['active'] == true && service?['source'] == 'media') {
      await _watchBackground(revision, service);
      return;
    }
    await _recover(revision);
    if (revision == _revision) await _readPage(revision);
  }

  Future<void> _watchBackground(
    int revision,
    Map<String, Object?>? service,
  ) async {
    while (revision == _revision) {
      if (service?['active'] != true || service?['source'] != 'media') {
        backgroundServiceActive = false;
        await _recover(revision);
        if (revision != _revision) return;
        await _readPage(revision);
        if (revision != _revision || service?['source'] != 'media') return;
        if (service?['outcome'] == 'cancelled' && progress == null) {
          error = null;
          notice = 'Pemindaian dibatalkan. File asli tetap utuh.';
        } else if (service?['outcome'] == 'interrupted') {
          error = 'Pemindaian terhenti. Periksa izin dan penyimpanan.';
        } else if (service?['outcome'] == 'complete' &&
            page?.session == service?['session']) {
          error = null;
          notice = 'Pemindaian selesai.';
        }
        return;
      }
      running = backgroundServiceActive = true;
      if (service?['progress'] case final Map data) {
        final next = ScanProgress({
          ...data,
          'mask': service?['mask'],
          'item': service?['item'],
        });
        if (next.session != service?['session']) throw const FormatException();
        progress = next;
        publishing = next.ready;
        if (data['restarted'] == true) {
          notice =
              'Isi penyimpanan berubah. Volume yang berubah diperiksa ulang.';
        }
      }
      final pending = service?['pending'];
      if (pending == 'pause' || pending == 'cancel') {
        pendingAction = pending == 'pause'
            ? ScanAction.pause
            : ScanAction.cancel;
        _sentControl = true;
      } else if (!publishing) {
        _sendPendingControl();
      }
      notifyListeners();
      await Future<void>.delayed(_backgroundPollInterval);
      if (revision != _revision) return;
      service = await _appService.getBackgroundScanState();
    }
  }

  Future<void> scan({bool backgroundAllowed = false}) => _run((revision) async {
    final started =
        backgroundAllowed &&
        await _appService.startBackgroundScan(
          source: 'media',
          session: progress?.session,
        );
    if (revision != _revision) return;
    final service = await _appService.getBackgroundScanState();
    if (revision != _revision) return;
    if (service?['active'] == true && service?['source'] != 'media') {
      error = 'Jeda pemindaian dokumen terlebih dahulu.';
      return;
    }
    if (started || service?['active'] == true) {
      await _watchBackground(revision, service);
      return;
    }
    notice = backgroundAllowed
        ? 'Pemindaian berjalan selama Lega terbuka.'
        : 'Izin notifikasi tidak diberikan. Pemindaian berjalan selama Lega terbuka.';
    notifyListeners();
    final lastUpdate = Stopwatch();
    var resume = progress != null;
    while (revision == _revision) {
      final previous = progress;
      final batch = await _channel.invokeMapMethod<String, Object?>(
        'readBatch',
        {'session': previous?.session, 'resume': resume},
      );
      if (revision != _revision) return;
      if (batch == null) throw const FormatException();
      final next = ScanProgress(batch);
      final reset = resume && batch['restarted'] == true;
      if (previous != null &&
          (previous.session != next.session ||
              (!reset && previous.processed > next.processed))) {
        throw const FormatException();
      }
      if (reset)
        notice =
            'Isi penyimpanan berubah. Volume yang berubah diperiksa ulang.';
      resume = false;
      progress = next;
      if (pendingAction != null) {
        await _stop(revision);
        return;
      }
      if (next.ready) {
        publishing = true;
        notifyListeners();
        final ok = await _channel.invokeMethod<bool>('publishScan', {
          'session': next.session,
        });
        if (revision != _revision) return;
        if (ok != true) throw const FormatException();
        progress = null;
        page = null;
        await _readPage(
          revision,
          session: next.session,
          expected: next.processed,
        );
        if (revision == _revision) notice = 'Pemindaian selesai.';
        return;
      }
      if (previous == null ||
          previous.stage != next.stage ||
          !lastUpdate.isRunning ||
          lastUpdate.elapsedMilliseconds >= 200) {
        notifyListeners();
        lastUpdate
          ..reset()
          ..start();
      }
    }
  }, scanning: true);

  Future<void> _run(
    Future<void> Function(int) work, {
    bool scanning = false,
  }) async {
    if (!allowed || busy) return;
    final revision = ++_revision;
    error = notice = null;
    loading = true;
    _sentControl = false;
    running = scanning;
    notifyListeners();
    try {
      await work(revision);
    } on PlatformException catch (e) {
      if (revision != _revision) return;
      if (e.code == 'access_changed') {
        page = null;
        progress = null;
      } else if (scanning || pendingAction != null) {
        try {
          await _recover(revision);
        } on Exception {
          if (revision == _revision) progress = null;
        }
        if (revision != _revision) return;
      }
      error = switch (e.code) {
        'access_changed' =>
          'Akses media berubah. Periksa izin di Beranda lalu pindai ulang.',
        'volume_unavailable' =>
          'Volume penyimpanan belum tersedia. Sambungkan kembali lalu lanjutkan.',
        'source_changed' =>
          'Isi penyimpanan berubah. Lanjutkan untuk memeriksa ulang volume yang berubah.',
        'storage_full' =>
          'Ruang penyimpanan tidak cukup. Periksa penyimpanan di Pengaturan Android.',
        _ =>
          'Media belum dapat dibaca. Periksa izin dan penyimpanan lalu coba lagi.',
      };
    } on Exception {
      if (revision == _revision) error = 'Hasil belum dapat dibaca. Coba lagi.';
    } on TypeError {
      if (revision == _revision) error = 'Data hasil tidak lengkap. Coba lagi.';
    } finally {
      if (revision == _revision) {
        backgroundServiceActive = loading = running = publishing = false;
        pendingAction = null;
        notifyListeners();
      }
    }
  }
}
