part of 'inventory_results.dart';

String _reviewMessage(String? reason) => switch (reason) {
  'cleanup_pending' =>
    'Ada permintaan yang belum diperiksa. Buka kembali aplikasi untuk melihat hasilnya.',
  'receipt_pending' =>
    'Tunggu pemeriksaan OCR selesai sebelum memindahkan media yang dipilih.',
  'storage_full' =>
    'Ruang untuk mencatat permintaan tidak cukup. Periksa penyimpanan Android.',
  'last_copy' =>
    'Salinan yang akan dipertahankan berubah atau tidak bisa dibaca. Pindai ulang grup ini.',
  'content_changed' =>
    'Isi file berubah atau tidak terbaca sepenuhnya. Pindai ulang sebelum memilihnya lagi.',
  'protected' =>
    'File dilindungi atau menjadi favorit. Keluarkan dari pilihan.',
  'not_media' =>
    'Jenis file belum bisa dipastikan sebagai foto atau video. Keluarkan dari pilihan.',
  'unverified' =>
    'Isi file belum dapat dipastikan. Keluarkan lalu periksa dan pilih ulang.',
  'source_changed' || 'volume_unavailable' =>
    'Media atau penyimpanannya berubah. Periksa sumber dan pindai ulang.',
  'selection_changed' => 'Daftar pilihan berubah. Buka kembali tinjauan.',
  'access_changed' => 'Akses media berubah. Periksa izin di Beranda.',
  _ => 'Pemeriksaan belum berhasil. Buka kembali tinjauan dan coba lagi.',
};

class _SelectionReview extends StatefulWidget {
  const _SelectionReview({required this.inventory, required this.session});
  final MediaInventory inventory;
  final String session;
  @override
  State<_SelectionReview> createState() => _SelectionReviewState();
}

class _SelectionReviewState extends State<_SelectionReview> {
  SelectionPage? list;
  bool busy = false;
  bool checking = false;
  bool closed = false;
  String? reason;
  (String, int)? issue;
  String? plan;
  int? videos;
  int? batchLimit;
  bool submitting = false;

