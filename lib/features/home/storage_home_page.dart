import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/android_app_service.dart';
import '../../core/app_theme.dart';
import '../../core/pastel.dart';
import '../../core/storage_stats.dart';
import '../cache_apps/cache_apps_page.dart';
import '../documents/documents.dart';
import '../inventory/inventory_results.dart';
import '../inventory/media_inventory.dart';

class StorageHomePage extends StatefulWidget {
  const StorageHomePage({
    super.key,
    this.service = const StorageStatsService(),
    this.appService = const AndroidAppService(),
  });

  final StorageStatsService service;
  final AndroidAppService appService;

  @override
  State<StorageHomePage> createState() => _StorageHomePageState();
}

class _StorageHomePageState extends State<StorageHomePage>
    with WidgetsBindingObserver {
  late final _inventory = MediaInventory(
    appService: widget.appService,
    onHome: _returnHome,
  );
  void _returnHome() {
    if (!mounted) return;
    setState(() {
      _selectedDestination = 0;
      _showScan = false;
    });
  }

  late final StreamSubscription<String> _controls;
  bool _showScan = false;
  bool _background = false;
  StorageStats? _stats;
  bool _isLoading = true;
  bool _hasReadError = false;
  MediaAccess _mediaAccess = MediaAccess.unknown;
  bool _isAccessLoading = true;
  bool _pendingSystemSettings = false;
  bool _pendingNotificationPermission = false;
  Map<String, Object?>? _pendingScanLaunch;
  int _selectedDestination = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inventory.addListener(_onInventoryChange);
    widget.appService.setScanLaunchHandler(_onScanLaunch);
    _controls = widget.appService.scanControls.listen((source) {
      if (source == 'media' && !_background)
        unawaited(_inventory.openBackgroundScan());
    });
    _readStorageStats();
    _readMediaAccess();
    _consumeScanLaunch();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.appService.setScanLaunchHandler(null);
    _controls.cancel();
    _inventory.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _background = true;
      if (!_pendingNotificationPermission) {
        _inventory.setAccess(MediaAccess.unknown);
      }
    }
    if (state == AppLifecycleState.resumed &&
        !_background &&
        _inventory.paused &&
        !_pendingNotificationPermission) {
      unawaited(_inventory.openBackgroundScan());
    }
    if (state == AppLifecycleState.resumed &&
        (_pendingSystemSettings || _background)) {
      _background = false;
      _pendingSystemSettings = false;
      _readStorageStats();
      _readMediaAccess();
      _takePendingScanLaunch();
    }
  }

  String? _measuredOperation;
  void _onInventoryChange() {
    final operation = _inventory.report?.operation;
    if (operation != null && operation != _measuredOperation && !_background) {
      _measuredOperation = operation;
      _readStorageStats();
    } else {
      setState(() {});
    }
    unawaited(_takePendingScanLaunch());
  }

  void _openScan() => setState(() {
    _showScan = true;
    _selectedDestination = 1;
  });

  Future<void> _readStorageStats() async {
    setState(() {
      _isLoading = true;
      _hasReadError = false;
    });

    try {
      final stats = await widget.service.read();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _hasReadError = true;
        _isLoading = false;
      });
    }
  }

  Future<void> _readMediaAccess() async {
    try {
      final access = await widget.appService.getMediaAccess();
      if (!mounted) return;
      if (!_background) _inventory.setAccess(access);
      setState(() {
        _mediaAccess = access;
        _isAccessLoading = false;
      });
      _takePendingScanLaunch();
    } on Exception {
      if (!mounted) return;
      _inventory.setAccess(MediaAccess.unknown);
      setState(() {
        _mediaAccess = MediaAccess.unknown;
        _isAccessLoading = false;
      });
    }
  }

  Future<void> _consumeScanLaunch() async {
    try {
      final launch = await widget.appService.consumeScanLaunch();
      if (launch != null) await _onScanLaunch(launch);
    } on Exception {
      // The notification payload is optional; SQLite remains the recovery source.
    } on TypeError {
      // A malformed optional payload must not prevent the ordinary home flow.
    }
  }

  Future<void> _onScanLaunch(Map<String, Object?> launch) async {
    final source = launch['source'];
    if (source != 'media' && source != 'documents') return;
    if (source == 'documents' && launch['session'] is! String) return;
    _pendingScanLaunch = launch;
    await _takePendingScanLaunch();
    try {
      await widget.appService.acknowledgeScanLaunch(launch);
    } on Exception {
      // A process restart will consume the intent again and reload its checkpoint.
    }
  }

  Future<void> _takePendingScanLaunch() async {
    final launch = _pendingScanLaunch;
    if (launch == null || !mounted || _background) return;
    if (launch['source'] == 'media' && _isAccessLoading) return;
    _pendingScanLaunch = null;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (launch['source'] == 'media') {
      _openScan();
      unawaited(_inventory.openBackgroundScan());
    } else {
      unawaited(openLocalDocumentScan(context, launch['session'] as String));
    }
  }

  Future<void> _startMediaScan() async {
    if (_pendingNotificationPermission ||
        !_inventory.allowed ||
        _inventory.busy)
      return;
    _openScan();
    _pendingNotificationPermission = true;
    var backgroundAllowed = false;
    try {
      backgroundAllowed = await widget.appService
          .requestScanNotificationAccess();
    } on Exception {
      backgroundAllowed = false;
    } finally {
      _pendingNotificationPermission = false;
    }
    if (mounted && !_background)
      await _inventory.scan(backgroundAllowed: backgroundAllowed);
  }

  Future<void> _requestMediaAccess() async {
    _pendingSystemSettings = true;
    _inventory.setAccess(MediaAccess.unknown);
    setState(() => _isAccessLoading = true);
    try {
      final access = await widget.appService.requestMediaAccess();
      if (!mounted) return;
      if (!_background) _inventory.setAccess(access);
      setState(() {
        _mediaAccess = access;
        _isAccessLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isAccessLoading = false;
      });
      _showMessage('Status izin media belum dapat diperiksa.');
      _readMediaAccess();
    }
  }

  Future<void> _openSystemSettings(Future<bool> Function() open) async {
    try {
      final opened = await open();
      if (!mounted) return;
      if (opened) {
        _pendingSystemSettings = true;
      } else {
        _showMessage('Pengaturan Android tidak dapat dibuka.');
      }
    } on Exception {
      if (mounted) _showMessage('Pengaturan Android tidak dapat dibuka.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final destinations = <Widget>[
      _homeContent(context),
      InventoryResults(
        inventory: _inventory,
        onHome: _returnHome,
        onScan: _startMediaScan,
        onOpenScan: _showScan ? null : _openScan,
      ),
      _settingsContent(context),
    ];

    return Scaffold(
      body: SafeArea(child: destinations[_selectedDestination]),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x140F172A),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: NavigationBar(
                  selectedIndex: _selectedDestination,
                  onDestinationSelected: (index) {
                    setState(() {
                      _selectedDestination = index;
                      _showScan = false;
                    });
                  },
                  height: 64,
                  animationDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Beranda',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.photo_library_outlined),
                      selectedIcon: Icon(Icons.photo_library_rounded),
                      label: 'Hasil',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings_rounded),
                      label: 'Pengaturan',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _homeContent(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return ListView(
      key: const PageStorageKey<String>('storage-home'),
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
      children: [
        Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BrandHeader(
                  actions: [
                    IconButton(
                      tooltip: 'Perbarui kapasitas',
                      onPressed: _isLoading ? null : _readStorageStats,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'Buka pengaturan',
                      onPressed: () => setState(() {
                        _selectedDestination = 2;
                        _showScan = false;
                      }),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _heroCard(context),
                if (_hasReadError) ...[
                  const SizedBox(height: 12),
                  _errorNotice(context, hasPreviousMeasurement: _stats != null),
                ],
                if (_mediaAccess != MediaAccess.full) ...[
                  const SizedBox(height: 12),
                  _mediaAccessCard(context),
                ],
                if (_inventory.allowed &&
                    (_inventory.running || _inventory.paused)) ...[
                  const SizedBox(height: 12),
                  MediaScanStatus(inventory: _inventory, onOpen: _openScan),
                ],
                const DocumentScanStatus(),
                const SizedBox(height: 18),
                Text(
                  'Kategori Pembersihan',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                if (_inventory.allowed && _inventory.page != null)
                  InventoryCards(
                    page: _inventory.page!,
                    inventory: _inventory,
                    review: false,
                  )
                else
                  CategoryGrid([
                    for (final item in const [
                      (CategoryStyle.duplicate, 'Duplikat'),
                      (CategoryStyle.similar, 'Foto mirip'),
                      (CategoryStyle.screenshot, 'Screenshot'),
                      (CategoryStyle.receipt, 'Bukti transfer'),
                      (CategoryStyle.large, 'File besar'),
                    ])
                      CategoryCard(item.$1, item.$2, [
                        _inventory.running
                            ? 'Sedang dipindai'
                            : _inventory.allowed
                            ? 'Belum dipindai'
                            : 'Perlu izin media',
                      ]),
                    DocumentsCard(enabled: !_inventory.busy),
                  ]),
                const SizedBox(height: 12),
                _cacheSettingsCard(context),
                if (_isLoading && _stats != null) ...[
                  const SizedBox(height: 10),
                  _refreshStatus(context),
                ],
                if (_stats case final stats?) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Penyimpanan',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  _capacityMetrics(context, stats, textScale),
                  const SizedBox(height: 8),
                  Text(
                    'Ruang bebas volume dapat berbeda dari ruang yang tersedia untuk aplikasi karena cadangan sistem.',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 14),
                  _measurementDetails(context, stats),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _settingsContent(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
      children: [
        Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandHeader(title: 'Pengaturan'),
                const SizedBox(height: 18),
                Text(
                  'Privasi & Akses',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                _mediaAccessCard(context),
                const SizedBox(height: 10),
                Panel(
                  padding: 6,
                  child: Column(
                    children: [
                      SettingsRow(
                        Icons.notifications_outlined,
                        'Izin notifikasi pemindaian',
                        subtitle: 'Atur notifikasi progres di Android.',
                        onTap: () => _openSystemSettings(
                          widget.appService.openNotificationSettings,
                        ),
                      ),
                      const Divider(height: 1),
                      DocumentsCard(enabled: !_inventory.busy, settings: true),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Preferensi & Data',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                ProtectionSettings(inventory: _inventory),
                const SizedBox(height: 18),
                Text('Sistem', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                _cacheSettingsCard(context),
                const SizedBox(height: 22),
                Center(
                  child: Column(
                    children: [
                      Image.asset(
                        'assets/branding/logo_horizontal.png',
                        width: 124,
                        height: 40,
                        fit: BoxFit.contain,
                        semanticLabel: 'Logo Lega Pembersih Memori',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Versi 2.2.0+5 · Android 11+ · 100% Lokal',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _mediaAccessCard(BuildContext context) {
    final title = switch (_mediaAccess) {
      MediaAccess.full => 'Izin foto & video aktif',
      MediaAccess.partial => 'Akses media terbatas',
      MediaAccess.denied => 'Izin media belum diberikan',
      MediaAccess.unknown =>
        _isAccessLoading
            ? 'Memeriksa izin media'
            : 'Status izin belum diketahui',
    };
    final message = switch (_mediaAccess) {
      MediaAccess.full =>
        'Pemindaian hanya membaca informasi gambar dan video. File asli tetap utuh.',
      MediaAccess.partial =>
        'Android memberi akses ke sebagian media. Tinjau kembali izin bila Anda ingin memilih cakupan yang lebih luas.',
      MediaAccess.denied =>
        'Kapasitas tetap dapat dilihat. Izin diperlukan sebelum foto dan video dapat ditinjau.',
      MediaAccess.unknown =>
        'Kapasitas tetap tersedia walau status izin media belum dapat diperiksa.',
    };
    final iconColor = switch (_mediaAccess) {
      MediaAccess.full => AppColors.safe,
      MediaAccess.partial => AppColors.caution,
      MediaAccess.denied => AppColors.info,
      MediaAccess.unknown => AppColors.textSecondary,
    };
    final icon = switch (_mediaAccess) {
      MediaAccess.full => Icons.verified_user_outlined,
      MediaAccess.partial => Icons.photo_library_outlined,
      MediaAccess.denied => Icons.lock_outline_rounded,
      MediaAccess.unknown => Icons.help_outline_rounded,
    };

    return _ActionCard(
      icon: icon,
      iconColor: iconColor,
      actionIcon: Icons.security_rounded,
      title: title,
      message: message,
      actionLabel: _mediaAccess == MediaAccess.full
          ? 'Pengaturan izin'
          : 'Tinjau izin',
      onPressed: _isAccessLoading
          ? null
          : _mediaAccess == MediaAccess.full
          ? () => _openSystemSettings(widget.appService.openAppSettings)
          : _requestMediaAccess,
      secondaryLabel: _mediaAccess == MediaAccess.full
          ? null
          : 'Buka pengaturan aplikasi',
      onSecondaryPressed: _isAccessLoading || _mediaAccess == MediaAccess.full
          ? null
          : () => _openSystemSettings(widget.appService.openAppSettings),
    );
  }

  Widget _cacheSettingsCard(BuildContext context) {
    return _ActionCard(
      icon: Icons.settings_suggest_outlined,
      iconColor: AppColors.info,
      actionIcon: Icons.open_in_new_rounded,
      cache: true,
      title: 'Cache Aplikasi',
      message: 'Tinjau ukuran cache dan buka Info Aplikasi secara berurutan.',
      actionLabel: 'Buka Cache Aplikasi',
      onPressed: () async {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const CacheAppsPage()));
        if (mounted) _readStorageStats();
      },
    );
  }

  Widget _heroCard(BuildContext context) {
    final stats = _stats;
    final fraction = stats == null || stats.totalBytes <= 0
        ? null
        : (stats.usedBytes / stats.totalBytes).clamp(0.0, 1.0);
    final level = fraction == null ? null : CapacityLevel.forUsage(fraction);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.hero,
        boxShadow: const [
          BoxShadow(
            color: Color(0x240EA5E9),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stats == null) ...[
            Text('Penyimpanan', style: Theme.of(context).textTheme.titleSmall),
            Text(
              _isLoading
                  ? 'Membaca kapasitas perangkat'
                  : 'Data belum tersedia',
            ),
          ] else ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  formatStorageBytes(stats.usedBytes),
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1.08,
                    letterSpacing: -0.64,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (level != null) _CapacityPill(level),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'dari ${formatStorageBytes(stats.totalBytes)}',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                  ),
                ),
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                  child: Wrap(
                    spacing: 4,
                    children: [
                      Text(formatStorageBytes(stats.availableBytes)),
                      const Text('Tersedia'),
                    ],
                  ),
                ),
              ],
            ),
            if (fraction != null && level != null)
              _CapacityBar(fraction, level),
            Text(
              'Volume utama · ${_formatMeasuredAt(stats.measuredAt)}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textOnPastel,
              ),
            ),
          ],
          if (_inventory.allowed && !_inventory.running) ...[
            const SizedBox(height: 14),
            ScanButton(inventory: _inventory, onScan: _startMediaScan),
          ],
        ],
      ),
    );
  }

  Widget _capacityMetrics(
    BuildContext context,
    StorageStats stats,
    double textScale,
  ) {
    final children = [
      _MetricCard(
        label: 'Terpakai',
        value: formatStorageBytes(stats.usedBytes),
        icon: Icons.data_usage_rounded,
        iconColor: AppColors.info,
        surfaceColor: AppColors.infoSurface,
      ),
      _MetricCard(
        label: 'Ruang bebas volume',
        value: formatStorageBytes(stats.freeBytes),
        icon: Icons.sd_storage_outlined,
        iconColor: AppColors.info,
        surfaceColor: AppColors.infoSurface,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 380 && textScale <= 1.3) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children[0]),
              const SizedBox(width: 12),
              Expanded(child: children[1]),
            ],
          );
        }
        return Column(
          children: [children[0], const SizedBox(height: 12), children[1]],
        );
      },
    );
  }

  Widget _measurementDetails(BuildContext context, StorageStats stats) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sumber pengukuran',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          _DetailLine(
            icon: Icons.sd_storage_outlined,
            label: 'Volume internal bersama',
            value: _inventory.masked ? 'Lokasi disamarkan' : stats.volumePath,
          ),
          const SizedBox(height: 8),
          _DetailLine(
            icon: Icons.schedule_rounded,
            label: 'Diukur',
            value: _formatMeasuredAt(stats.measuredAt),
          ),
        ],
      ),
    );
  }

  Widget _errorNotice(
    BuildContext context, {
    required bool hasPreviousMeasurement,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cautionSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.caution.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Penyimpanan belum dapat dibaca',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            hasPreviousMeasurement
                ? 'Pengukuran terakhir tetap ditampilkan. Periksa kembali volume perangkat lalu coba lagi.'
                : 'Periksa apakah volume penyimpanan tersedia, lalu coba lagi.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _isLoading ? null : _readStorageStats,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _refreshStatus(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.infoSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.refresh_rounded, size: 20, color: AppColors.info),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sedang mengukur ulang kapasitas penyimpanan.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  String _formatMeasuredAt(DateTime measuredAt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final hour = measuredAt.hour.toString().padLeft(2, '0');
    final minute = measuredAt.minute.toString().padLeft(2, '0');
    return '${measuredAt.day} ${months[measuredAt.month - 1]} ${measuredAt.year}, $hour:$minute';
  }
}

