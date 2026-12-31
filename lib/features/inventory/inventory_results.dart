import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/android_app_service.dart';
import '../../core/app_theme.dart';
import '../../core/storage_stats.dart';
import '../documents/documents.dart';
import 'media_inventory.dart';

part 'duplicate_results.dart';
part 'similar_results.dart';
part 'photo_filters.dart';
part 'media_preview.dart';
part 'selection_review.dart';
part 'cleanup_results.dart';
part 'protection_settings.dart';

class InventoryResults extends StatelessWidget {
  const InventoryResults({
    super.key,
    required this.inventory,
    required this.onHome,
    required this.onScan,
    this.onOpenScan,
  });

  final MediaInventory inventory;
  final VoidCallback onHome;
  final VoidCallback? onOpenScan;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final page = inventory.page;
    final scanning = inventory.running || inventory.paused;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 636),
        child: ListView(
          key: ValueKey((page?.session, page?.offset, scanning)),
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
          children: [
            Text(
              inventory.running && onOpenScan == null
                  ? 'Pemindaian'
                  : 'Hasil pindai',
              style: theme.headlineSmall,
            ),
            const SizedBox(height: 14),
            if (!inventory.running) const DocumentScanStatus(),
            if (inventory.report case final report?)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.receipt_long_rounded),
                  label: const Text('Hasil pembersihan terakhir'),
                  onPressed: inventory.busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _CleanupResults(
                              inventory: inventory,
                              report: report,
                            ),
                          ),
                        ),
                ),
              ),
            if (inventory.notice case final notice?) ...[
              Text(notice, style: theme.bodyLarge),
              const SizedBox(height: 12),
            ],
            if (inventory.error case final message?) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cautionSurface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  page == null
                      ? message
                      : '$message\nHasil sebelumnya masih ditampilkan.',
                  style: theme.bodyLarge,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (scanning) ...[
              if (inventory.running && onOpenScan != null)
                MediaScanStatus(inventory: inventory, onOpen: onOpenScan!)
              else
                _ScanControls(inventory, onScan),
              const SizedBox(height: 16),
            ],
            if (!inventory.running) ...[
              if (inventory.loading && !inventory.paused)
                const Text('Membaca hasil pindai…')
              else if (page == null &&
                  inventory.error == null &&
                  !inventory.paused &&
                  inventory.notice == null)
                const Text('Belum ada hasil pemindaian.'),
              if (!inventory.allowed) ...[
                const SizedBox(height: 6),
                const Text(
                  'Tinjau izin foto dan video di Beranda untuk mulai memindai.',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onHome,
                    child: const Text('Ke Beranda'),
                  ),
                ),
              ] else if (page == null &&
                  !inventory.busy &&
                  !inventory.paused) ...[
                const SizedBox(height: 14),
                ScanButton(inventory: inventory, onScan: onScan),
              ],
              if (page == null) ...[
                const SizedBox(height: 12),
                DocumentsCard(enabled: !inventory.busy),
              ],
              if (page != null) ...[
                if (inventory.paused) ...[
                  Text('Hasil pindai terakhir', style: theme.titleMedium),
                  const SizedBox(height: 8),
                ],
                if (inventory.selected > 0) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      backgroundColor: AppColors.textOnPastel,
                    ),
                    icon: const Icon(Icons.checklist_rounded),
                    label: const Text('Tinjau pilihan'),
                    onPressed: inventory.busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _SelectionReview(
                                inventory: inventory,
                                session: page.session,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                ],
                InventoryCards(page: page, inventory: inventory),
                const SizedBox(height: 12),
                Text(
                  page.partial
                      ? 'Akses terbatas · Hanya gambar dan video yang diizinkan Android.'
                      : 'Gambar dan video yang dapat dibaca dari penyimpanan bersama.',
                  style: theme.bodyLarge,
                ),
                if (page.total > 0) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Semua media diurutkan dari yang terbesar. File tanpa data ukuran ada di akhir.',
                  ),
                ],
                const SizedBox(height: 12),
                if (page.total == 0)
                  const Text(
                    'Tidak ada media yang ditemukan dalam cakupan ini.',
                  )
                else ...[
                  _PageControls(inventory: inventory, page: page),
                  for (final entry in page.rows)
                    _MediaRow(entry: entry, inventory: inventory),
                  if (page.total > page.limit)
                    _PageControls(inventory: inventory, page: page),
                ],
                if (page.duplicates == null && page.photos == null) ...[
                  const SizedBox(height: 12),
                  DocumentsCard(enabled: !inventory.busy),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class MediaScanStatus extends StatelessWidget {
  const MediaScanStatus({
    super.key,
    required this.inventory,
    required this.onOpen,
  });
  final MediaInventory inventory;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final current = inventory.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _scanTitle(inventory),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (current != null) Text('${current.processed} media diperiksa'),
        if (inventory.running)
          TextButton(onPressed: onOpen, child: const Text('Buka Pemindaian')),
      ],
    );
  }
}

