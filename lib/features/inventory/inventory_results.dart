import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/android_app_service.dart';
import '../../core/app_theme.dart';
import '../../core/pastel.dart';
import '../../core/storage_stats.dart';
import '../documents/documents.dart';
import 'media_inventory.dart';
import 'scan_stages.dart';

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
          key: ValueKey((page?.session, scanning, onOpenScan == null)),
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scanning && onOpenScan == null)
                  _ScanHeader(inventory: inventory)
                else
                  BrandHeader(
                    title: scanning && onOpenScan == null
                        ? 'Pemindaian'
                        : 'Hasil pindai',
                    actions: [
                      if (!scanning && inventory.allowed && page != null)
                        IconButton(
                          tooltip: 'Pindai ulang',
                          onPressed: inventory.busy ? null : onScan,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                    ],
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
                      _ReviewButton(inventory, page.session),
                      const SizedBox(height: 12),
                    ],
                    _ResultsSummary(page),
                    const SizedBox(height: 14),
                    Text('Kategori Kandidat', style: theme.titleMedium),
                    const SizedBox(height: 10),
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
                    ],
                  ],
                ],
              ],
            ),
            if (!inventory.running && page != null && page.total > 0) ...[
              ..._mediaRows(inventory, page),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewButton extends StatelessWidget {
  const _ReviewButton(this.inventory, this.session);
  final MediaInventory inventory;
  final String session;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.checklist_rounded),
    label: const Text('Tinjau pilihan'),
    onPressed:
        !inventory.canReviewSession(session) ||
            inventory.loading ||
            inventory.submitting ||
            (inventory.running && !inventory.stageReviewAvailable) ||
            !inventory.allowed ||
            inventory.selectedFor(session) == 0
        ? null
        : () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  _SelectionReview(inventory: inventory, session: session),
            ),
          ),
  );
}

