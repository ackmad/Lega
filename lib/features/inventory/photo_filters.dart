part of 'inventory_results.dart';

void _openPhotos(
  BuildContext context,
  MediaInventory inventory,
  String session, {
  PhotoCategory category = PhotoCategory.all,
  PhotoSource source = PhotoSource.all,
}) {
  if (!inventory.allowed ||
      inventory.busy ||
      inventory.page?.session != session)
    return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _PhotoFilters(
        inventory: inventory,
        session: session,
        category: category,
        source: source,
      ),
    ),
  );
}

class _PhotoFilterButton extends StatelessWidget {
  const _PhotoFilterButton({
    required this.inventory,
    required this.session,
    required this.category,
  });
  final MediaInventory inventory;
  final String session;
  final PhotoCategory category;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Filter foto WhatsApp di ${category.label}',
    icon: const Icon(Icons.filter_alt_outlined),
    onPressed: () => _openPhotos(
      context,
      inventory,
      session,
      category: category,
      source: PhotoSource.whatsapp,
    ),
  );
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.inventory,
    required this.page,
    required this.counts,
    required this.category,
  });
  final MediaInventory inventory;
  final InventoryPage page;
  final PhotoCounts counts;
  final PhotoCategory category;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final receipts = category == PhotoCategory.receipts
        ? counts.receipts
        : null;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              receipts == null
                  ? const Color(0xFFEDE9FE)
                  : const Color(0xFFFFEDD5),
              AppColors.surface,
            ],
          ),
        ),
        child: InkWell(
          onTap: inventory.busy
              ? null
              : () => _openPhotos(
                  context,
                  inventory,
                  page.session,
                  category: category,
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
                      child: Icon(
                        receipts == null
                            ? Icons.screenshot_rounded
                            : Icons.receipt_long_rounded,
                        color: receipts == null
                            ? const Color(0xFF7C3AED)
                            : const Color(0xFFEA580C),
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                const SizedBox(height: 12),
                Text(category.label, style: text.titleMedium),
                const SizedBox(height: 4),
                if (receipts == null) ...[
                  Text('${counts.screenshots} gambar', style: text.labelMedium),
                  Text(
                    'Perkiraan dari nama dan folder',
                    style: text.labelMedium,
                  ),
                ] else ...[
                  Text(
                    '${receipts.likely} terindikasi · ${receipts.uncertain} meragukan',
                    style: text.labelMedium,
                  ),
                  Text(
                    '${receipts.failed} gagal dibaca · ${page.images - receipts.checked} belum diperiksa',
                    style: text.labelMedium,
                  ),
                ],
                if (page.partial) const Text('Akses terbatas'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _shortDate(DateTime day) => '${day.day}/${day.month}/${day.year}';

class _PhotoFilters extends StatefulWidget {
  const _PhotoFilters({
    required this.inventory,
    required this.session,
    required this.category,
    required this.source,
  });
  final MediaInventory inventory;
  final String session;
  final PhotoCategory category;
  final PhotoSource source;
  @override
  State<_PhotoFilters> createState() => _PhotoFiltersState();
}

class _PhotoFiltersState extends State<_PhotoFilters> {
  late PhotoCategory category = widget.category;
  late PhotoSource source = widget.source;
  PhotoDate date = PhotoDate.all;
  DateTimeRange? range;
  late Future<PhotoPage> result;
  int offset = 0;
  bool closed = false;
  late ReceiptCounts? previousCounts;

  @override
  void initState() {
    super.initState();
    previousCounts = widget.inventory.page?.photos?.receipts;
    widget.inventory.addListener(_changed);
    result = _read();
  }

  void _changed() {
    if (!widget.inventory.allowed ||
        widget.inventory.page?.session != widget.session)
      closed = true;
    final counts = widget.inventory.page?.photos?.receipts;
    if (!closed &&
        category == PhotoCategory.receipts &&
        previousCounts != counts) {
      offset = 0;
      result = _read();
    }
    previousCounts = counts;
    setState(() {});
  }

  @override
  void dispose() {
    widget.inventory.removeListener(_changed);
    super.dispose();
  }

  Future<PhotoPage> _read() {
    final first = date == PhotoDate.range ? range!.start : null;
    final last = date == PhotoDate.range ? range!.end : null;
    return widget.inventory.readPhotos(
      widget.session,
      category,
      source,
      date,
      offset: offset,
      start: first?.millisecondsSinceEpoch,
      end: last == null
          ? null
          : DateTime(
              last.year,
              last.month,
              last.day + 1,
            ).millisecondsSinceEpoch,
    );
  }

  void _load({
    int start = 0,
    PhotoCategory? group,
    PhotoSource? origin,
    PhotoDate? period,
  }) {
    if (closed) return;
    setState(() {
      offset = start;
      category = group ?? category;
      source = origin ?? source;
      date = period ?? date;
      result = _read();
    });
  }

  Future<void> _chooseRange() async {
    final chosen = await showDialog<DateTimeRange>(
      context: context,
      builder: (_) => _PhotoRangeDialog(initial: range),
    );
    if (!mounted || closed || chosen == null) return;
    range = chosen;
    _load(period: PhotoDate.range);
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    selected: selected,
    selectedColor: AppColors.heroMint,
    backgroundColor: AppColors.surface,
    label: Text(label, style: const TextStyle(color: AppColors.textOnPastel)),
    onSelected: (_) => onTap(),
  );

  Widget _filters() {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButton<PhotoCategory>(
          isExpanded: true,
          value: category,
          items: [
            for (final item in PhotoCategory.values)
              if ((item != PhotoCategory.duplicates ||
                      widget.inventory.page?.duplicates != null) &&
                  (item != PhotoCategory.similar ||
                      widget.inventory.page?.similar != null))
                DropdownMenuItem(value: item, child: Text(item.label)),
          ],
          onChanged: (value) => _load(group: value),
        ),
        const SizedBox(height: 10),
        if (category == PhotoCategory.receipts) ...[
          const Text(
            'Periksa sendiri gambar yang ditandai. Untuk gambar lain, buka pratinjau lalu pilih Periksa teks.',
          ),
          const SizedBox(height: 12),
        ],
        Text('Perkiraan sumber', style: theme.titleMedium),
        Wrap(
          spacing: 8,
          children: [
            for (final item in PhotoSource.values)
              _chip(item.label, source == item, () => _load(origin: item)),
          ],
        ),
        const SizedBox(height: 12),
        Text('Tanggal', style: theme.titleMedium),
        Wrap(
          spacing: 8,
          children: [
            _chip(
              'Semua tanggal',
              date == PhotoDate.all,
              () => _load(period: PhotoDate.all),
            ),
            _chip('Rentang khusus', date == PhotoDate.range, _chooseRange),
            _chip(
              'Tanpa tanggal',
              date == PhotoDate.unknown,
              () => _load(period: PhotoDate.unknown),
            ),
          ],
        ),
        if (date == PhotoDate.range)
          Text(
            '${_shortDate(range!.start)} – ${_shortDate(range!.end)}',
            style: theme.titleSmall,
          ),
        const SizedBox(height: 4),
        const Text(
          'Tanggal pengambilan dipakai jika tersedia. Jika kosong, tanggal perubahan dipakai.',
        ),
        if (widget.inventory.page?.partial == true)
          const Text('Hanya foto yang diizinkan Android.'),
        const SizedBox(height: 16),
      ],
    );
  }

  String _clue(String? hint) => switch (hint) {
    'both' => 'nama dan folder',
    'name' => 'nama file',
    _ => 'folder',
  };

  Widget _row(TaggedPhoto photo) {
    final stamp = photo.stamp;
    final day = stamp == null
        ? null
        : _shortDate(DateTime.fromMillisecondsSinceEpoch(stamp));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          day == null
              ? 'Tanggal tidak diketahui'
              : '${photo.dateKind == "taken" ? "Diambil" : "Diubah"} $day',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          photo.source == PhotoSource.unknown
              ? 'Sumber tidak diketahui'
              : '${photo.source.label} dari ${_clue(photo.sourceHint)}',
        ),
        if (photo.shotHint != null)
          Text(
            'Screenshot dari ${_clue(photo.shotHint)}${photo.screenShape ? " · PNG dengan proporsi layar" : ""}',
          ),
        _MediaRow(entry: photo.entry, inventory: widget.inventory),
      ],
    );
  }

  Widget _pages(PhotoPage data) {
    final end = data.offset + data.rows.length;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${data.offset + 1}–$end dari ${data.count} foto',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (data.count > data.limit) ...[
          TextButton(
            onPressed: offset > 0
                ? () => _load(start: offset - data.limit)
                : null,
            child: const Text('Sebelumnya'),
          ),
          TextButton(
            onPressed: end < data.count ? () => _load(start: end) : null,
            child: const Text('Berikutnya'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'Filter foto',
        style: Theme.of(context).textTheme.headlineSmall,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 636),
          child: closed
              ? const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Hasil ditutup. Periksa akses media di Beranda.'),
                )
              : FutureBuilder<PhotoPage>(
                  future: result,
                  builder: (context, snapshot) {
                    final data =
                        snapshot.connectionState == ConnectionState.done
                        ? snapshot.data
                        : null;
                    return ListView(
                      key: ValueKey((category, source, date, range, offset)),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                      children: [
                        _filters(),
                        if (snapshot.hasError) ...[
                          const Text(
                            'Daftar foto belum bisa dibaca. Periksa akses atau pindai ulang.',
                          ),
                          TextButton(
                            onPressed: () => _load(start: offset),
                            child: const Text('Coba lagi'),
                          ),
                        ] else if (data == null)
                          const Text('Membaca foto…')
                        else if (data.count == 0)
                          const Text(
                            'Tidak ada foto yang cocok dengan filter ini.',
                          )
                        else ...[
                          if (category == PhotoCategory.large)
                            const Text('Foto diurutkan dari ukuran terbesar.'),
                          _pages(data),
                          for (final photo in data.rows) _row(photo),
                          if (data.count > data.limit) _pages(data),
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

class _PhotoRangeDialog extends StatefulWidget {
  const _PhotoRangeDialog({this.initial});
  final DateTimeRange? initial;
  @override
  State<_PhotoRangeDialog> createState() => _PhotoRangeDialogState();
}

class _PhotoRangeDialogState extends State<_PhotoRangeDialog> {
  final form = GlobalKey<FormState>();
  DateTime? first, last;
  DateTime? _parse(String? input) {
    final match = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})$',
    ).firstMatch(input?.trim() ?? '');
    if (match == null) return null;
    final day = int.parse(match[1]!),
        month = int.parse(match[2]!),
        year = int.parse(match[3]!);
    final value = DateTime(year, month, day);
    return year > 0 &&
            value.year == year &&
            value.month == month &&
            value.day == day
        ? value
        : null;
  }

  Widget _field(String label, DateTime? initial, bool start) => TextFormField(
    initialValue: initial == null ? null : _shortDate(initial),
    keyboardType: TextInputType.datetime,
    decoration: InputDecoration(
      labelText: label,
      hintText: 'DD/MM/YYYY',
      errorMaxLines: 3,
    ),
    validator: (input) {
      final value = _parse(input);
      if (start) {
        first = value;
      } else {
        last = value;
      }
      if (value == null) return 'Masukkan tanggal yang valid.';
      if (!start && first != null && value.isBefore(first!))
        return 'Tanggal akhir mendahului tanggal awal.';
      return null;
    },
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Rentang khusus'),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Gunakan format hari/bulan/tahun, misalnya 01/03/2025. Kedua tanggal termasuk dalam hasil.',
          ),
          _field('Tanggal awal', widget.initial?.start, true),
          _field('Tanggal akhir', widget.initial?.end, false),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.textOnPastel),
        onPressed: () {
          if (form.currentState!.validate())
            Navigator.pop(context, DateTimeRange(start: first!, end: last!));
        },
        child: const Text('Terapkan'),
      ),
    ],
  );
}