String _scanTitle(MediaInventory inventory) =>
    switch (inventory.pendingAction) {
      ScanAction.pause => 'Menyimpan progres…',
      ScanAction.cancel => 'Membatalkan pemindaian…',
      null when inventory.paused => 'Pemindaian dijeda',
      null when inventory.publishing => 'Memeriksa hasil pindai…',
      null => inventory.progress?.title ?? 'Menyiapkan pemindaian',
    };

class _ScanControls extends StatelessWidget {
  const _ScanControls(this.inventory, this.onScan);
  final MediaInventory inventory;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final current = inventory.progress;
    final title = _scanTitle(inventory);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.infoSurface, AppColors.surface],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            inventory.paused
                ? Icons.pause_circle_rounded
                : Icons.document_scanner_rounded,
            color: AppColors.info,
            size: 32,
          ),
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(title, style: text.titleMedium),
          ),
          if (current != null) ...[
            const SizedBox(height: 6),
            Text('${current.processed} media diperiksa', style: text.bodyLarge),
            if (title != current.title) Text(current.title),
            if (current.counts case (
              final checked,
              final total,
              final kind,
            )) ...[
              Text('$checked dari $total $kind diperiksa'),
              if (total > 0) LinearProgressIndicator(value: checked / total),
            ] else if (!current.ready)
              const Text('Total belum diketahui'),
            if (current.skipped case final skipped?) Text('$skipped dilewati'),
            if (current.stage == 'duplicates' && current.hashFailed > 0)
              Text('${current.hashFailed} file gagal diverifikasi'),
            if (current.stage == 'similar' && current.visualFailed > 0)
              Text('${current.visualFailed} gambar gagal diperiksa'),
            if (!inventory.paused && !inventory.publishing)
              ScanItemLabel(masked: current.masked, item: current.item),
            if (current.reused > 0)
              Text('Metadata ${current.reused} file masih sesuai.'),
          ],
          if (!inventory.publishing) ...[
            const SizedBox(height: 6),
            Text(
              inventory.paused
                  ? 'Lanjutkan dari data yang tersimpan atau batalkan tanpa mengubah file asli.'
                  : current?.stage == 'duplicates'
                  ? 'Jeda dan batal berlaku setelah kelompok file ini selesai dibaca. Video besar bisa memerlukan waktu lebih lama.'
                  : 'Progres disimpan setiap kali satu kelompok file selesai diperiksa.',
            ),
            const SizedBox(height: 14),
            if (inventory.paused)
              ScanButton(inventory: inventory, onScan: onScan)
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.textOnPastel,
                  minimumSize: const Size(0, 48),
                ),
                onPressed: inventory.canStop ? inventory.pause : null,
                icon: const Icon(Icons.pause_rounded),
                label: const Text('Jeda'),
              ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                minimumSize: const Size(0, 48),
              ),
              onPressed: inventory.canStop ? inventory.cancel : null,
              child: const Text('Batalkan pemindaian'),
            ),
          ],
        ],
      ),
    );
  }
}