class _CapacityPill extends StatelessWidget {
  const _CapacityPill(this.level);
  final CapacityLevel level;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: level.background,
      borderRadius: BorderRadius.circular(40),
      boxShadow: const [
        BoxShadow(
          color: Color(0x140F172A),
          offset: Offset(0, 1),
          blurRadius: 4,
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: level.dot, shape: BoxShape.circle),
          child: const SizedBox.square(dimension: 7),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            switch (level) {
              CapacityLevel.safe => 'Masih Aman',
              CapacityLevel.warning => 'Mulai Penuh',
              CapacityLevel.critical => 'Hampir Penuh',
            },
            style: TextStyle(
              color: level.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CapacityBar extends StatelessWidget {
  const _CapacityBar(this.fraction, this.level);
  final double fraction;
  final CapacityLevel level;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Penyimpanan terpakai',
      value: '${(100 * fraction).round()}%',
      child: Padding(
        padding: const EdgeInsets.only(top: 9, bottom: 7),
        child: TweenAnimationBuilder<double>(
          key: ValueKey(still),
          tween: Tween(begin: fraction, end: fraction),
          duration: still ? Duration.zero : const Duration(milliseconds: 350),
          curve: Curves.ease,
          builder: (context, value, _) => LayoutBuilder(
            builder: (context, box) {
              final radius = (box.maxWidth / 2).clamp(0.0, 9.0);
              final center = (box.maxWidth * value.clamp(.03, .97)).clamp(
                radius,
                box.maxWidth - radius,
              );
              return SizedBox(
                height: radius * 2,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 12,
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0x140F172A)),
                        borderRadius: BorderRadius.circular(12),
                        // The short vertical gradient simulates an inset shadow without a blur layer.
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xDAD8E0E8), Color(0xD6FFFFFF)],
                          stops: [0, .38],
                        ),
                      ),
                      child: FractionallySizedBox(
                        widthFactor: (value * 100).round() / 100,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [level.start, level.end],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: center - radius,
                      child: Container(
                        width: radius * 2,
                        height: radius * 2,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(color: level.end, width: 3),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x380F172A),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.iconColor,
    required this.actionIcon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onPressed,
    this.cache = false,
    this.secondaryLabel,
    this.onSecondaryPressed,
  });

  final IconData icon;
  final Color iconColor;
  final IconData actionIcon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onPressed;
  final bool cache;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: 6,
      gradient: cache
          ? const LinearGradient(
              colors: [AppColors.safeSurface, AppColors.infoSurface],
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingsRow(icon, title, subtitle: message, tint: iconColor),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onPressed,
              icon: Icon(actionIcon),
              label: Text(actionLabel),
            ),
          ),
          if (secondaryLabel != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onSecondaryPressed,
                child: Text(secondaryLabel!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.surfaceColor,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color surfaceColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontSize: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              Text(
                value,
                softWrap: true,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
