import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/pastel.dart';

class IntroPage extends StatelessWidget {
  const IntroPage({
    super.key,
    required this.onRequestMediaAccess,
    required this.onOpenAppSettings,
    required this.onPickLocalDocumentFolder,
    this.permissionDenied = false,
    this.permissionMessage,
    this.isRequestingAccess = false,
  });

  final VoidCallback onRequestMediaAccess;
  final VoidCallback onOpenAppSettings;
  final ValueChanged<BuildContext> onPickLocalDocumentFolder;
  final bool permissionDenied;
  final String? permissionMessage;
  final bool isRequestingAccess;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
          children: [
            Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BrandHeader(),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 2),
                      child: Text(
                        'Kenangan Rapi, HP Lega',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!permissionDenied) ...[
                      const Center(child: LayerArt()),
                      Text(
                        'Beri HP-mu ruang bernapas.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Temukan foto duplikat, foto mirip, dan file besar. Semua diproses di HP Anda.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),
                      const _Features(),
                      const SizedBox(height: 16),
                    ],
                    if (permissionDenied) ...[
                      _PermissionBlockedCard(
                        message: permissionMessage,
                        onRetry: isRequestingAccess
                            ? null
                            : onRequestMediaAccess,
                        onOpenSettings: isRequestingAccess
                            ? null
                            : onOpenAppSettings,
                      ),
                    ] else
                      DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: AppColors.welcome,
                          borderRadius: BorderRadius.all(Radius.circular(32)),
                        ),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            minimumSize: const Size(0, 54),
                          ),
                          onPressed: isRequestingAccess
                              ? null
                              : onRequestMediaAccess,
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: Text(
                            isRequestingAccess
                                ? 'Menunggu izin Android'
                                : 'Berikan Akses & Mulai',
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      'Izinkan akses foto dan video untuk memindai. Akses dokumen bersifat opsional dan dipilih terpisah.',
                      style: Theme.of(context).textTheme.labelMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: isRequestingAccess
                            ? null
                            : () => onPickLocalDocumentFolder(context),
                        icon: const Icon(Icons.folder_open_rounded),
                        label: const Text('Pilih Folder Dokumen Lokal'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Features extends StatelessWidget {
  const _Features();
  static const items = [
    (Icons.shield_outlined, '100% Lokal\n(Tanpa Internet)', AppColors.safe),
    (Icons.folder_open_rounded, 'Dokumen\nBaca-Saja (SAF)', AppColors.info),
    (Icons.manage_accounts_outlined, 'Tanpa Hapus\nOtomatis', AppColors.info),
  ];
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 310 ||
          MediaQuery.textScalerOf(context).scale(11) > 14) {
        return Panel(
          padding: 6,
          child: Column(
            children: [
              for (final item in items)
                SettingsRow(
                  item.$1,
                  item.$2.replaceAll('\n', ' '),
                  tint: item.$3,
                ),
            ],
          ),
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, item) in items.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Panel(
                  padding: 8,
                  radius: 16,
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: i == 0
                              ? AppColors.safePill
                              : AppColors.infoSurface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(item.$1, size: 18, color: item.$3),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.$2,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                          height: 1.3,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _PermissionBlockedCard extends StatelessWidget {
  const _PermissionBlockedCard({
    required this.message,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final String? message;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.cautionSurface,
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Akses media belum diberikan',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          message ??
              'Izin foto dan video diperlukan untuk memindai media melalui Android. Tanpa izin, pemindaian media belum dapat dimulai.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onRetry,
            child: const Text('Coba Berikan Izin Lagi'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onOpenSettings,
            child: const Text('Buka Pengaturan Aplikasi'),
          ),
        ),
      ],
    ),
  );
}
