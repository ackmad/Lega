import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/android_app_service.dart';
import '../../core/app_theme.dart';
import '../../core/storage_stats.dart';

class DocumentsCard extends StatelessWidget {
  const DocumentsCard({
    super.key,
    required this.enabled,
    this.settings = false,
  });
  final bool settings;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Material(
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE0F2FE), AppColors.surface],
          ),
        ),
        child: InkWell(
          onTap: !enabled
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const _Documents()),
                ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.folder_rounded,
                        color: AppColors.info,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  settings ? 'Sumber dokumen' : 'Dokumen',
                  style: theme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  settings
                      ? 'Pilih atau lepas akses baca ke file atau folder lokal. Melepas akses juga menghapus indeks dokumen.'
                      : 'File atau folder lokal · Baca saja',
                  style: theme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _types = {
  'all': 'Semua jenis',
  'pdf': 'PDF',
  'office': 'Dokumen kantor',
  'text': 'TXT',
  'archive': 'Arsip',
  'apk': 'APK',
};
const _sizes = {
  'all': 'Semua ukuran',
  'small': 'Di bawah 1 MB',
  'medium': '1 hingga kurang dari 10 MB',
  'large': '10 MB ke atas',
  'unknown': 'Tanpa ukuran',
};
const _ages = {
  'all': 'Semua tanggal perubahan',
  'recent': '30 hari terakhir',
  'older': 'Lebih dari 30 hari lalu',
  'unknown': 'Tanpa tanggal',
};
const _orders = {'size': 'Terbesar dahulu', 'date': 'Terakhir diubah dahulu'};

Future<void> openLocalDocumentFolderPicker(BuildContext context) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => const _Documents(pickFolderOnOpen: true),
    ),
  );
}

