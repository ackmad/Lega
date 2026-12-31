part of 'inventory_results.dart';

class ProtectionSettings extends StatelessWidget {
  const ProtectionSettings({super.key, required this.inventory});
  final MediaInventory inventory;

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Hapus indeks media?'),
        content: const Text(
          'Hasil pindai, progres yang dijeda, pilihan dan keputusan Lewati akan hilang. '
          'Anda perlu memindai ulang.\n\n'
          'File asli, keputusan Simpan, perlindungan bukti, laporan terakhir dan sumber dokumen tetap ada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Hapus indeks'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true || inventory.busy) return;
    String message;
    try {
      await inventory.clearMediaIndex();
      message = 'Indeks media dihapus. File asli tetap utuh.';
    } catch (e) {
      message = e is PlatformException && e.code == 'cleanup_pending'
          ? 'Periksa izin media dan hasil pembersihan sebelumnya sebelum menghapus indeks.'
          : 'Indeks belum dapat dihapus. Coba lagi.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = inventory.page?.session;
    final enabled = session != null && !inventory.busy && !inventory.savingMask;
    return Panel(
      padding: 6,
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            title: const Text('Samarkan nama dan folder'),
            subtitle: Text(
              session == null
                  ? 'Tersedia setelah pemindaian media.'
                  : 'Sembunyikan nama dan lokasi di layar Lega.',
            ),
            value: inventory.masked,
            onChanged: !enabled
                ? null
                : (value) async {
                    try {
                      await inventory.setProtectionMask(session, value);
                    } catch (_) {
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Preferensi belum dapat disimpan.'),
                          ),
                        );
                    }
                  },
          ),
          const Divider(height: 1),
          SettingsRow(
            Icons.verified_user_outlined,
            'Daftar perlindungan',
            subtitle: session == null
                ? (!inventory.allowed
                      ? 'Izinkan akses media untuk meninjau perlindungan.'
                      : 'Pindai media untuk meninjau perlindungan. Keputusan Simpan tetap berlaku untuk file yang sama.')
                : 'Media yang disimpan, favorit dan bukti transfer.',
            onTap: !enabled
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _Protections(inventory, session),
                    ),
                  ),
          ),
          const Divider(height: 1),
          SettingsRow(
            Icons.layers_clear_rounded,
            'Hapus indeks media',
            tint: AppColors.caution,
            subtitle: 'File asli dan keputusan Simpan tetap ada.',
            onTap: inventory.busy || inventory.savingMask
                ? null
                : () => _confirmReset(context),
          ),
          const Divider(height: 1),
          const SettingsRow(
            Icons.lock_outline_rounded,
            'Privasi dan perlindungan',
            subtitle:
                'Analisis berjalan di HP. Indeks privat tidak ikut dicadangkan. Teks OCR tidak disimpan.',
          ),
        ],
      ),
    );
  }
}

class _Protections extends StatefulWidget {
  const _Protections(this.inventory, this.session);
  final MediaInventory inventory;
  final String session;

  @override
  State<_Protections> createState() => _ProtectionsState();
}

class _ProtectionsState extends State<_Protections> {
  ProtectionPage? page;
  bool closed = false;
  String? error;

  @override
  void initState() {
    super.initState();
    widget.inventory.addListener(_checkSession);
    _load(0);
  }

  void _checkSession() {
    if (widget.inventory.page?.session != widget.session) {
      setState(() {
        closed = true;
        page = null;
      });
    }
  }

  @override
  void dispose() {
    widget.inventory.removeListener(_checkSession);
    super.dispose();
  }

  Future<void> _load(int offset, {bool? mask}) async {
    if (!mounted || closed) return;
    setState(() {
      page = null;
      error = null;
    });
    try {
      if (mask != null)
        await widget.inventory.setProtectionMask(widget.session, mask);
      if (!mounted || closed) return;
      var next = await widget.inventory.readProtections(widget.session, offset);
      if (mounted && !closed && offset > 0 && next.rows.isEmpty) {
        next = await widget.inventory.readProtections(
          widget.session,
          offset - next.limit,
        );
      }
      if (mounted && !closed) setState(() => page = next);
    } catch (_) {
      if (mounted && !closed)
        setState(() {
          error = mask == null
              ? 'Daftar belum dapat dibaca.'
              : 'Preferensi belum dapat disimpan.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = page;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Media Dilindungi',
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
              key: ValueKey(current?.offset),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              children: [
                if (closed)
                  const Text(
                    'Akses media berubah. Kembali ke Pengaturan untuk memeriksa izin.',
                  )
                else if (error != null) ...[
                  Text(error!),
                  TextButton(
                    onPressed: () => _load(0),
                    child: const Text('Coba lagi'),
                  ),
                ] else if (current == null)
                  const Text('Membaca perlindungan…')
                else ...[
                  const Panel(
                    hero: true,
                    child: Text(
                      'Hasil pindai terakhir mencakup keputusan Simpan, favorit Android dan perlindungan bukti transfer. Ketuk media untuk memeriksanya.',
                    ),
                  ),
                  if (current.missing > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        '${current.missing} keputusan Simpan belum cocok dengan media yang tersedia. Keputusan tetap disimpan.',
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Samarkan nama dan folder'),
                    subtitle: const Text(
                      'Nama dan lokasi disembunyikan di layar Lega. Isi pratinjau tetap terlihat.',
                    ),
                    value: current.mask,
                    onChanged: (mask) => _load(current.offset, mask: mask),
                  ),
                  if (current.rows.isEmpty)
                    const Text(
                      'Belum ada media yang dilindungi dalam hasil pindai ini.',
                    ),
                  for (final (i, entry) in current.rows.indexed)
                    _MediaRow(
                      entry: entry,
                      inventory: widget.inventory,
                      maskedNumber: current.mask
                          ? current.offset + i + 1
                          : null,
                      onReturn: () => _load(current.offset),
                    ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      if (current.offset > 0)
                        TextButton(
                          onPressed: () =>
                              _load(current.offset - current.limit),
                          child: const Text('Sebelumnya'),
                        ),
                      if (current.more)
                        TextButton(
                          onPressed: () =>
                              _load(current.offset + current.limit),
                          child: const Text('Berikutnya'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
