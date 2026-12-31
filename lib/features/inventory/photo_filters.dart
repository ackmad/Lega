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
    required this.review,
    required this.category,
  });
  final MediaInventory inventory;
  final InventoryPage page;
  final PhotoCounts counts;
  final bool review;
  final PhotoCategory category;
  @override
  Widget build(BuildContext context) {
    final receipts = category == PhotoCategory.receipts
        ? counts.receipts
        : null;
    return CategoryCard(
      receipts == null ? CategoryStyle.screenshot : CategoryStyle.receipt,
      category.label,
      [
        if (receipts == null) ...[
          '${counts.screenshots} gambar',
          'Perkiraan dari nama dan folder',
        ] else ...[
          '${receipts.likely} terindikasi · ${receipts.uncertain} meragukan',
          '${receipts.failed} gagal dibaca · ${page.images - receipts.checked} belum diperiksa',
        ],
        if (page.partial) 'Akses terbatas',
      ],
      review: review,
      onTap: inventory.busy
          ? null
          : () => _openPhotos(
              context,
              inventory,
              page.session,
              category: category,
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
  bool searching = false;
  String query = '';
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

  Future<void> _advanced() async {
    final applied = await showModalBottomSheet<_FilterValues>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => _AdvancedFilters((source, date, range)),
    );
    if (!mounted || closed || applied == null) return;
    range = applied.$3;
    _load(origin: applied.$1, period: applied.$2);
  }

  Widget _filters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (searching && !widget.inventory.masked)
          TextField(
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              hintText: 'Cari nama di halaman ini',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: (text) =>
                setState(() => query = text.toLowerCase().trim()),
          ),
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
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Filter Lanjutan'),
              onPressed: _advanced,
            ),
            if (source != PhotoSource.all) StatusPill(source.label),
            if (source != PhotoSource.all || date != PhotoDate.all)
              TextButton(
                onPressed: () {
                  range = null;
                  _load(origin: PhotoSource.all, period: PhotoDate.all);
                },
                child: const Text('Reset filter'),
              ),
            if (date == PhotoDate.range)
              StatusPill(
                '${_shortDate(range!.start)} – ${_shortDate(range!.end)}',
              ),
            if (date == PhotoDate.unknown) const StatusPill('Tanpa tanggal'),
          ],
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
    bottomNavigationBar: _ReviewDock(widget.inventory, widget.session),
    appBar: AppBar(
      actions: [
        if (!closed && !widget.inventory.masked)
          IconButton(
            tooltip: searching ? 'Tutup pencarian' : 'Cari di halaman ini',
            onPressed: () => setState(() {
              searching = !searching;
              query = '';
            }),
            icon: Icon(searching ? Icons.close : Icons.search_rounded),
          ),
      ],
      title: Text(
        category == PhotoCategory.all && source == PhotoSource.whatsapp
            ? 'Foto WhatsApp'
            : category.label,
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
                    final matches = data?.rows.where(
                      (photo) =>
                          widget.inventory.masked ||
                          query.isEmpty ||
                          (photo.entry.name ?? '').toLowerCase().contains(
                            query,
                          ),
                    );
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
                          if (matches!.isEmpty)
                            const Text(
                              'Tidak ada nama yang cocok di halaman ini.',
                            ),
                          for (final photo in matches) _row(photo),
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

typedef _FilterValues = (PhotoSource, PhotoDate, DateTimeRange?);

class _AdvancedFilters extends StatefulWidget {
  const _AdvancedFilters(this.initial);
  final _FilterValues initial;
  @override
  State<_AdvancedFilters> createState() => _AdvancedFiltersState();
}

class _AdvancedFiltersState extends State<_AdvancedFilters> {
  late PhotoSource source = widget.initial.$1;
  late PhotoDate date = widget.initial.$2;
  late DateTimeRange? range = widget.initial.$3;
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Filter Lanjutan', style: theme.titleMedium),
                  ),
                  IconButton(
                    tooltip: 'Tutup filter',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Text('Perkiraan sumber', style: theme.titleSmall),
              Wrap(
                spacing: 8,
                children: [
                  for (final value in PhotoSource.values)
                    ChoiceChip(
                      label: Text(value.label),
                      selected: source == value,
                      onSelected: (_) => setState(() => source = value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Tanggal', style: theme.titleSmall),
              Wrap(
                spacing: 8,
                children: [
                  for (final value in PhotoDate.values)
                    ChoiceChip(
                      label: Text(switch (value) {
                        PhotoDate.all => 'Semua tanggal',
                        PhotoDate.range => 'Rentang khusus',
                        PhotoDate.unknown => 'Tanpa tanggal',
                      }),
                      selected: date == value,
                      onSelected: (_) => setState(() => date = value),
                    ),
                ],
              ),
              if (date == PhotoDate.range) ...[
                _field('Tanggal awal', range?.start, true),
                _field('Tanggal akhir', range?.end, false),
                const SizedBox(height: 8),
                const Text(
                  'Gunakan format DD/MM/YYYY. Kedua tanggal termasuk dalam hasil.',
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Tanggal pengambilan dipakai jika tersedia. Jika kosong, tanggal perubahan dipakai.',
                style: theme.labelMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() {
                      source = PhotoSource.all;
                      date = PhotoDate.all;
                      range = null;
                    }),
                    child: const Text('Reset'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (!form.currentState!.validate()) return;
                      Navigator.pop<_FilterValues>(context, (
                        source,
                        date,
                        date == PhotoDate.range
                            ? DateTimeRange(start: first!, end: last!)
                            : null,
                      ));
                    },
                    child: const Text('Terapkan'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
