import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_theme.dart';
import '../../core/pastel.dart';
import '../../core/storage_stats.dart';
import 'cache_apps.dart';

class CacheAppsPage extends StatefulWidget {
  const CacheAppsPage({super.key, this.service = const CacheAppsService()});

  final CacheAppsService service;

  @override
  State<CacheAppsPage> createState() => _CacheAppsPageState();
}

class _CacheAppsPageState extends State<CacheAppsPage>
    with WidgetsBindingObserver {
  CacheQueue _queue = CacheQueue();
  List<CachedApp> _apps = [];
  final _scroll = ScrollController();
  final _activeKey = GlobalKey();
  bool _access = false;
  bool _loading = false;
  bool _opening = false;
  bool _restored = false;
  bool _leftForSettings = false;
  bool _refreshAgain = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _leftForSettings) {
      _leftForSettings = false;
      unawaited(_refresh(focus: true));
    }
  }

  Future<void> _refresh({bool focus = false}) async {
    if (_loading) {
      _refreshAgain = true;
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final access = await widget.service.hasAccess();
      if (!mounted) return;
      if (!access) {
        setState(() {
          _access = false;
          _apps = [];
        });
        return;
      }
      if (!_restored) {
        _queue = CacheQueue.restore(await widget.service.readQueue());
        _restored = true;
      }
      final apps = await widget.service.listApps();
      if (!mounted) return;
      _queue.reconcile(apps);
      final saved = await widget.service.saveQueue(_queue.encode());
      if (!mounted) return;
      setState(() {
        _access = true;
        _apps = apps;
        if (!saved) _error = 'Antrean belum dapat disimpan. Coba perbarui.';
      });
      if (focus) _focusActive();
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          if (error is PlatformException && error.code == 'usage_required') {
            _access = false;
            _apps = [];
          }
          _error = 'Ukuran cache belum dapat dibaca. Coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (_refreshAgain) {
          _refreshAgain = false;
          unawaited(_refresh(focus: true));
        }
      }
    }
  }

  void _focusActive() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _activeKey.currentContext;
      if (context != null) {
        unawaited(
          Scrollable.ensureVisible(context, duration: _duration(context)),
        );
      } else if (_scroll.hasClients) {
        final duration = _duration(this.context);
        if (duration == Duration.zero) {
          _scroll.jumpTo(0);
        } else {
          unawaited(
            _scroll.animateTo(0, duration: duration, curve: Curves.easeOut),
          );
        }
      }
    });
  }

  Duration _duration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 250);

  Future<void> _openAccess() async {
    if (_opening) return;
    setState(() => _opening = true);
    _leftForSettings = true;
    try {
      if (!await widget.service.openAccess()) {
        _leftForSettings = false;
        _showError('Pengaturan Akses Penggunaan tidak dapat dibuka.');
      }
    } on Exception {
      _leftForSettings = false;
      _showError('Pengaturan Akses Penggunaan tidak dapat dibuka.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _openApp(CachedApp app) async {
    if (_opening ||
        _loading ||
        _queue.pending != null ||
        app.bytes == null ||
        app.bytes == 0)
      return;
    setState(() => _opening = true);
    _queue.open(app);
    try {
      if (!await widget.service.saveQueue(_queue.encode())) {
        throw const FormatException('Antrean tidak tersimpan');
      }
      if (!mounted) return;
      _leftForSettings = true;
      if (await widget.service.openApp(app.packageName)) return;
      _leftForSettings = false;
    } on Exception {
      _leftForSettings = false;
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    _queue.clearPending();
    try {
      await widget.service.saveQueue(_queue.encode());
    } on Exception {
      // The next refresh will reconcile the saved state.
    }
    _showError(
      'Info Aplikasi tidak dapat dibuka atau antrean belum tersimpan.',
    );
  }

  void _showError(String message) {
    if (mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _restart() async {
    if (_loading || _opening) return;
    setState(() => _queue = CacheQueue());
    await _refresh(focus: true);
  }

  @override
  Widget build(BuildContext context) {
    final active = _queue.active(_apps);
    final total = _apps.fold<int>(0, (sum, app) => sum + (app.bytes ?? 0));
    final done = _queue.completed.length;
    final count = _queue.candidates.length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cache Aplikasi'),
        actions: [
          IconButton(
            tooltip: 'Perbarui cache',
            onPressed: _loading || _opening ? null : () => _refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && !_access
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Lega',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                              const Icon(
                                Icons.eco_rounded,
                                color: AppColors.safe,
                              ),
                              const StatusPill('100% Offline'),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (_error case final error?) ...[
                            Text(
                              error,
                              style: const TextStyle(color: AppColors.error),
                            ),
                            TextButton(
                              onPressed: _loading ? null : () => _refresh(),
                              child: const Text('Coba lagi'),
                            ),
                          ],
                          if (!_access)
                            _AccessCard(onOpen: _openAccess)
                          else ...[
                            _Summary(
                              total: total,
                              done: done,
                              count: count,
                              onRestart:
                                  active == null &&
                                      count > 0 &&
                                      _queue.pending == null
                                  ? _restart
                                  : null,
                            ),
                            if (_queue.pending != null) ...[
                              const SizedBox(height: 8),
                              const _Guide(
                                icon: Icons.info_outline_rounded,
                                text:
                                    'Ukuran aplikasi terakhir belum dapat diperiksa. Perbarui cache untuk melanjutkan antrean.',
                              ),
                              TextButton(
                                onPressed: _loading ? null : () => _refresh(),
                                child: const Text('Periksa lagi'),
                              ),
                            ],
                            const SizedBox(height: 12),
                            const _Guide(
                              icon: Icons.info_outline_rounded,
                              text:
                                  'Sistem Android membatasi hapus otomatis. Lega mengurutkan aplikasi terbesar agar Anda tinggal sekali ketuk secara berurutan.',
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Di Info Aplikasi, pilih Penyimpanan lalu Hapus cache. Hindari Hapus data. Nama menu dapat berbeda.',
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Daftar aplikasi',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            if (_apps.any((app) => app.bytes == null))
                              const Text(
                                'Sebagian ukuran cache tidak dapat dibaca oleh Android.',
                              ),
                            if (_apps.isEmpty)
                              const Text(
                                'Tidak ada aplikasi yang dapat ditampilkan.',
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_access)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      sliver: SliverList.builder(
                        itemCount: _apps.length,
                        itemBuilder: (context, index) {
                          final app = _apps[index];
                          final isActive =
                              app.packageName == active?.packageName;
                          return Padding(
                            key: isActive
                                ? _activeKey
                                : ValueKey(app.packageName),
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _AppCard(
                              app: app,
                              rank: index + 1,
                              active: isActive,
                              completed: _queue.completed.contains(
                                app.packageName,
                              ),
                              onOpen:
                                  _opening || _loading || _queue.pending != null
                                  ? null
                                  : () => _openApp(app),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
      ),
      bottomNavigationBar: _access && active != null && _queue.pending == null
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (MediaQuery.sizeOf(context).height >= 550)
                      const _Guide(
                        icon: Icons.sync_rounded,
                        text:
                            'Saat kembali dari Info Aplikasi, status akan otomatis diperbarui.',
                      ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Color(0xFF0F766E),
                        ),
                        onPressed: _opening || _loading
                            ? null
                            : () => _openApp(active),
                        child: Text(
                          'Mulai Bersihkan Antrean (${active.name}) →',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

class _AccessCard extends StatelessWidget {
  const _AccessCard({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.admin_panel_settings_outlined,
          color: AppColors.teal,
          size: 32,
        ),
        const SizedBox(height: 8),
        Text(
          'Aktifkan Akses Penggunaan',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Android memerlukan akses ini agar Lega dapat membaca ukuran cache aplikasi. Data tetap di perangkat. Pilih Lega di Pengaturan, aktifkan akses, lalu kembali ke sini.',
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: onOpen,
          child: const Text('Buka Akses Penggunaan'),
        ),
      ],
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.total,
    required this.done,
    required this.count,
    this.onRestart,
  });
  final int total, done, count;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) => Panel(
    gradient: AppColors.results,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatStorageBytes(total),
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const Text('Dapat Dihemat · perkiraan cache saat ini'),
        const SizedBox(height: 12),
        Text(
          'Selesai: $done dari $count Aplikasi',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: count == 0 ? 0 : done / count,
            color: AppColors.teal,
            backgroundColor: AppColors.infoSurface,
            minHeight: 8,
          ),
        ),
        if (onRestart != null)
          TextButton(
            onPressed: onRestart,
            child: const Text('Mulai ulang antrean'),
          ),
      ],
    ),
  );
}

class _Guide extends StatelessWidget {
  const _Guide({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.infoSurface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.infoText, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

class _AppCard extends StatelessWidget {
  const _AppCard({
    required this.app,
    required this.rank,
    required this.active,
    required this.completed,
    required this.onOpen,
  });
  final CachedApp app;
  final int rank;
  final bool active, completed;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Panel(
    border: active ? AppColors.teal : AppColors.border,
    color: active ? AppColors.safeSurface : AppColors.surface,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (app.icon case final icon?)
              Image.memory(
                icon,
                width: 44,
                height: 44,
                cacheWidth: 72,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.apps_rounded, size: 44),
              )
            else
              const Icon(Icons.apps_rounded, size: 44, color: AppColors.teal),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    app.bytes == null
                        ? 'Ukuran tidak tersedia'
                        : formatStorageBytes(app.bytes!),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StatusPill('Terbesar #$rank'),
            if (active)
              const StatusPill(
                'ANTREAN AKTIF',
                icon: Icons.play_circle_outline,
              ),
            if (app.bytes == 0) const StatusPill('Sudah Bersih ✓'),
            if (completed && app.bytes != 0)
              const StatusPill('Cache berkurang'),
          ],
        ),
        if ((app.bytes ?? 0) > 0 && !completed) ...[
          const SizedBox(height: 8),
          if (active)
            FilledButton(
              onPressed: onOpen,
              style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
              child: const Text('Buka Pengaturan'),
            )
          else
            OutlinedButton(
              onPressed: onOpen,
              child: const Text('Buka Pengaturan'),
            ),
        ],
      ],
    ),
  );
}
