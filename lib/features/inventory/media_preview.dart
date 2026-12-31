part of 'inventory_results.dart';

String? _decisionLabel(String value) => switch (value) {
  'save' => 'Disimpan',
  'skip' => 'Dilewati',
  'select' => 'Dipilih',
  'ambiguous' => 'Perlindungan perlu diperiksa',
  _ => null,
};

String _reason(String code) => switch (code) {
  'receipt_locked' =>
    'Periksa gambar sebelum membuka perlindungan bukti. Pilihan tetap kosong setelah dibuka.',
  'receipt_pending' =>
    'Tunggu pemeriksaan OCR selesai sebelum memilih file ini.',
  'favorite' => 'Favorit Android dilindungi. File ini tidak bisa dipilih.',
  'last_copy' =>
    'Sisakan setidaknya satu salinan yang bisa dibaca di luar pilihan.',
  'ambiguous' => 'Identitas file yang dilindungi berubah. Pemilihan dikunci.',
  'not_media' =>
    'Jenis file belum bisa dipastikan sebagai foto atau video. File ini tidak bisa dipilih.',
  'unverified' =>
    'File ini belum dapat diverifikasi. Pindai ulang sebelum memilih.',
  'storage_full' => 'Ruang penyimpanan tidak cukup untuk mencatat keputusan.',
  'access_changed' => 'Akses media berubah. Periksa izin di Beranda.',
  _ =>
    'File tidak dapat dipastikan masih sama. Kembali ke Beranda dan pindai ulang.',
};

class _MediaPreview extends StatefulWidget {
  const _MediaPreview({
    required this.inventory,
    required this.entry,
    required this.session,
  });
  final MediaInventory inventory;
  final MediaEntry entry;
  final String session;
  @override
  State<_MediaPreview> createState() => _MediaPreviewState();
}

class _MediaPreviewState extends State<_MediaPreview> {
  Map<String, Object?>? details;
  bool busy = true;
  bool closed = false;
  String? error;

  @override
  void initState() {
    super.initState();
    widget.inventory.addListener(_checkAccess);
    _load();
  }

  void _checkAccess() {
    if (!widget.inventory.canReviewSession(widget.session)) {
      setState(() {
        closed = true;
        _forgetPictures();
      });
    }
  }

  void _forgetPictures() {
    final peer = details?['peer'];
    for (final bytes in [
      details?['preview'],
      if (peer is Map) peer['preview'],
    ]) {
      if (bytes is Uint8List) MemoryImage(bytes).evict();
    }
    details = null;
  }

  @override
  void dispose() {
    _forgetPictures();
    widget.inventory.removeListener(_checkAccess);
    super.dispose();
  }