class ScanItemLabel extends StatelessWidget {
  const ScanItemLabel({super.key, required this.masked, this.item});
  final bool masked;
  final String? item;
  @override
  Widget build(BuildContext context) {
    if (masked) return const Text('Nama file disamarkan');
    if (item == null || item!.isEmpty) return const SizedBox.shrink();
    return Text(
      'Terakhir diperiksa · $item',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class DocumentScanStatus extends StatefulWidget {
  const DocumentScanStatus({super.key});
  @override
  State<DocumentScanStatus> createState() => _DocumentScanStatusState();
}

class _DocumentScanStatusState extends State<DocumentScanStatus>
    with WidgetsBindingObserver {
  late final StreamSubscription<String> _controls;
  Timer? _timer;
  int _revision = 0;
  bool _visible = false;
  bool _active = false;
  Map? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controls = const AndroidAppService().scanControls.listen((source) {
      if (source == 'documents') _refresh();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else if (state == AppLifecycleState.paused) {
      _revision++;
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controls.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    _timer?.cancel();
    final revision = ++_revision;
    if (!_visible) return;
    Map? status;
    var active = false;
    try {
      final service = await const AndroidAppService().getBackgroundScanState();
      if (!mounted || revision != _revision) return;
      active = service?['active'] == true && service?['source'] == 'documents';
      status = active
          ? (service?['progress'] as Map? ?? service)
          : await _DocumentsState.channel.invokeMapMethod<String, Object?>(
              'scanStatus',
              const {},
            );
    } on Exception {
      // A missing or revoked folder has no usable checkpoint.
    }
    if (!mounted || revision != _revision) return;
    setState(() {
      _active = active;
      _status = status;
    });
    if (active) _timer = Timer(const Duration(milliseconds: 700), _refresh);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final session = status?['session'];
    if (session is! String ||
        session.isEmpty ||
        (!_active && !{'running', 'paused'}.contains(status?['state'])))
      return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _active
                ? 'Pemindaian dokumen berlangsung'
                : 'Pemindaian dokumen dijeda',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (status?['processed'] case final int count)
            Text('$count entri diperiksa'),
          TextButton(
            onPressed: () =>
                openLocalDocumentScan(context, session, resume: !_active),
            child: Text(
              _active ? 'Buka Pemindaian' : 'Lanjutkan pemindaian dokumen',
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> openLocalDocumentScan(
  BuildContext context,
  String session, {
  bool resume = false,
}) async {
  if (session.isEmpty) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _Documents(initialSession: session, resume: resume),
    ),
  );
}

class _Document {
  _Document(Map data)
    : documentKey = data['documentKey'] as int,
      name = data['name'] as String,
      folder = data['folder'] as String,
      kind = data['kind'] as String,
      size = data['size'] as int?,
      modified = data['modified'] as int?,
      sensitive = data['sensitive'] as bool {
    if (documentKey <= 0 ||
        data.containsKey('id') ||
        data.containsKey('decision') ||
        data.containsKey('uri') ||
        kind == 'all' ||
        !_types.containsKey(kind) ||
        (size ?? 0) < 0 ||
        (modified != null && (modified! <= 0 || modified! > 253402300799999))) {
      throw const FormatException();
    }
  }
  final int documentKey;
  final int? size, modified;
  final String name, folder, kind;
  final bool sensitive;
  String get date {
    if (modified == null) return 'Tanggal perubahan tidak diketahui';
    final day = DateTime.fromMillisecondsSinceEpoch(modified!);
    return 'Diubah ${day.day}/${day.month}/${day.year}';
  }

  Widget details(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(name, style: Theme.of(context).textTheme.titleMedium),
      if (folder.isNotEmpty) Text(folder),
      Text(
        '${_types[kind]} · ${size == null ? "Ukuran tidak diketahui" : formatStorageBytes(size!)}',
      ),
      Text(date),
      if (sensitive)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Nama file mengisyaratkan dokumen pribadi atau akademik.',
            style: TextStyle(
              color: AppColors.textOnPastel,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
    ],
  );
}

class _Page {
  _Page(Map data, int expected)
    : session = data['session'] as String,
      masked = data['mask'] == true,
      item = data['mask'] == false ? data['item'] as String? : null,
      source = data['mask'] == true
          ? 'Sumber disamarkan'
          : data['source'] as String,
      tree = data['tree'] as bool,
      ready = data['ready'] as bool,
      state =
          data['state'] as String? ??
          (data['ready'] == true ? 'complete' : 'running'),
      processed = data['processed'] as int,
      skipped = data['skipped'] as int,
      offset = data['offset'] as int? ?? 0,
      count = data['count'] as int? ?? 0,
      rows = (data['rows'] as List? ?? [])
          .cast<Map>()
          .map(_Document.new)
          .toList() {
    if (session.isEmpty ||
        source.isEmpty ||
        !const {'running', 'paused', 'complete', 'cancelled'}.contains(state) ||
        skipped < 0 ||
        processed < skipped ||
        count < 0 ||
        (ready &&
            (data['count'] == null ||
                data['rows'] == null ||
                offset != expected ||
                (offset > 0 && offset >= count) ||
                rows.length != (count - offset).clamp(0, 40))) ||
        rows.map((e) => e.documentKey).toSet().length != rows.length)
      throw const FormatException();
  }
  final String session, source;
  final bool masked;
  final String? item;
  final bool tree, ready;
  final String state;
  final int processed, skipped, offset, count;
  final List<_Document> rows;
}

class _Documents extends StatefulWidget {
  const _Documents({
    this.pickFolderOnOpen = false,
    this.initialSession,
    this.resume = false,
  });
  final bool resume;
  final bool pickFolderOnOpen;
  final String? initialSession;

  @override
  State<_Documents> createState() => _DocumentsState();
}

class _DocumentsState extends State<_Documents> with WidgetsBindingObserver {
  static const channel = MethodChannel('com.mycleaningmemories/documents');
  final appService = const AndroidAppService();
  final filters = {'kind': 'all', 'size': 'all', 'age': 'all', 'sort': 'size'};
  final since = DateTime.now()
      .subtract(const Duration(days: 30))
      .millisecondsSinceEpoch;
  _Page? page;
  String? message;
  bool busy = false,
      picking = false,
      background = false,
      backgroundServiceActive = false,
      requestingNotificationPermission = false,
      unavailable = false;
  late final StreamSubscription<String> _controls;
  String? pending;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controls = appService.scanControls.listen((source) {
      if (source == 'documents' && !busy && !background) _load();
    });
    if (widget.pickFolderOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(method: 'pick', tree: true);
      });
    } else {
      _load(requestedSession: widget.initialSession, resume: widget.resume);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controls.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      background = true;
      if (picking || requestingNotificationPermission) {
        setState(() => page = null);
      } else {
        revision++;
        setState(() {
          page = null;
          busy = false;
        });
      }
    }
    if (state == AppLifecycleState.resumed &&
        !background &&
        !busy &&
        page?.ready == false) {
      _load(requestedSession: page?.session);
    }
    if (state == AppLifecycleState.resumed && background) {
      background = false;
      if (!picking && !busy) _load(requestedSession: widget.initialSession);
    }
  }

  void _error(Object error) {
    final code = error is PlatformException ? error.code : null;
    message = switch (code) {
      'not_local' =>
        'Sumber tidak dapat dipastikan lokal. Pilih penyimpanan internal atau kartu SD dari pemilih Android.',
      'restricted' =>
        'Pilih subfolder biasa. Akar penyimpanan, folder Download utama, Android/data dan Android/obb tidak tersedia.',
      'revoked' =>
        'Akses baca sudah tidak tersedia. Pilih ulang file atau folder.',
      'no_grant' =>
        'Android tidak memberi izin untuk mengingat sumber ini. Pilih sumber lokal lain.',
      'unsupported' =>
        'Format tidak didukung. Pilih PDF, dokumen kantor, TXT, arsip atau APK.',
      'changed' =>
        'Dokumen berubah atau tidak ditemukan. Pilih ulang sumbernya.',
      'storage_full' =>
        'Ruang untuk indeks tidak cukup. Kosongkan ruang lalu coba lagi.',
      'paused' => 'Pemindaian dijeda. Buka kembali sumber untuk melanjutkan.',
      _ => 'Dokumen belum bisa dibaca. Periksa penyimpanan dan coba lagi.',
    };
    if (!picking || code == 'revoked' || page == null) {
      page = null;
      unavailable = true;
    }
  }

  Future<void> _load({
    String method = 'page',
    bool tree = false,
    int offset = 0,
    String? requestedSession,
    bool resume = false,
  }) async {
    if (busy || background) return;
    final request = ++revision;
    final current = page?.session ?? requestedSession;
    final lastUpdate = Stopwatch();
    var backgroundAttempted = false;
    setState(() {
      busy = true;
      picking = method == 'pick';
      pending = null;
      backgroundServiceActive = false;
      message = null;
    });
    try {
      var command = method;
      var session = current;
      while (mounted && request == revision) {
        if (command == 'batch' && !backgroundAttempted && session != null) {
          backgroundAttempted = true;
          final service = await appService.getBackgroundScanState();
          if (!mounted || request != revision) return;
          if (service?['active'] == true) {
            if (service?['source'] == 'documents' &&
                service?['session'] == session) {
              await _watchBackground(session, request);
            } else {
              message = 'Jeda pemindaian lain terlebih dahulu.';
            }
            return;
          }
          final started = await _startBackgroundScan(session, request);
          if (!mounted || request != revision || background) return;
          if (started) {
            await _watchBackground(session, request);
            return;
          }
          setState(() {});
        }
        final data = await channel.invokeMapMethod<String, Object?>(command, {
          if (command == 'pick') 'tree': tree,
          if (session != null) 'session': session,
          if (command == 'page') ...{
            ...filters,
            'offset': offset,
            'since': since,
          },
        });
        if (!mounted || request != revision) return;
        if (data == null) {
          if (command == 'pick') {
            message = 'Pemilihan dibatalkan.';
            if (current != null && page == null) {
              command = 'page';
              picking = false;
              continue;
            }
          } else if (command == 'page' && current == null) {
            page = null;
            unavailable = false;
          } else {
            throw const FormatException();
          }
          return;
        }
        final next = _Page(data, offset);
        if (command != 'pick' && session != null && session != next.session)
          throw const FormatException();
        if (command == 'pick') {
          filters.updateAll((key, value) => key == 'sort' ? 'size' : 'all');
          picking = false;
        }
        unavailable = false;
        session = next.session;
        page = next;
        if (command != 'batch' ||
            !lastUpdate.isRunning ||
            lastUpdate.elapsedMilliseconds >= 200) {
          setState(() {});
          lastUpdate
            ..reset()
            ..start();
        }
        if (next.state == 'cancelled')
          message = 'Pemindaian dibatalkan. File asli tetap utuh.';
        if (next.ready) message = null;
        if (next.ready || background || next.state == 'cancelled') return;
        if (command == 'page') {
          final service = await appService.getBackgroundScanState();
          if (!mounted || request != revision) return;
          if (service?['active'] == true &&
              service?['source'] == 'documents' &&
              service?['session'] == session) {
            backgroundServiceActive = true;
            await _watchBackground(session, request);
            return;
          }
          if (!resume) return;
        }
        command = 'batch';
      }
    } catch (e) {
      if (mounted && request == revision) _error(e);
    } finally {
      if (mounted && request == revision)
        setState(() {
          busy = false;
          pending = null;
          backgroundServiceActive = false;
          picking = false;
        });
    }
  }

  Future<bool> _startBackgroundScan(String session, int request) async {
    requestingNotificationPermission = true;
    var permitted = false;
    try {
      permitted = await appService.requestScanNotificationAccess();
    } on Exception {
      permitted = false;
    } finally {
      requestingNotificationPermission = false;
    }
    if (!mounted || request != revision || background) return false;
    if (!permitted) {
      message =
          'Izin notifikasi tidak diberikan. Pemindaian berjalan selama Lega terbuka.';
      return false;
    }
    try {
      final started = await appService.startBackgroundScan(
        source: 'documents',
        session: session,
      );
      if (!mounted || request != revision) return false;
      backgroundServiceActive = started;
      if (!started) {
        message = 'Pemindaian berjalan selama Lega terbuka.';
      }
      return started;
    } on Exception {
      message = 'Pemindaian berjalan selama Lega terbuka.';
      return false;
    }
  }

  Future<void> _watchBackground(String session, int request) async {
    while (mounted && request == revision) {
      final service = await appService.getBackgroundScanState();
      if (!mounted || request != revision) return;
      final active =
          service?['active'] == true &&
          service?['source'] == 'documents' &&
          service?['session'] == session;
      backgroundServiceActive = active;
      if (!active) {
        await _reloadDocumentPage(session, request);
        return;
      }
      setState(() {
        if (service?['pending'] case final String action) pending = action;
        if (service?['progress'] case final Map data) {
          if (data['session'] != session) throw const FormatException();
          if (data['ready'] != true)
            page = _Page({
              ...data,
              'source': 'Dokumen lokal',
              'mask': service?['mask'],
              'item': service?['item'],
            }, 0);
        }
      });
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
  }

  Future<void> _reloadDocumentPage(String session, int request) async {
    final data = await channel.invokeMapMethod<String, Object?>('page', {
      'session': session,
      ...filters,
      'offset': 0,
      'since': since,
    });
    if (!mounted || request != revision) return;
    if (data == null || data['session'] != session)
      throw const FormatException();
    setState(() => page = _Page(data, 0));
    message = null;
    if (page?.state == 'paused') {
      message = 'Pemindaian dijeda. Progres tersimpan untuk dilanjutkan.';
    } else if (page?.state == 'cancelled') {
      message = 'Pemindaian dibatalkan. File asli tetap utuh.';
    }
  }

  Future<void> _control(String action) async {
    final session = page?.session;
    if (session == null || pending != null || requestingNotificationPermission)
      return;
    final service = backgroundServiceActive;
    final request = service ? revision : ++revision;
    setState(() {
      busy = true;
      pending = action;
      message = null;
    });
    try {
      final accepted = service
          ? await appService.controlBackgroundScan(
              action: action,
              source: 'documents',
              session: session,
            )
          : await channel.invokeMethod<bool>('${action}Scan', {
              'session': session,
            });
      if (accepted != true) throw const FormatException();
      if (!service) await _reloadDocumentPage(session, request);
    } on Exception {
      if (!mounted || request != revision) return;
      if (!service) {
        try {
          await _reloadDocumentPage(session, request);
        } on Exception catch (e) {
          if (mounted && request == revision) _error(e);
        }
      }
      if (mounted && request == revision)
        setState(() {
          pending = null;
          if (page != null && !page!.ready)
            message = 'Kontrol pemindaian belum diterima. Coba lagi.';
        });
    } finally {
      if (!service && mounted && request == revision)
        setState(() {
          busy = false;
          pending = null;
        });
    }
  }

  Future<void> _forget() async {
    if (busy) return;
    final request = ++revision;
    setState(() => busy = true);
    try {
      final ok = await channel.invokeMethod<bool>('forget', {
        'session': page?.session,
      });
      if (!mounted || request != revision) return;
      if (ok != true) throw const FormatException();
      page = null;
      unavailable = false;
      message = 'Sumber dilepas. File asli tetap di tempatnya.';
    } catch (e) {
      if (mounted && request == revision) _error(e);
    } finally {
      if (mounted && request == revision) setState(() => busy = false);
    }
  }

  Future<void> _preview(_Document item) async {
    if (busy) return;
    final request = ++revision;
    final session = page!.session;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await channel.invokeMapMethod<String, Object?>('preview', {
        'session': session,
        'documentKey': item.documentKey,
      });
      if (!mounted || request != revision) return;
      if (result == null ||
          result['session'] != session ||
          result['documentKey'] != item.documentKey ||
          result['kind'] != item.kind ||
          result['name'] != item.name)
        throw const FormatException();
      final text = result['text'] as String?;
      if (text != null && (item.kind != 'text' || text.length > 4096))
        throw const FormatException();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _Preview(
            item: item,
            text: text,
            truncated: result['truncated'] == true,
          ),
        ),
      );
    } catch (e) {
      if (mounted && request == revision) _error(e);
    } finally {
      if (mounted && request == revision) setState(() => busy = false);
    }
  }

  Widget _filter(String key, String title, Map<String, String> options) =>
      DropdownButtonFormField<String>(
        key: ValueKey((key, filters[key])),
        isExpanded: true,
        initialValue: filters[key],
        itemHeight: null,
        decoration: InputDecoration(labelText: title),
        items: [
          for (final option in options.entries)
            DropdownMenuItem(
              value: option.key,
              child: Text(option.value, softWrap: true),
            ),
        ],
        onChanged: busy
            ? null
            : (value) {
                if (value == null) return;
                filters[key] = value;
                _load();
              },
      );

  Widget _results(_Page data) {
    final end = data.offset + data.rows.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(data.source, style: Theme.of(context).textTheme.titleMedium),
        Text('${data.processed} entri diperiksa · ${data.skipped} dilewati'),
        if (data.ready)
          const Text(
            'Hasil saat dipindai. Pilih ulang sumber untuk memperbarui daftar.',
          ),
        if (data.skipped > 0)
          const Text(
            'Entri yang tidak didukung atau dibatasi tidak ditampilkan.',
          ),
        if (!data.ready && data.state != 'cancelled') ...[
          Semantics(
            liveRegion: true,
            child: Text(switch (pending) {
              'pause' => 'Menjeda dan menyimpan progres…',
              'cancel' => 'Membatalkan pemindaian…',
              _ => busy ? 'Memeriksa dokumen lokal' : 'Pemindaian dijeda',
            }),
          ),
          const Text('Total belum diketahui'),
          if (busy) ScanItemLabel(masked: data.masked, item: data.item),
          if (!busy)
            FilledButton(
              onPressed: () => _load(method: 'batch'),
              child: const Text('Lanjutkan pemindaian'),
            )
          else
            OutlinedButton(
              onPressed: pending != null || requestingNotificationPermission
                  ? null
                  : () => _control('pause'),
              child: const Text('Jeda'),
            ),
        ] else if (data.ready) ...[
          if (data.tree) ...[
            const SizedBox(height: 12),
            _filter('kind', 'Jenis', _types),
            _filter('size', 'Ukuran', _sizes),
            _filter('age', 'Tanggal perubahan', _ages),
            _filter('sort', 'Urutan', _orders),
          ],
          const SizedBox(height: 14),
          if (data.count == 0)
            const Text('Tidak ada dokumen yang sesuai di sumber ini.')
          else
            Text('${data.offset + 1}–$end dari ${data.count} dokumen'),
          for (final item in data.rows)
            InkWell(
              onTap: busy ? null : () => _preview(item),
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    Expanded(child: item.details(context)),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          if (data.count > 40)
            Wrap(
              spacing: 10,
              children: [
                TextButton(
                  onPressed: busy || data.offset == 0
                      ? null
                      : () => _load(offset: data.offset - 40),
                  child: const Text('Sebelumnya'),
                ),
                TextButton(
                  onPressed: busy || end >= data.count
                      ? null
                      : () => _load(offset: end),
                  child: const Text('Berikutnya'),
                ),
              ],
            ),
        ],
        if (!data.ready && data.state != 'cancelled')
          TextButton(
            onPressed: pending != null || requestingNotificationPermission
                ? null
                : () => _control('cancel'),
            child: const Text('Batalkan pemindaian'),
          ),
        OutlinedButton(
          onPressed: busy ? null : _forget,
          child: Text(
            data.ready || data.state == 'cancelled'
                ? 'Lepas sumber'
                : 'Batalkan dan lepas sumber',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dokumen')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 636),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              const Text(
                'Baca saja',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Dokumen tidak masuk daftar pembersihan. Pilih satu file atau folder beserta subfoldernya. Akses baca diingat sampai Anda mengganti atau melepas sumber.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.textOnPastel,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: busy
                        ? null
                        : () => _load(method: 'pick', tree: true),
                    child: const Text('Pilih folder'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textOnPastel,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: busy ? null : () => _load(method: 'pick'),
                    child: const Text('Pilih file'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (message != null)
                Semantics(liveRegion: true, child: Text(message!)),
              if (busy && !picking && page == null)
                const Text('Membaca dokumen…'),
              if (page case final data?)
                _results(data)
              else if (unavailable)
                Wrap(
                  spacing: 12,
                  children: [
                    TextButton(
                      onPressed: busy ? null : () => _load(),
                      child: const Text('Coba lagi'),
                    ),
                    TextButton(
                      onPressed: busy ? null : _forget,
                      child: const Text('Lepas sumber'),
                    ),
                  ],
                )
              else if (!busy)
                const Text(
                  'Format yang didukung meliputi PDF, dokumen kantor, TXT, arsip dan APK. Pratinjau teks tersedia untuk TXT UTF-8.',
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.item,
    required this.text,
    required this.truncated,
  });
  final _Document item;
  final String? text;
  final bool truncated;
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        ModalRoute.of(context)?.isCurrent == true)
      Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Detail dokumen', overflow: TextOverflow.ellipsis),
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 636),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              widget.item.details(context),
              const SizedBox(height: 8),
              const Text('Baca saja · Dokumen tidak masuk daftar pembersihan.'),
              const SizedBox(height: 18),
              if (widget.text case final value?) ...[
                Text(
                  widget.truncated ? 'Bagian awal teks' : 'Pratinjau teks',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  value.isEmpty ? 'File teks kosong.' : value,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ] else
                const Text(
                  'Pratinjau isi tidak tersedia. Dokumen hanya dapat ditinjau.',
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