class ScanButton extends StatelessWidget {
  const ScanButton({super.key, required this.inventory, required this.onScan});
  final MediaInventory inventory;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        backgroundColor: AppColors.textOnPastel,
        foregroundColor: AppColors.surface,
      ),
      icon: const Icon(Icons.document_scanner_outlined),
      onPressed: inventory.busy ? null : onScan,
      label: Text(
        inventory.running
            ? 'Pemindaian berlangsung'
            : inventory.paused
            ? 'Lanjutkan pemindaian'
            : inventory.page == null
            ? 'Pindai penyimpanan'
            : 'Pindai ulang',
      ),
    ),
  );
}

class InventorySummary extends StatelessWidget {
  const InventorySummary({super.key, required this.page, this.onTap});
  final InventoryPage page;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final time = page.finished;
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${time.day}/${time.month}/${time.year} · ${two(time.hour)}.${two(time.minute)}';
    final known = page.unknown == page.total && page.total > 0
        ? 'Ukuran belum tersedia'
        : '${formatStorageBytes(page.bytes)}${page.unknown > 0 ? ' terukur' : ''}';
    return Material(
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      color: AppColors.surface,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFCE7F3), AppColors.surface],
          ),
        ),
        child: InkWell(
          onTap: onTap,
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
                        color: Color(0xFFDB2777),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('File besar', style: theme.titleMedium),
                    ),
                    if (onTap != null) const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${page.images} gambar · ${page.videos} video',
                  style: theme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text('Ukuran media · $known', style: theme.bodyLarge),
                if (page.unknown > 0)
                  Text('${page.unknown} file tanpa data ukuran'),
                if (onTap != null)
                  Text(
                    page.partial
                        ? 'Akses terbatas · Urut dari terbesar'
                        : 'Semua media · Urut dari terbesar',
                  ),
                const SizedBox(height: 6),
                Text('Dipindai $stamp', style: theme.labelMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PageControls extends StatelessWidget {
  const _PageControls({required this.inventory, required this.page});
  final MediaInventory inventory;
  final InventoryPage page;

  @override
  Widget build(BuildContext context) {
    final end = page.offset + page.rows.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${page.offset + 1}–$end dari ${page.total} file',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (page.total > page.limit)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: inventory.busy || page.offset == 0
                    ? null
                    : () => inventory.turnPage(page.offset - page.limit),
                child: const Text('Sebelumnya'),
              ),
              TextButton(
                onPressed: inventory.busy || end >= page.total
                    ? null
                    : () => inventory.turnPage(end),
                child: const Text('Berikutnya'),
              ),
            ],
          ),
      ],
    );
  }
}

class _MediaRow extends StatelessWidget {
  const _MediaRow({
    required this.entry,
    required this.inventory,
    this.maskedNumber,
    this.onReturn,
  });
  final int? maskedNumber;
  final VoidCallback? onReturn;
  final MediaInventory inventory;
  final MediaEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final size = entry.size;
    final volume = entry.volume == 'external_primary'
        ? 'Internal'
        : entry.volume;
    final session = inventory.page?.session;
    final receipt = inventory.receiptFor(entry);
    final label = _decisionLabel(inventory.decisionFor(entry));
    return InkWell(
      onTap: entry.id == null || session == null || inventory.busy
          ? null
          : () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _MediaPreview(
                    inventory: inventory,
                    entry: entry,
                    session: session,
                  ),
                ),
              );
              onReturn?.call();
            },
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                entry.video ? Icons.videocam_rounded : Icons.image_rounded,
                color: AppColors.textSecondary,
                semanticLabel: entry.video ? 'Video' : 'Gambar',
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (maskedNumber != null)
                      Text('Media $maskedNumber', style: theme.titleMedium)
                    else ...[
                      Text(
                        entry.name ?? 'Tanpa nama',
                        style: theme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$volume · ${entry.folder ?? "Folder tidak diketahui"}',
                        style: theme.labelMedium,
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      size == null
                          ? 'Ukuran tidak diketahui'
                          : formatStorageBytes(size),
                      style: theme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (label != null) Text(label, style: theme.titleSmall),
                    if (receipt.flagged) ...[
                      Text(receipt.title),
                      Text(receipt.protection, style: theme.titleSmall),
                    ],
                    if (entry.favorite) const Text('Favorit Android'),
                  ],
                ),
              ),
              if (entry.id != null) const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