  Future<void> _load([String? action]) async {
    if (action != null)
      setState(() {
        busy = true;
        error = null;
      });
    try {
      final result = await widget.inventory.review(
        widget.session,
        widget.entry,
        action: action,
      );
      if (!mounted || closed) return;
      if (action != null) {
        result['preview'] = details?['preview'];
        final oldPeer = details?['peer'];
        final peer = result['peer'];
        if (peer is Map &&
            oldPeer is Map &&
            peer['id'] == oldPeer['id'] &&
            peer['volume'] == oldPeer['volume']) {
          result['peer'] = oldPeer;
        } else if (oldPeer is Map && oldPeer['preview'] is Uint8List) {
          MemoryImage(oldPeer['preview'] as Uint8List).evict();
        }
      }
      details = result;
    } on PlatformException catch (e) {
      if (e.code == 'last_copy' && details != null) {
        details?['block'] = 'last_copy';
        final peer = details?.remove('peer');
        if (peer is Map && peer['preview'] is Uint8List)
          MemoryImage(peer['preview'] as Uint8List).evict();
      } else if (e.code == 'storage_full') {
        error = _reason(e.code);
      } else {
        _forgetPictures();
        error = _reason(e.code);
      }
    } catch (_) {
      _forgetPictures();
      error = _reason('unavailable');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? _date(Object? timestamp, {bool seconds = false}) {
    if (timestamp is! int ||
        timestamp <= 0 ||
        timestamp > (seconds ? 8640000000000 : 8640000000000000))
      return null;
    final date = DateTime.fromMillisecondsSinceEpoch(
      seconds ? timestamp * 1000 : timestamp,
    );
    return '${date.day}/${date.month}/${date.year}';
  }

  Widget _picture(Object? bytes, {bool small = false}) {
    const unavailable = Text('Pratinjau tidak tersedia untuk file ini.');
    if (bytes is! Uint8List || bytes.isEmpty) return unavailable;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: ColoredBox(
        color: AppColors.infoSurface,
        child: SizedBox(
          height: small ? 150 : 260,
          child: InteractiveViewer(
            maxScale: 4,
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              semanticLabel: small ? 'Salinan lain' : 'Pratinjau media',
              errorBuilder: (_, _, _) => const Center(child: unavailable),
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(String label, String action, {bool primary = false}) {
    final onTap = busy ? null : () => _load(action);
    return primary
        ? FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.infoText,
              minimumSize: const Size(0, 48),
            ),
            onPressed: onTap,
            child: Text(label),
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: action == 'save'
                  ? AppColors.safePill
                  : AppColors.surface,
              foregroundColor: action == 'save'
                  ? const Color(0xff047857)
                  : AppColors.textOnPastel,
              minimumSize: const Size(0, 48),
            ),
            onPressed: onTap,
            child: Text(label),
          );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final entry = widget.entry;
    final data = details;
    final decision = data?['decision'] as String? ?? 'none';
    final block = decision == 'ambiguous'
        ? 'ambiguous'
        : data?['block'] as String?;
    final masked = widget.inventory.masked;
    final peer = data?['peer'];
    final receipt = widget.inventory.receiptFor(entry);
    final volume = entry.volume == 'external_primary'
        ? 'Internal'
        : entry.volume;
    final dock =
        !closed &&
        data != null &&
        decision != 'ambiguous' &&
        MediaQuery.sizeOf(context).height > 470 &&
        MediaQuery.textScalerOf(context).scale(14) < 20;
    final actions = Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        if (decision == 'save')
          _action('Buka perlindungan', 'clear')
        else if (decision != 'ambiguous') ...[
          _action('Simpan', 'save'),
          if (decision != 'skip') _action('Lewati', 'skip'),
          if (decision == 'select')
            _action('Batalkan pilihan', 'clear', primary: true)
          else if (decision == 'skip')
            _action('Batalkan lewati', 'clear', primary: true)
          else if (block == null)
            _action('Pilih', 'select', primary: true),
        ],
      ],
    );
    return Scaffold(
      bottomNavigationBar: dock
          ? Material(
              color: AppColors.surface,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: actions,
              ),
            )
          : null,
      appBar: AppBar(
        title: const Text(
          'Pratinjau',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 636),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (closed)
                    const Text(
                      'Pratinjau ditutup. Kembali ke Hasil untuk memeriksa akses.',
                    )
                  else if (data == null)
                    Text(error ?? 'Membaca pratinjau…')
                  else ...[
                    _picture(data['preview']),
                    const SizedBox(height: 16),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (masked)
                            const StatusPill(
                              'Media disamarkan',
                              icon: Icons.visibility_off_rounded,
                            )
                          else ...[
                            Text(
                              entry.name ?? 'Tanpa nama',
                              style: theme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$volume · ${entry.folder ?? "Folder tidak diketahui"}',
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            entry.size == null
                                ? 'Ukuran tidak diketahui'
                                : formatStorageBytes(entry.size!),
                          ),
                          if (_date(data['taken']) case final taken?)
                            Text('Diambil $taken'),
                          if (_date(data['modified'], seconds: true)
                              case final modified?)
                            Text('Diubah $modified'),
                        ],
                      ),
                    ),
                    if (!entry.video) ...[
                      const SizedBox(height: 16),
                      Panel(
                        color: receipt.flagged
                            ? AppColors.cautionSurface
                            : AppColors.surface,
                        border: receipt.flagged
                            ? AppColors.peachBorder
                            : AppColors.border,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StatusPill(
                              receipt.title,
                              caution:
                                  receipt.flagged || receipt.state == 'failed',
                              icon: Icons.receipt_long_outlined,
                            ),
                            if (receipt.flagged) Text(receipt.protection),
                            if (data['latestReading'] != null &&
                                data['latestReading'] != receipt.state)
                              Text(
                                data['latestReading'] == 'failed'
                                    ? 'Pemeriksaan ulang gagal. Perlindungan sebelumnya tetap berlaku.'
                                    : 'Hasil terbaru berbeda. Perlindungan tetap berlaku sampai Anda membukanya.',
                              ),
                            if (receipt.flagged && receipt.reasons != 0)
                              Text(receipt.explanation),
                            const Text(
                              'Pemeriksaan di HP bisa melewatkan bukti transfer. Periksa juga isi gambar.',
                            ),
                            if (decision != 'ambiguous')
                              Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                children: [
                                  _action(
                                    receipt.state == null
                                        ? 'Periksa teks'
                                        : 'Periksa ulang teks',
                                    'checkReceipt',
                                  ),
                                  if (receipt.locked)
                                    _action(
                                      'Buka perlindungan bukti',
                                      'unlockReceipt',
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (peer is Map)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text(
                          'Bandingkan dengan salinan yang tidak dipilih',
                        ),
                        children: [
                          _picture(peer['preview'], small: true),
                          if (masked)
                            const Text('Salinan disamarkan')
                          else ...[
                            Text(peer['name'] as String? ?? 'Tanpa nama'),
                            Text(
                              "${peer['volume'] == 'external_primary' ? 'Internal' : peer['volume']} · ${peer['folder'] ?? 'Folder tidak diketahui'}",
                            ),
                          ],
                        ],
                      ),
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        color: block != null
                            ? AppColors.cautionSurface
                            : decision == 'save'
                            ? AppColors.safeSurface
                            : AppColors.infoSurface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_decisionLabel(decision) case final label?)
                              Text(label, style: theme.titleMedium),
                            if (block != null) Text(_reason(block)),
                            if (decision == 'save')
                              const Text(
                                'File ini dilindungi di semua kategori.',
                              )
                            else if (decision == 'select')
                              const Text(
                                'Masuk daftar tinjauan. File asli tetap di tempatnya.',
                              )
                            else if (decision == 'skip')
                              const Text(
                                'File ini dilewati untuk sesi pindai ini.',
                              )
                            else if (block == null)
                              const Text(
                                'Simpan melindungi file di semua kategori. Pilih menambahkannya ke daftar tinjauan.',
                              ),
                            if (error != null) Text(error!),
                          ],
                        ),
                      ),
                    ),
                    if (!dock) ...[const SizedBox(height: 14), actions],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
