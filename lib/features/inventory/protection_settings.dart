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
    final theme = Theme.of(context).textTheme;
    final session = inventory.page?.session;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.safeSurface, AppColors.surface],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.shield_rounded, color: AppColors.safe),
          ),
          const SizedBox(height: 12),
          Text('Privasi dan perlindungan', style: theme.titleMedium),
          const SizedBox(height: 6),
          const Text(
            'Analisis berjalan di HP. Indeks privat tidak ikut dicadangkan. Aplikasi tidak menyimpan teks hasil pembacaan gambar.',
          ),
          const SizedBox(height: 8),
          if (session == null)
            Text(
              !inventory.allowed
                  ? 'Izinkan akses media untuk meninjau perlindungan.'
                  : 'Pindai media untuk meninjau perlindungan. Keputusan Simpan tetap berlaku untuk file yang sama.',
            ),
          TextButton.icon(
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Daftar perlindungan'),
            onPressed: session == null || inventory.busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _Protections(inventory, session),
                    ),
                  ),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.layers_clear_rounded),
            label: const Text('Hapus indeks media'),
            onPressed: inventory.busy ? null : () => _confirmReset(context),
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
          'Perlindungan',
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
                  const Text(
                    'Hasil pindai terakhir mencakup keputusan Simpan, favorit Android dan perlindungan bukti transfer. Ketuk media untuk memeriksanya.',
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
                      'Hanya di daftar ini. Detail tetap terlihat di pratinjau.',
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