  Future<void> _confirm() async {
    final selection = list;
    final ticket = plan;
    if (busy || closed || ticket == null || selection == null) return;
    setState(() => busy = true);
    final limit = batchLimit;
    final count = selection.count;
    var dismissed = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Pindahkan ke sampah?'),
        content: Text(
          [
            '$count media · ${formatStorageBytes(selection.bytes)}',
            if (videos != null)
              '${count - videos!} gambar dan $videos video dari penyimpanan bersama.',
            if (limit != null && count > limit)
              'Android akan meminta persetujuan dalam ${(count / limit).ceil()} kelompok, hingga $limit media tiap kali. Membatalkan menghentikan kelompok berikutnya. Media yang sudah dipindahkan tetap di sampah.',
            'Ruang mungkin belum bertambah. Media di sampah dapat dihapus otomatis oleh sistem.',
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (!dismissed) {
                dismissed = true;
                Navigator.pop(dialog, false);
              }
            },
            child: const Text('Kembali'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.infoText),
            onPressed: () {
              if (!dismissed) {
                dismissed = true;
                Navigator.pop(dialog, true);
              }
            },
            child: const Text('Minta persetujuan'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (accepted != true || closed || plan != ticket) {
      setState(() => busy = false);
      return;
    }
    setState(() {
      submitting = true;
      plan = null;
    });
    try {
      final report = await widget.inventory.confirmTrash(
        widget.session,
        selection.revision,
        ticket,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              _CleanupResults(inventory: widget.inventory, report: report),
        ),
      );
      return;
    } on PlatformException catch (e) {
      reason = e.code;
    } catch (_) {
      reason = 'unavailable';
    }
    if (mounted)
      setState(() {
        submitting = false;
        busy = false;
        closed = !widget.inventory.canReviewSession(widget.session);
      });
  }

  @override
  void initState() {
    super.initState();
    widget.inventory.addListener(_checkAccess);
    _run();
  }

  void _checkAccess() {
    if (submitting) return;
    if (!widget.inventory.canReviewSession(widget.session)) {
      setState(() {
        closed = true;
        list = null;
        plan = null;
      });
    }
  }

  @override
  void dispose() {
    if (list case final current?) {
      const AndroidAppService().closeReview(current.revision);
    }
    widget.inventory.removeListener(_checkAccess);
    super.dispose();
  }

  Future<void> _run({
    int offset = 0,
    MediaEntry? remove,
    bool validate = false,
  }) async {
    if (busy || closed) return;
    setState(() {
      busy = true;
      checking = validate;
      plan = null;
      reason = null;
      issue = null;
    });
    final current = list;
    try {
      if (validate && current != null) {
        final result = await widget.inventory.prepareCleanup(
          widget.session,
          current,
        );
        if (!mounted || closed) return;
        reason = result['reason'] as String?;
        if (reason == null) {
          videos = result['videos'] as int;
          batchLimit = result['batchLimit'] as int;
          if (batchLimit! <= 0 || videos! < 0 || videos! > current.count)
            throw const FormatException();
          plan = result['plan'] as String;
        } else {
          final start = result['offset'] as int;
          if (start != current.offset) {
            list = await widget.inventory.readSelection(
              widget.session,
              offset: start,
              revision: current.revision,
            );
          }
          issue = (result['volume'] as String, result['id'] as int);
        }
      } else {
        list = await widget.inventory.readSelection(
          widget.session,
          offset: remove == null ? offset : current!.offset,
          revision: current?.revision,
          remove: remove,
        );
      }
    } on PlatformException catch (e) {
      reason = e.code;
      if (e.code == 'selection_changed') list = null;
    } catch (_) {
      reason = 'unavailable';
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          checking = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    if (submitting)
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Semantics(
                  liveRegion: true,
                  child: const Text(
                    'Memeriksa kembali pilihan dan menunggu hasil Android…',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    final data = list;
    final end = data == null ? 0 : data.offset + data.rows.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Tinjau pilihan',
          style: theme.headlineSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 636),
            child: ListView(
              key: ValueKey((data?.offset, data?.revision, issue)),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                if (closed)
                  Text(_reviewMessage('access_changed'))
                else if (data == null)
                  Text(busy ? 'Membaca pilihan…' : _reviewMessage(reason))
                else if (data.count == 0)
                  const Text(
                    'Daftar pilihan kosong. Semua file tetap di tempatnya.',
                  )
                else ...[
                  Panel(
                    padding: 18,
                    hero: reason == null,
                    color: AppColors.cautionSurface,
                    border: AppColors.peachBorder,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          reason != null
                              ? Icons.warning_amber_rounded
                              : plan != null
                              ? Icons.verified_outlined
                              : Icons.checklist_rounded,
                          color: reason != null
                              ? AppColors.caution
                              : plan != null
                              ? AppColors.safe
                              : AppColors.info,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${data.count} media · ${formatStorageBytes(data.bytes)}',
                          style: theme.headlineSmall,
                        ),
                        if (data.unknown > 0)
                          Text('${data.unknown} file tanpa ukuran'),
                        const SizedBox(height: 8),
                        const Text(
                          'Tujuan akhir adalah sampah Android. Pemeriksaan ini tidak memindahkan file atau membebaskan ruang.',
                        ),
                        const SizedBox(height: 10),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            checking
                                ? 'Memeriksa isi media dan salinan yang tersisa…'
                                : reason != null
                                ? 'Perlu ditinjau. ${_reviewMessage(reason)}'
                                : plan != null
                                ? 'Pemeriksaan selesai. Semua media dalam pilihan lolos saat diperiksa.'
                                : 'Periksa kembali foto pribadi dan bukti transfer sebelum melanjutkan.',
                            style: theme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      backgroundColor: AppColors.infoText,
                    ),
                    onPressed: busy ? null : () => _run(validate: true),
                    child: Text(
                      plan == null ? 'Periksa pilihan' : 'Periksa ulang',
                    ),
                  ),
                  if (plan != null) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: AppColors.infoText,
                      ),
                      onPressed: busy ? null : _confirm,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Pindahkan ke sampah'),
                    ),
                  ],
                  if (data.count > data.limit) ...[
                    const SizedBox(height: 14),
                    Text('${data.offset + 1}–$end dari ${data.count} media'),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: busy || data.offset == 0
                              ? null
                              : () => _run(offset: data.offset - data.limit),
                          child: const Text('Sebelumnya'),
                        ),
                        TextButton(
                          onPressed: busy || end >= data.count
                              ? null
                              : () => _run(offset: end),
                          child: const Text('Berikutnya'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'Daftar Media Terpilih (${data.count})',
                    style: theme.titleMedium,
                  ),
                  for (final (index, entry) in data.rows.indexed) ...[
                    const SizedBox(height: 14),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (issue == (entry.volume, entry.id))
                            const StatusPill('Perlu ditinjau', caution: true),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${data.offset + index + 1}. ',
                                style: theme.titleMedium,
                              ),
                              Expanded(
                                child: Text(
                                  widget.inventory.masked
                                      ? 'Media disamarkan'
                                      : entry.name ?? 'Tanpa nama',
                                  style: theme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          if (!widget.inventory.masked)
                            Text(
                              "${entry.volume == 'external_primary' ? 'Internal' : entry.volume} · ${entry.folder ?? 'Folder tidak diketahui'}",
                            ),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                entry.size == null
                                    ? 'Ukuran tidak diketahui'
                                    : formatStorageBytes(entry.size!),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  foregroundColor: AppColors.textPrimary,
                                ),
                                onPressed: busy
                                    ? null
                                    : () => _run(remove: entry),
                                icon: const Icon(
                                  Icons.remove_circle_outline_rounded,
                                ),
                                label: const Text('Keluarkan'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
