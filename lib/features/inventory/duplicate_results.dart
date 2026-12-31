part of 'inventory_results.dart';

class InventoryCards extends StatelessWidget {
  const InventoryCards({
    super.key,
    required this.page,
    required this.inventory,
    this.review = true,
  });

  final InventoryPage page;
  final MediaInventory inventory;
  final bool review;

  @override
  Widget build(BuildContext context) {
    final summary = page.duplicates;
    final similar = page.similar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CategoryGrid([
          if (summary != null)
            CategoryCard(
              CategoryStyle.duplicate,
              'Duplikat',
              [
                '${summary.groups} grup · ${summary.files} file',
                if (summary.files > 0)
                  'Total ${formatStorageBytes(summary.bytes)}',
                if (summary.failed + summary.skipped > 0)
                  'Pemeriksaan sebagian',
                if (page.partial) 'Akses terbatas',
              ],
              review: review,
              onTap: inventory.busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _DuplicatePage(
                          inventory: inventory,
                          session: page.session,
                          summary: summary,
                          partial: page.partial,
                        ),
                      ),
                    ),
            ),
          if (similar != null)
            _SimilarCard(
              inventory: inventory,
              session: page.session,
              summary: similar,
              partial: page.partial,
              review: review,
            ),
          if (page.photos case final counts?)
            for (final category in [
              PhotoCategory.screenshots,
              if (counts.receipts != null) PhotoCategory.receipts,
            ])
              _PhotoCard(
                category: category,
                inventory: inventory,
                page: page,
                counts: counts,
                review: review,
              ),
          InventorySummary(
            page: page,
            onTap: inventory.busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _LargeFiles(inventory, page.session),
                    ),
                  ),
          ),
          DocumentsCard(enabled: !inventory.busy),
        ]),
        if (page.photos case final counts?) ...[
          const SizedBox(height: 10),
          Panel(
            padding: 4,
            gradient: const LinearGradient(
              colors: [AppColors.safePill, AppColors.infoSurface],
            ),
            border: AppColors.mintBorder,
            child: SettingsRow(
              Icons.chat_bubble_rounded,
              'Foto WhatsApp',
              subtitle: '${counts.whatsapp} foto',
              onTap: inventory.busy
                  ? null
                  : () => _openPhotos(
                      context,
                      inventory,
                      page.session,
                      source: PhotoSource.whatsapp,
                    ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: inventory.busy
                  ? null
                  : () => _openPhotos(
                      context,
                      inventory,
                      page.session,
                      category: review
                          ? PhotoCategory.large
                          : PhotoCategory.all,
                    ),
              icon: const Icon(Icons.filter_list_rounded),
              label: const Text('Filter foto'),
            ),
          ),
        ],
        if (summary == null)
          const Text('Pindai ulang dari Beranda untuk memeriksa duplikat.'),
        if (similar == null && page.images > 0 && review)
          const Text(
            'Pindai ulang dari Beranda untuk membandingkan foto mirip.',
          ),
      ],
    );
  }
}

class _DuplicatePage extends StatefulWidget {
  const _DuplicatePage({
    required this.inventory,
    required this.session,
    required this.summary,
    required this.partial,
  });
  final MediaInventory inventory;
  final String session;
  final DuplicateSummary summary;
  final bool partial;

  @override
  State<_DuplicatePage> createState() => _DuplicatePageState();
}

class _DuplicatePageState extends State<_DuplicatePage> {
  int group = 0;
  int offset = 0;
  Future<DuplicateGroup>? result;

  @override
  void initState() {
    super.initState();
    if (widget.summary.groups > 0)
      result = widget.inventory.readDuplicates(widget.session, 0, 0);
  }

  void load(int index, int start) {
    setState(() {
      group = index;
      offset = start;
      result = widget.inventory.readDuplicates(widget.session, index, start);
    });
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      bottomNavigationBar: _ReviewDock(widget.inventory, widget.session),
      appBar: AppBar(
        actions: [
          if (widget.inventory.page?.photos != null)
            _PhotoFilterButton(
              inventory: widget.inventory,
              session: widget.session,
              category: PhotoCategory.duplicates,
            ),
        ],
        title: Text(
          'Duplikat',
          style: theme.headlineSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.inventory,
          builder: (context, _) {
            if (widget.inventory.page?.session != widget.session ||
                !widget.inventory.allowed) {
              return const Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'Hasil ini sudah ditutup. Kembali ke Hasil untuk memeriksa akses dan membuka data terbaru.',
                ),
              );
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 636),
                child: ListView(
                  key: ValueKey((group, offset)),
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                  children: [
                    const Panel(
                      color: AppColors.infoSurface,
                      padding: 12,
                      child: Text(
                        'Setiap grup berisi file dengan ukuran dan SHA-256 yang sama saat dipindai. Android dapat menyamarkan metadata. Periksa sendiri salinannya karena hanya data yang terbaca yang dibandingkan.',
                      ),
                    ),
                    if (widget.partial)
                      const Text('Cakupan terbatas pada media yang diizinkan.'),
                    if (summary.failed + summary.skipped > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.cautionSurface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (summary.failed > 0)
                              Text(
                                '${summary.failed} file gagal diverifikasi. Periksa akses atau pindai ulang.',
                                style: theme.bodyLarge,
                              ),
                            if (summary.skipped > 0)
                              Text(
                                '${summary.skipped} file dilewati karena ukurannya nol atau tidak diketahui.',
                                style: theme.bodyLarge,
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (summary.groups == 0)
                      Text(
                        'Belum ada grup terverifikasi.',
                        style: theme.titleMedium,
                      )
                    else
                      FutureBuilder<DuplicateGroup>(
                        key: ValueKey((group, offset)),
                        future: result,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Grup ini belum dapat dibaca. Periksa izin atau pindai ulang.',
                                ),
                                TextButton(
                                  onPressed: () => load(group, offset),
                                  child: const Text('Coba lagi'),
                                ),
                              ],
                            );
                          }
                          if (!snapshot.hasData)
                            return const Text('Membaca lokasi salinan…');
                          final data = snapshot.requireData;
                          final end = data.offset + data.rows.length;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Grup ${group + 1} dari ${summary.groups}',
                                style: theme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.verified_outlined,
                                    color: AppColors.safe,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${data.copies} salinan cocok · ${formatStorageBytes(data.size)} per file',
                                      style: theme.bodyLarge,
                                    ),
                                  ),
                                ],
                              ),
                              if (summary.groups > 1)
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed: group > 0
                                          ? () => load(group - 1, 0)
                                          : null,
                                      child: const Text('Grup sebelumnya'),
                                    ),
                                    TextButton(
                                      onPressed: group + 1 < summary.groups
                                          ? () => load(group + 1, 0)
                                          : null,
                                      child: const Text('Grup berikutnya'),
                                    ),
                                  ],
                                ),
                              if (data.copies > data.limit)
                                Text(
                                  'Salinan ${offset + 1}–$end dari ${data.copies}',
                                ),
                              for (final entry in data.rows)
                                _MediaRow(
                                  entry: entry,
                                  inventory: widget.inventory,
                                ),
                              if (data.copies > data.limit)
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed: offset > 0
                                          ? () =>
                                                load(group, offset - data.limit)
                                          : null,
                                      child: const Text('Salinan sebelumnya'),
                                    ),
                                    TextButton(
                                      onPressed: end < data.copies
                                          ? () => load(group, end)
                                          : null,
                                      child: const Text('Salinan berikutnya'),
                                    ),
                                  ],
                                ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
