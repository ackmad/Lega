import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/features/intro/intro_page.dart';
import 'package:my_cleaning_memories/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const appChannel = MethodChannel('com.mycleaningmemories/app');
  const storageChannel = MethodChannel('com.mycleaningmemories/storage');
  const documentsChannel = MethodChannel('com.mycleaningmemories/documents');

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(appChannel, null);
    messenger.setMockMethodCallHandler(storageChannel, null);
    messenger.setMockMethodCallHandler(documentsChannel, null);
  });

  testWidgets(
    'denied first-run access stays blocked and offers retry/settings',
    (tester) async {
      var completed = false;
      var requestCount = 0;
      final appCalls = <String>[];
      void markComplete() => completed = true;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(appChannel, (call) async {
            appCalls.add(call.method);
            return switch (call.method) {
              'hasCompletedIntroduction' => completed,
              'getMediaAccess' => 'denied',
              'requestMediaAccess' => ++requestCount > 0 ? 'denied' : null,
              'completeIntroduction' => markComplete(),
              'openAppSettings' => true,
              _ => false,
            };
          });

      await tester.pumpWidget(const MyCleaningMemoriesApp());
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
        'Lega',
      );
      expect(
        find.bySemanticsLabel('Logo Lega Pembersih Memori'),
        findsOneWidget,
      );
      expect(find.text('Beri HP-mu ruang bernapas.'), findsOneWidget);

      await tester.ensureVisible(find.text('Berikan Akses & Mulai'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Berikan Akses & Mulai'));
      await tester.pumpAndSettle();

      expect(appCalls, contains('requestMediaAccess'));
      expect(completed, isFalse);
      expect(find.text('Akses media belum diberikan'), findsOneWidget);
      expect(find.text('Coba Berikan Izin Lagi'), findsOneWidget);
      expect(find.text('Buka Pengaturan Aplikasi'), findsOneWidget);
      expect(find.text('Pindai penyimpanan'), findsNothing);

      await tester.ensureVisible(find.text('Coba Berikan Izin Lagi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coba Berikan Izin Lagi'));
      await tester.pumpAndSettle();
      expect(requestCount, 2);
      expect(completed, isFalse);

      await tester.ensureVisible(find.text('Buka Pengaturan Aplikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buka Pengaturan Aplikasi'));
      await tester.pumpAndSettle();
      expect(appCalls, contains('openAppSettings'));
      expect(find.text('Pindai penyimpanan'), findsNothing);
    },
  );

  testWidgets('granted partial access completes onboarding and enables scan', (
    tester,
  ) async {
    var completed = false;
    var access = 'denied';
    void markComplete() => completed = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appChannel, (call) async {
          return switch (call.method) {
            'hasCompletedIntroduction' => completed,
            'getMediaAccess' => access,
            'requestMediaAccess' => access = 'partial',
            'completeIntroduction' => markComplete(),
            _ => false,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          storageChannel,
          (call) async => {
            'volumePath': '/storage/emulated/0',
            'totalBytes': 256 * 1024 * 1024 * 1024,
            'freeBytes': 100 * 1024 * 1024 * 1024,
            'availableBytes': 98 * 1024 * 1024 * 1024,
            'measuredAtEpochMillis': 1_798_614_000_000,
          },
        );

    await tester.pumpWidget(const MyCleaningMemoriesApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Berikan Akses & Mulai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Berikan Akses & Mulai'));
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    expect(find.text('Penyimpanan'), findsOneWidget);
    expect(find.text('Akses media terbatas'), findsOneWidget);
    expect(find.text('Pindai penyimpanan'), findsOneWidget);
  });

  testWidgets('granting media access in app settings resumes onboarding', (
    tester,
  ) async {
    var completed = false;
    var access = 'denied';
    void markComplete() => completed = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appChannel, (call) async {
          return switch (call.method) {
            'hasCompletedIntroduction' => completed,
            'getMediaAccess' => access,
            'requestMediaAccess' => 'denied',
            'openAppSettings' => true,
            'completeIntroduction' => markComplete(),
            _ => false,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          storageChannel,
          (call) async => {
            'volumePath': '/storage/emulated/0',
            'totalBytes': 256 * 1024 * 1024 * 1024,
            'freeBytes': 100 * 1024 * 1024 * 1024,
            'availableBytes': 98 * 1024 * 1024 * 1024,
            'measuredAtEpochMillis': 1_798_614_000_000,
          },
        );

    await tester.pumpWidget(const MyCleaningMemoriesApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Berikan Akses & Mulai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Berikan Akses & Mulai'));
    await tester.pumpAndSettle();
    expect(find.text('Akses media belum diberikan'), findsOneWidget);
    await tester.ensureVisible(find.text('Buka Pengaturan Aplikasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka Pengaturan Aplikasi'));
    await tester.pumpAndSettle();

    access = 'full';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    expect(find.text('Penyimpanan'), findsOneWidget);
    expect(find.text('Pindai penyimpanan'), findsOneWidget);
  });

  testWidgets('onboarding offers the separate local SAF folder picker', (
    tester,
  ) async {
    final documentCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appChannel, (call) async {
          return switch (call.method) {
            'hasCompletedIntroduction' => false,
            'getMediaAccess' => 'denied',
            _ => false,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(documentsChannel, (call) async {
          documentCalls.add(call);
          return null;
        });

    await tester.pumpWidget(const MyCleaningMemoriesApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pilih Folder Dokumen Lokal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih Folder Dokumen Lokal'));
    await tester.pumpAndSettle();

    expect(documentCalls, hasLength(1));
    expect(documentCalls.single.method, 'pick');
    expect(documentCalls.single.arguments, {'tree': true});
    expect(find.text('Dokumen'), findsOneWidget);
    expect(find.text('Pemilihan dibatalkan.'), findsOneWidget);
  });

  testWidgets('intro remains readable on a narrow screen with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.8)),
          child: IntroPage(
            onRequestMediaAccess: _doNothing,
            onOpenAppSettings: _doNothing,
            onPickLocalDocumentFolder: _doNothingWithContext,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('permission blocker remains usable with narrow large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
          child: IntroPage(
            permissionDenied: true,
            onRequestMediaAccess: _doNothing,
            onOpenAppSettings: _doNothing,
            onPickLocalDocumentFolder: _doNothingWithContext,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Coba Berikan Izin Lagi'), findsOneWidget);
    expect(find.text('Buka Pengaturan Aplikasi'), findsOneWidget);
    expect(find.text('Pilih Folder Dokumen Lokal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _doNothing() {}
void _doNothingWithContext(BuildContext context) {}