class _ReviewDock extends StatelessWidget {
  const _ReviewDock(this.inventory, this.session);
  final MediaInventory inventory;
  final String session;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: inventory,
    builder: (context, _) {
      if (!inventory.allowed ||
          !inventory.canReviewSession(session) ||
          inventory.selectedFor(session) == 0)
        return const SizedBox.shrink();
      return Material(
        color: AppColors.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  '${inventory.selectedFor(session)} terpilih',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                _ReviewButton(inventory, session),
              ],
            ),
          ),
        ),
      );
    },
  );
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
    return ScanBanner(
      title: _scanTitle(inventory),
      paused: inventory.paused,
      detail: current == null ? '' : '${current.processed} media diperiksa',
      action: TextButton(
        onPressed: onOpen,
        child: Text(inventory.running ? 'Buka Pemindaian' : 'Tinjau progres'),
      ),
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

  void _openSimilar(BuildContext context, ScanProgress progress) {
    final card = _SimilarCard(
      inventory: inventory,
      session: progress.session,
      summary: SimilarSummary({
        'pairs': progress.visualPairs!,
        'total': progress.visualTotal!,
        'failed': progress.visualFailed,
        'skipped': progress.visualSkipped,
      }),
      partial: false,
      review: true,
    );
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _SimilarPage(card: card)));
  }

  @override
  Widget build(BuildContext context) {
    final current = inventory.progress;
    final stages = ScanStages(current, paused: inventory.paused);
    final counts = current?.counts;
    final fraction = counts == null || counts.$2 <= 0
        ? null
        : counts.$1 / counts.$2;
    final lowBattery = current?.pauseReason == 'low_battery';
    final status = inventory.pendingAction == ScanAction.pause
        ? 'Menyimpan progres…'
        : inventory.pendingAction == ScanAction.cancel
        ? 'Membatalkan…'
        : inventory.paused
        ? (lowBattery ? 'Dijeda · Baterai rendah' : 'Dijeda')
        : inventory.publishing
        ? 'Memeriksa hasil…'
        : stages.activeIndex == null
        ? current?.title ?? 'Menyiapkan pemindaian'
        : 'Sedang memindai…';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          stages.activeLabel,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        ScanVisual(
          value: fraction,
          paused: inventory.paused,
          active:
              !inventory.publishing &&
              current?.ready != true &&
              inventory.pendingAction == null,
          processed: current?.processed ?? 0,
          status: status,
          countLabel: counts == null
              ? '${formatScanCount(current?.processed ?? 0)} file diperiksa'
              : '${formatScanCount(counts.$1)} / ${formatScanCount(counts.$2)} ${counts.$3}',
        ),
        if (current?.stage == 'receipts') ...[
          const SizedBox(height: 8),
          const Text(
            'Tahap ini lebih lama karena membaca teks struk secara offline. Progres tersimpan otomatis.',
            textAlign: TextAlign.center,
          ),
        ],
        if (counts == null && !inventory.publishing)
          const Text('Total belum diketahui', textAlign: TextAlign.center),
        if (current != null && !inventory.paused && !inventory.publishing) ...[
          Center(
            child: ScanItemLabel(
              masked: current.masked || inventory.backgroundServiceActive,
              item: current.item,
            ),
          ),
          if ((current.skipped ?? 0) > 0)
            Text(
              '${formatScanCount(current.skipped!)} dilewati',
              textAlign: TextAlign.center,
            ),
          if (current.reused > 0)
            Text(
              'Metadata ${current.reused} file masih sesuai.',
              textAlign: TextAlign.center,
            ),
        ],
        const SizedBox(height: 12),
        for (final (index, stage) in stages.rows.indexed) ...[
          _ScanStageCard(
            number: index + 1,
            stage: stage,
            pauseReason: lowBattery ? 'Baterai rendah' : null,
            canReview:
                index < 2 &&
                current != null &&
                inventory.stageReviewAvailable &&
                stage.state == ScanStageState.complete,
            onReview: () => _openSimilar(context, current!),
          ),
          const SizedBox(height: 8),
        ],
        if (!inventory.publishing) ...[
          const SizedBox(height: 8),
          if (inventory.paused)
            ScanButton(inventory: inventory, onScan: onScan)
          else
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.infoText,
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
          Text(
            lowBattery && inventory.paused
                ? 'Sambungkan pengisi daya untuk melanjutkan.'
                : 'Progres disimpan otomatis saat dijeda.',
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

class _ScanStageCard extends StatelessWidget {
  const _ScanStageCard({
    required this.number,
    required this.stage,
    required this.pauseReason,
    required this.canReview,
    required this.onReview,
  });

  final int number;
  final ScanStageView stage;
  final String? pauseReason;
  final bool canReview;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final state = stage.state;
    final (icon, color, label) = switch (state) {
      ScanStageState.complete => (
        Icons.check_circle_rounded,
        AppColors.safe,
        'Selesai',
      ),
      ScanStageState.active => (
        Icons.sync_rounded,
        AppColors.teal,
        'Sedang berjalan',
      ),
      ScanStageState.paused => (
        Icons.pause_circle_rounded,
        const Color(0xFFD97706),
        pauseReason ?? 'Dijeda',
      ),
      ScanStageState.waiting => (
        Icons.radio_button_unchecked_rounded,
        AppColors.textSecondaryAccessible,
        'Menunggu',
      ),
    };
    return Semantics(
      container: true,
      child: Panel(
        color: state == ScanStageState.active
            ? AppColors.infoSurface
            : AppColors.surface,
        border: state == ScanStageState.active
            ? AppColors.teal
            : AppColors.border,
        padding: 12,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$number. ${stage.label}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(label, style: TextStyle(color: color)),
                      if (state == ScanStageState.complete ||
                          state == ScanStageState.waiting)
                        if (stage.detail case final detail?) Text(detail),
                    ],
                  ),
                ),
                if (state == ScanStageState.active)
                  if (MediaQuery.disableAnimationsOf(context))
                    const Icon(
                      Icons.sync_rounded,
                      size: 18,
                      color: AppColors.teal,
                    )
                  else
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
              ],
            ),
            if (canReview)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onReview,
                  child: const Text('Tinjau hasil →'),
                ),
              )
            else if (state == ScanStageState.complete)
              const Text(
                'Hasil tersedia setelah pencocokan atau verifikasi selesai.',
              ),
          ],
        ),
      ),
    );
  }
}

