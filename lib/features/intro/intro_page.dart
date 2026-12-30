import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Privasi diutamakan',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Analisis berjalan 100% lokal di perangkat. Aplikasi tidak menggunakan akses internet dan tidak mengunggah file.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                    _IntroInfoCard(
                      icon: Icons.phone_android_rounded,
                      title: 'Data tetap lokal',
                      message:
                          'Tidak ada akun atau unggahan. Informasi yang dibaca aplikasi tetap di perangkat.',
                      color: AppColors.infoSurface,
                      iconColor: AppColors.info,
                    ),
                    const SizedBox(height: 12),
                    _IntroInfoCard(
                      icon: Icons.photo_library_outlined,
                      title: 'Izin media sesuai pilihan Anda',
                      message:
                          'Izin foto dan video dibutuhkan untuk membaca media melalui penyimpanan Android. Memindai tidak memilih atau mengubah file.',
                      color: AppColors.safeSurface,
                      iconColor: AppColors.safe,
                    ),
                    const SizedBox(height: 12),
                    _IntroInfoCard(
                      icon: Icons.storage_rounded,
                      title: 'Dokumen memakai pemilih terpisah',
                      message:
                          'Folder dibuka melalui pemilih Android. Sumber yang tidak dapat dipastikan lokal akan ditolak.',
                      color: AppColors.infoSurface,
                      iconColor: AppColors.info,
                    ),
                    const SizedBox(height: 24),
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
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: isRequestingAccess
                              ? null
                              : onRequestMediaAccess,
                          icon: isRequestingAccess
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.photo_library_outlined),
                          label: Text(
                            isRequestingAccess
                                ? 'Menunggu izin Android'
                                : 'Berikan Akses & Mulai',
                          ),
                        ),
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

class _IntroInfoCard extends StatelessWidget {
  const _IntroInfoCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
    required this.iconColor,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surface,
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
                Text(message, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
