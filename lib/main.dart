import 'package:flutter/material.dart';

import 'core/android_app_service.dart';
import 'core/app_theme.dart';
import 'features/documents/documents.dart';
import 'features/intro/intro_page.dart';
import 'features/home/storage_home_page.dart';

void main() {
  runApp(const MyCleaningMemoriesApp());
}

class MyCleaningMemoriesApp extends StatefulWidget {
  const MyCleaningMemoriesApp({super.key});

  @override
  State<MyCleaningMemoriesApp> createState() => _MyCleaningMemoriesAppState();
}

class _MyCleaningMemoriesAppState extends State<MyCleaningMemoriesApp>
    with WidgetsBindingObserver {
  static const _service = AndroidAppService();
  bool? _introductionComplete;
  bool _isRequestingAccess = false;
  bool _permissionDenied = false;
  bool _checkIntroAccessOnResume = false;
  String? _permissionMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadIntroductionState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _checkIntroAccessOnResume &&
        !_isRequestingAccess &&
        _introductionComplete == false) {
      _refreshIntroAccess();
    }
  }

  Future<void> _loadIntroductionState() async {
    try {
      final complete = await _service.hasCompletedIntroduction();
      if (!mounted) return;
      if (complete) {
        setState(() => _introductionComplete = true);
        return;
      }
      final access = await _service.getMediaAccess();
      if (access == MediaAccess.full || access == MediaAccess.partial) {
        await _finishIntroduction();
      } else if (mounted) {
        setState(() => _introductionComplete = false);
      }
    } on Exception {
      if (mounted) setState(() => _introductionComplete = false);
    }
  }

  Future<void> _finishIntroduction() async {
    try {
      await _service.completeIntroduction();
    } on Exception {
      // The user can continue even if the preference could not be saved.
    }
    if (mounted) {
      setState(() {
        _introductionComplete = true;
        _isRequestingAccess = false;
        _permissionDenied = false;
        _permissionMessage = null;
        _checkIntroAccessOnResume = false;
      });
    }
  }

  Future<void> _reviewAccess() async {
    setState(() {
      _isRequestingAccess = true;
      _permissionDenied = false;
      _permissionMessage = null;
      _checkIntroAccessOnResume = true;
    });
    try {
      final access = await _service.requestMediaAccess();
      if (access == MediaAccess.full || access == MediaAccess.partial) {
        await _finishIntroduction();
        return;
      }
      if (mounted) {
        setState(() {
          _isRequestingAccess = false;
          _permissionDenied = true;
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _isRequestingAccess = false;
          _permissionDenied = true;
          _permissionMessage =
              'Status izin belum dapat diperiksa. Pemindaian tetap terkunci. Coba lagi atau buka Pengaturan Aplikasi.';
        });
      }
    }
  }

  Future<void> _refreshIntroAccess() async {
    if (!mounted || _isRequestingAccess || _introductionComplete != false) {
      return;
    }
    try {
      final access = await _service.getMediaAccess();
      if (!mounted) return;
      if (access == MediaAccess.full || access == MediaAccess.partial) {
        await _finishIntroduction();
      } else {
        setState(() {
          _permissionDenied = true;
          _permissionMessage = null;
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _permissionDenied = true;
          _permissionMessage =
              'Status izin belum dapat diperiksa. Pemindaian tetap terkunci.';
        });
      }
    }
  }

  Future<void> _openIntroSettings() async {
    _checkIntroAccessOnResume = true;
    try {
      final opened = await _service.openAppSettings();
      if (!opened && mounted) {
        setState(() {
          _permissionDenied = true;
          _permissionMessage =
              'Pengaturan Android tidak dapat dibuka. Buka info aplikasi dari Pengaturan Android untuk mengaktifkan izin foto dan video.';
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _permissionDenied = true;
          _permissionMessage =
              'Pengaturan Android tidak dapat dibuka. Aktifkan izin foto dan video dari info aplikasi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lega',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: switch (_introductionComplete) {
        true => StorageHomePage(appService: _service),
        false => IntroPage(
          permissionDenied: _permissionDenied,
          permissionMessage: _permissionMessage,
          isRequestingAccess: _isRequestingAccess,
          onRequestMediaAccess: _reviewAccess,
          onOpenAppSettings: _openIntroSettings,
          onPickLocalDocumentFolder: openLocalDocumentFolderPicker,
        ),
        null => const Scaffold(
          body: SafeArea(child: Center(child: CircularProgressIndicator())),
        ),
      },
    );
  }
}
