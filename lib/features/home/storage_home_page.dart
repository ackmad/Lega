import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/android_app_service.dart';
import '../../core/app_theme.dart';
import '../../core/storage_stats.dart';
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
  late final _inventory = MediaInventory(appService: widget.appService);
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

  void _showResults() => setState(() {
    _selectedDestination = 1;
    _showScan = false;
  });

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
        onHome: () => setState(() => _selectedDestination = 0),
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
                    color: Color(0x0A0F172A),
                    blurRadius: 12,
                    offset: Offset(0, 3),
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
                  height: 68,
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
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune_rounded),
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Penyimpanan',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Perbarui kapasitas',
                      onPressed: _isLoading ? null : _readStorageStats,
                      icon: const Icon(Icons.refresh_rounded),
                      color: AppColors.info,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _heroCard(context),
                const DocumentScanStatus(),
                if (_inventory.allowed) ...[
                  const SizedBox(height: 14),
                  if (_inventory.running || _inventory.paused)
                    MediaScanStatus(inventory: _inventory, onOpen: _openScan),
                  if (!_inventory.running)
                    ScanButton(inventory: _inventory, onScan: _startMediaScan),
                  if (_inventory.page case final page?) ...[
                    const SizedBox(height: 12),
                    InventoryCards(
                      page: page,
                      inventory: _inventory,
                      onTap: _showResults,
                    ),
                  ],
                ],
                const SizedBox(height: 14),
                _mediaAccessCard(context),
                const SizedBox(height: 12),
                _cacheSettingsCard(context),
                const SizedBox(height: 12),
                ProtectionSettings(inventory: _inventory),
                const SizedBox(height: 12),
                DocumentsCard(enabled: !_inventory.busy, settings: true),
                if (_inventory.page == null) ...[
                  const SizedBox(height: 12),
                  DocumentsCard(enabled: !_inventory.busy),
                ],
                if (_isLoading && _stats != null) ...[
                  const SizedBox(height: 10),
                  _refreshStatus(context),
                ],
                if (_stats case final stats?) ...[
                  const SizedBox(height: 14),
                  _capacityMetrics(context, stats, textScale),
                  const SizedBox(height: 8),
                  Text(
                    'Ruang bebas volume dapat berbeda dari ruang yang tersedia untuk aplikasi karena cadangan sistem.',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 14),
                  _measurementDetails(context, stats),
                ],
                if (_hasReadError) ...[
                  const SizedBox(height: 14),
                  _errorNotice(context, hasPreviousMeasurement: _stats != null),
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
                Text(
                  'Pengaturan',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                _mediaAccessCard(context),
                TextButton.icon(
                  onPressed: () => _openSystemSettings(
                    widget.appService.openNotificationSettings,
                  ),
                  icon: const Icon(Icons.notifications_outlined),
                  label: const Text('Izin notifikasi pemindaian'),
                ),
                const SizedBox(height: 12),
                _cacheSettingsCard(context),
                const SizedBox(height: 12),
                ProtectionSettings(inventory: _inventory),
                const SizedBox(height: 12),
                DocumentsCard(enabled: !_inventory.busy, settings: true),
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
      title: 'Cache aplikasi lain',
      message:
          'Buka Pengaturan Android, pilih aplikasi, lalu pilih Hapus cache. Nama menu dapat berbeda menurut perangkat. Jangan pilih Hapus data.',
      actionLabel: 'Buka Pengaturan Android',
      onPressed: () => _openSystemSettings(widget.appService.openCacheSettings),
    );
  }

  Widget _heroCard(BuildContext context) {
    final stats = _stats;
    final available = stats == null
        ? null
        : formatStorageBytes(stats.availableBytes);
    final total = stats == null ? null : formatStorageBytes(stats.totalBytes);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.heroMint, AppColors.heroCyan, AppColors.heroBlue],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tersedia untuk aplikasi',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textOnPastel,
                  ),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.storage_rounded,
                  color: AppColors.info,
                  size: 24,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (stats == null && _isLoading)
            Text(
              'Membaca kapasitas perangkat',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textOnPastel,
                fontWeight: FontWeight.w600,
              ),
            )
          else if (stats == null)
            Text(
              'Data belum tersedia',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textOnPastel,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            Text(
              available!,
              style: const TextStyle(
                color: AppColors.textOnPastel,
                fontSize: 36,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          const SizedBox(height: 6),
          Text(
            stats == null
                ? (_isLoading
                      ? 'Mengukur volume internal bersama.'
                      : 'Kapasitas akan tampil setelah pengukuran berhasil.')
                : '$total total',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textOnPastel),
          ),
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
            value: stats.volumePath,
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

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.iconColor,
    required this.actionIcon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onPressed,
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
  final String? secondaryLabel;
  final VoidCallback? onSecondaryPressed;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.infoSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