class _ScanHeader extends StatelessWidget {
  const _ScanHeader({required this.inventory});
  final MediaInventory inventory;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Lega', style: Theme.of(context).textTheme.headlineSmall),
              const Icon(Icons.eco_rounded, size: 20, color: AppColors.safe),
              const StatusPill('100% Offline'),
            ],
          ),
          TextButton(
            onPressed: inventory.canStop ? inventory.cancel : null,
            child: const Text('Batal'),
          ),
        ],
      ),
      Text('Pemindaian', style: Theme.of(context).textTheme.titleLarge),
    ],
  );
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
        backgroundColor: AppColors.infoText,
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

class _ResultsSummary extends StatelessWidget {
  const _ResultsSummary(this.page);
  final InventoryPage page;
  @override
  Widget build(BuildContext context) {
    final time = page.finished;
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${time.day}/${time.month}/${time.year} · ${two(time.hour)}.${two(time.minute)}';
    return Panel(
      hero: true,
      padding: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dipindai $stamp',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 6),
          Text(
            '${page.total} media diperiksa',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text('${page.images} gambar · ${page.videos} video'),
          if (page.unknown > 0) Text('${page.unknown} file tanpa data ukuran'),
          const SizedBox(height: 10),
          const StatusPill(
            'Tidak ada pilihan otomatis',
            icon: Icons.verified_user_outlined,
          ),
        ],
      ),
    );
  }
}

class InventorySummary extends StatelessWidget {
  const InventorySummary({super.key, required this.page, this.onTap});
  final InventoryPage page;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final known = page.unknown == page.total && page.total > 0
        ? 'Ukuran belum tersedia'
        : '${formatStorageBytes(page.bytes)}${page.unknown > 0 ? ' terukur' : ''}';
    return CategoryCard(CategoryStyle.large, 'File besar', [
      'Ukuran media · $known',
      'Urut dari terbesar',
    ], onTap: onTap);
  }
}

class _LargeFiles extends StatelessWidget {
  const _LargeFiles(this.inventory, this.session);
  final MediaInventory inventory;
  final String session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('File besar')),
    bottomNavigationBar: _ReviewDock(inventory, session),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 636),
          child: ListenableBuilder(
            listenable: inventory,
            builder: (context, _) {
              final page = inventory.page;
              if (!inventory.allowed || page == null || page.session != session)
                return const Text(
                  'Hasil ditutup. Periksa akses media di Beranda.',
                );
              return ListView(
                key: ValueKey(page.offset),
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  const Panel(
                    color: AppColors.infoSurface,
                    child: Text(
                      'Foto dan video diurutkan dari yang terbesar. File tanpa ukuran ada di akhir.',
                    ),
                  ),
                  if (page.photos != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: inventory.busy
                            ? null
                            : () => _openPhotos(
                                context,
                                inventory,
                                session,
                                category: PhotoCategory.large,
                              ),
                        label: const Text('Filter foto'),
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ),
                  if (page.total == 0)
                    const Text('Tidak ada media dalam cakupan ini.')
                  else ...[
                    _PageControls(inventory: inventory, page: page),
                    ..._mediaRows(inventory, page),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

Iterable<Widget> _mediaRows(
  MediaInventory inventory,
  InventoryPage page,
) sync* {
  for (final (index, entry) in page.rows.indexed) {
    yield _MediaRow(
      entry: entry,
      inventory: inventory,
      maskedNumber: inventory.masked ? page.offset + index + 1 : null,
    );
  }
  if (page.total > page.limit)
    yield _PageControls(inventory: inventory, page: page);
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
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Panel(
          padding: 12,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: entry.video ? AppColors.peach : AppColors.infoSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  entry.video ? Icons.videocam_rounded : Icons.image_rounded,
                  color: entry.video ? AppColors.caution : AppColors.infoText,
                  semanticLabel: entry.video ? 'Video' : 'Gambar',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (maskedNumber != null || inventory.masked)
                      Text(
                        maskedNumber == null
                            ? 'Media disamarkan'
                            : 'Media $maskedNumber',
                        style: theme.titleMedium,
                      )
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
                    if (label != null) StatusPill(label),
                    if (receipt.flagged) ...[
                      Text(receipt.title),
                      Text(receipt.protection, style: theme.titleSmall),
                    ],
                    if (entry.favorite)
                      const StatusPill(
                        'Favorit Android',
                        caution: true,
                        icon: Icons.star_rounded,
                      ),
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
