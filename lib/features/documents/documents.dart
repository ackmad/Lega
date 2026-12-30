import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      source = data['source'] as String,
      tree = data['tree'] as bool,
      ready = data['ready'] as bool,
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
  final bool tree, ready;
  final int processed, skipped, offset, count;
  final List<_Document> rows;
}

class _Documents extends StatefulWidget {
  const _Documents({this.pickFolderOnOpen = false});
  final bool pickFolderOnOpen;

  @override
  State<_Documents> createState() => _DocumentsState();
}

class _DocumentsState extends State<_Documents> with WidgetsBindingObserver {
  static const channel = MethodChannel('com.mycleaningmemories/documents');
  final filters = {'kind': 'all', 'size': 'all', 'age': 'all', 'sort': 'size'};
  final since = DateTime.now()
      .subtract(const Duration(days: 30))
      .millisecondsSinceEpoch;
  _Page? page;
  String? message;
  bool busy = false,
      picking = false,
      paused = false,
      background = false,
      unavailable = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.pickFolderOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(method: 'pick', tree: true);
      });
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      background = true;
      if (picking) {
        setState(() => page = null);
      } else {
        revision++;
        setState(() {
          page = null;
          busy = false;
        });
      }
    }
    if (state == AppLifecycleState.resumed && background) {
      background = false;
      if (!picking && !busy) _load();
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
  }) async {
    if (busy || background) return;
    final request = ++revision;
    final current = page?.session;
    setState(() {
      busy = true;
      picking = method == 'pick';
      paused = false;
      message = null;
    });
    try {
      var command = method;
      var session = current;
      while (mounted && request == revision) {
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
        setState(() => page = next);
        if (next.ready || command == 'page' || paused || background) return;
        command = 'batch';
      }
    } catch (e) {
      if (mounted && request == revision) _error(e);
    } finally {
      if (mounted && request == revision)
        setState(() {
          busy = false;
          picking = false;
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
        if (!data.ready) ...[
          if (!busy)
            FilledButton(
              onPressed: () => _load(method: 'batch'),
              child: const Text('Lanjutkan pemindaian'),
            )
          else
            OutlinedButton(
              onPressed: paused ? null : () => setState(() => paused = true),
              child: Text(paused ? 'Menjeda…' : 'Jeda'),
            ),
        ] else ...[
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
        OutlinedButton(
          onPressed: busy ? null : _forget,
          child: Text(
            data.ready ? 'Lepas sumber' : 'Batalkan dan lepas sumber',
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
              if (busy && !picking) const Text('Membaca dokumen…'),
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
