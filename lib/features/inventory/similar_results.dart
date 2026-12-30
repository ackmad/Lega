part of 'inventory_results.dart';

class _SimilarCard extends StatelessWidget {
  const _SimilarCard({
    required this.inventory,
    required this.session,
    required this.summary,
    required this.partial,
  });
  final MediaInventory inventory;
  final String session;
  final SimilarSummary summary;
  final bool partial;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFD1FAE5), AppColors.surface],
          ),
        ),
        child: InkWell(
          onTap: inventory.busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _SimilarPage(card: this),
                  ),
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
                        Icons.compare_rounded,
                        color: AppColors.safe,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Foto mirip', style: text.titleMedium),
                const SizedBox(height: 4),
                Text('${summary.pairs} pasangan', style: text.labelMedium),
                Text('Bandingkan foto', style: text.labelMedium),
                if (summary.failed + summary.skipped > 0)
                  const Text('Pemeriksaan sebagian'),
                if (partial) const Text('Akses terbatas'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SimilarPage extends StatefulWidget {
  const _SimilarPage({required this.card});
  final _SimilarCard card;
  @override
  State<_SimilarPage> createState() => _SimilarPageState();
}

class _SimilarPageState extends State<_SimilarPage> {
  MediaInventory get inventory => widget.card.inventory;
  int index = 0;
  SimilarPair? pair;
  bool loading = false;
  bool closed = false;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    inventory.addListener(_changed);
    if (widget.card.summary.pairs > 0) _load(0);
  }

  void _forget() {
    for (final photo in pair?.photos ?? const <SimilarPhoto>[]) {
      if (photo.preview case final bytes?) MemoryImage(bytes).evict();
    }
    pair = null;
  }

  void _changed() {
    if (!inventory.allowed || inventory.page?.session != widget.card.session) {
      _forget();
      closed = true;
    }
    setState(() {});
  }

  @override
  void dispose() {
    inventory.removeListener(_changed);
    _forget();
    super.dispose();
  }

  Future<void> _load(int next) async {
    if (loading || closed) return;
    setState(() {
      _forget();
      index = next;
      loading = true;
      failed = false;
    });
    try {
      final result = await inventory.readSimilar(widget.card.session, next);
      if (mounted && !closed) pair = result;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _photo(SimilarPhoto photo, String label) {
    final bytes = photo.preview;
    const unavailable = Center(
      child: Icon(
        Icons.broken_image_outlined,
        semanticLabel: 'Pratinjau tidak tersedia',
      ),
    );
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: ColoredBox(
              color: AppColors.safeSurface,
              child: AspectRatio(
                aspectRatio: 0.82,
                child: bytes == null || bytes.isEmpty
                    ? unavailable
                    : InteractiveViewer(
                        maxScale: 5,
                        child: Image.memory(
                          bytes,
                          fit: BoxFit.contain,
                          semanticLabel: label,
                          errorBuilder: (_, _, _) => unavailable,
                        ),
                      ),
              ),
            ),
          ),
          if ((photo.width ?? 0) > 0 && (photo.height ?? 0) > 0)
            Text(
              '${photo.width} × ${photo.height} px',
              style: Theme.of(context).textTheme.labelMedium,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final summary = widget.card.summary;
    final current = pair;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (!closed && inventory.page?.photos != null)
            _PhotoFilterButton(
              inventory: inventory,
              session: widget.card.session,
              category: PhotoCategory.similar,
            ),
        ],
        title: Text(
          'Foto mirip',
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
            child: SingleChildScrollView(
              key: ValueKey(index),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (closed)
                    const Text(
                      'Perbandingan ditutup. Kembali ke Hasil untuk memeriksa akses.',
                    )
                  else ...[
                    if (widget.card.partial)
                      const Text('Hanya foto yang diizinkan Android.'),
                    if (summary.pairs == 0)
                      const Text(
                        'Tidak ada pasangan pada gambar yang berhasil dibandingkan.',
                      )
                    else ...[
                      Text(
                        'Pasangan ${index + 1} dari ${summary.pairs}',
                        style: theme.titleMedium,
                      ),
                      if (summary.pairs > 1)
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: loading || index == 0
                                  ? null
                                  : () => _load(index - 1),
                              child: const Text('Sebelumnya'),
                            ),
                            TextButton(
                              onPressed: loading || index + 1 >= summary.pairs
                                  ? null
                                  : () => _load(index + 1),
                              child: const Text('Berikutnya'),
                            ),
                          ],
                        ),
                      if (loading)
                        const Text('Membaca dua foto…')
                      else if (failed) ...[
                        const Text(
                          'Foto tidak bisa dibuka. Periksa izin atau pindai ulang jika ada perubahan.',
                        ),
                        TextButton(
                          onPressed: () => _load(index),
                          child: const Text('Coba lagi'),
                        ),
                      ] else if (current != null) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text('Acuan', style: theme.titleMedium),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Pembanding',
                                style: theme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _photo(current.photos.first, 'Acuan'),
                            const SizedBox(width: 12),
                            _photo(current.photos.last, 'Pembanding'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${current.distance <= 4 ? "Pola sangat mirip" : "Pola mirip"} · ${current.distance} dari 64 bit berbeda',
                          style: theme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Perbesar tiap foto dengan dua jari. Ketuk nama file untuk meninjau atau menyimpan foto. Keduanya boleh disimpan.',
                        ),
                        for (final (i, photo) in current.photos.indexed) ...[
                          const SizedBox(height: 12),
                          Text(
                            i == 0 ? 'Foto acuan' : 'Foto pembanding',
                            style: theme.labelMedium,
                          ),
                          _MediaRow(entry: photo.entry, inventory: inventory),
                        ],
                      ],
                    ],
                    const SizedBox(height: 16),
                    if (summary.failed > 0)
                      Text('${summary.failed} gambar gagal dibaca.'),
                    if (summary.skipped > 0)
                      Text(
                        '${summary.skipped} gambar dilewati karena kontras rendah.',
                      ),
                    const Text(
                      'Pola terang dan gelap yang mirip bisa berasal dari foto berbeda. Perhatikan ekspresi dan detail kecil. Foto acuan bisa muncul di beberapa pasangan.',
                    ),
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
