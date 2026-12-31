part of 'inventory_results.dart';

class _CleanupResults extends StatefulWidget {
  const _CleanupResults({required this.inventory, required this.report});
  final MediaInventory inventory;
  final TrashReport report;
  @override
  State<_CleanupResults> createState() => _CleanupResultsState();
}

class _CleanupResultsState extends State<_CleanupResults> {
  late TrashReport data = widget.report;
  bool loading = false;
  bool error = false;

  Future<void> _page(int offset) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = false;
    });
    try {
      data = await widget.inventory.reportPage(data.operation, offset);
    } catch (_) {
      error = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final available = data.available;
    final end = data.offset + data.rows.length;
    final date = data.finished == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(data.finished!);
    return Scaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(18, 8, 18, 12),
        child: FilledButton.icon(
          icon: const Icon(Icons.home_outlined),
          label: const Text('Kembali ke Beranda'),
          onPressed: () {
            widget.inventory.onHome?.call();
            Navigator.of(context).popUntil((route) => route.isFirst);
          },
        ),
      ),
      appBar: AppBar(
        title: Text(
          'Hasil pembersihan',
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
              key: ValueKey(data.offset),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                Panel(
                  padding: 18,
                  hero: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: CircleAvatar(
                          radius: 30,
                          backgroundColor: AppColors.surface,
                          child: Icon(
                            data.verified == data.count && data.keepers != false
                                ? Icons.check_circle_rounded
                                : Icons.info_rounded,
                            size: 40,
                            color:
                                data.verified == data.count &&
                                    data.keepers != false
                                ? AppColors.safe
                                : AppColors.caution,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Dipilih · ${data.count} media · ${formatStorageBytes(data.bytes)}',
                      ),
                      const SizedBox(height: 12),
                      Text('Terverifikasi di sampah', style: theme.titleMedium),
                      Text(
                        '${data.verified} media · ${formatStorageBytes(data.verifiedBytes)}',
                        style: theme.headlineSmall,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Ruang tersedia di penyimpanan utama',
                        style: theme.titleMedium,
                      ),
                      Text(
                        available == null
                            ? 'Gagal diukur'
                            : formatStorageBytes(available),
                        style: theme.headlineSmall,
                      ),
                      if (date != null)
                        Text(
                          'Setelah proses · ${date.day}/${date.month}/${date.year} · ${TimeOfDay.fromDateTime(date).format(context)}',
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Panel(
                  padding: 4,
                  child: Column(
                    children: [
                      SettingsRow(
                        Icons.error_outline_rounded,
                        'Gagal · ${data.failed}',
                        tint: data.failed > 0
                            ? AppColors.error
                            : AppColors.textSecondary,
                      ),
                      SettingsRow(
                        Icons.cancel_outlined,
                        'Dibatalkan · ${data.cancelled}',
                        tint: AppColors.textSecondary,
                      ),
                      SettingsRow(
                        Icons.help_outline_rounded,
                        'Belum pasti · ${data.unknown}',
                        tint: AppColors.caution,
                      ),
                      SettingsRow(
                        Icons.remove_circle_outline,
                        'Tidak diajukan · ${data.skipped}',
                        tint: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (data.keepers case final checked?) ...[
                  Text(
                    checked
                        ? 'Salinan yang dipertahankan masih dapat dibaca saat diperiksa.'
                        : 'Salinan yang dipertahankan belum bisa dipastikan. Periksa kembali di galeri.',
                  ),
                  const SizedBox(height: 10),
                ],
                if (data.unknown + data.skipped > 0) ...[
                  const Text(
                    'Proses dihentikan. Permintaan tidak dikirim ulang. Periksa media di galeri sebelum memilih lagi.',
                  ),
                  const SizedBox(height: 10),
                ],
                const Text(
                  'Media di sampah masih bisa memakai ruang. Periksa folder Sampah di galeri atau pengelola file untuk melihat opsi pemulihan yang tersedia.',
                ),
                const SizedBox(height: 16),
                Text('Urutan sesuai daftar tinjauan', style: theme.titleMedium),
                if (data.count > data.limit)
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: loading || data.offset == 0
                            ? null
                            : () => _page(data.offset - data.limit),
                        child: const Text('Sebelumnya'),
                      ),
                      TextButton(
                        onPressed: loading || end >= data.count
                            ? null
                            : () => _page(end),
                        child: const Text('Berikutnya'),
                      ),
                    ],
                  ),
                if (error)
                  const Text('Halaman laporan tidak bisa dibuka. Coba lagi.'),
                for (final row in data.rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Text(
                      '${row.position}. ${formatStorageBytes(row.size)} · ${switch (row.status) {
                        'trashed' => 'Di sampah',
                        'failed' => 'Gagal',
                        'cancelled' => 'Dibatalkan',
                        'skipped' => 'Tidak diajukan',
                        _ => 'Belum pasti',
                      }}',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
