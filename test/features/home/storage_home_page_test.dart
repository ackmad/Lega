import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/android_app_service.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';
import 'package:my_cleaning_memories/core/storage_stats.dart';
import 'package:my_cleaning_memories/features/home/storage_home_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/my_cleaning_memories/storage');
  const appChannel = MethodChannel('com.mycleaningmemories/app');
  var readCount = 0;

  Object? appResponse(MethodCall call) => switch (call.method) {
    'getMediaAccess' || 'requestMediaAccess' => 'denied',
    'requestScanNotificationAccess' => false,
    'getBackgroundScanState' => {'active': false},
    'consumeScanLaunch' => null,
    _ => false,
  };

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appChannel, null);
  });

  testWidgets(
    'shows device capacity from the native response and refreshes it',
    (tester) async {
      readCount = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'getStorageStats');
            readCount++;
            return {
              'volumePath': '/storage/emulated/0',
              'totalBytes': 256 * 1024 * 1024 * 1024,
              'freeBytes': 100 * 1024 * 1024 * 1024,
              'availableBytes': 98 * 1024 * 1024 * 1024,
              'measuredAtEpochMillis': 1_798_614_000_000,
            };
          });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            appChannel,
            (call) async => appResponse(call),
          );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: StorageHomePage(
            service: StorageStatsService(channel: channel),
            appService: const AndroidAppService(channel: appChannel),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsOneWidget);
      expect(find.text('Penyimpanan'), findsOneWidget);
      expect(find.text('98,0 GB'), findsWidgets);
      expect(find.text('256,0 GB total'), findsOneWidget);
      expect(find.textContaining('/storage/emulated/0'), findsOneWidget);
      expect(readCount, 1);

      await tester.tap(find.byTooltip('Perbarui kapasitas'));
      await tester.pumpAndSettle();

      expect(readCount, 2);
    },
  );

  testWidgets('shows a recovery action when the volume cannot be read', (
    tester,
  ) async {
    var readCount = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          readCount++;
          if (readCount == 1) {
            throw PlatformException(code: 'storage_unavailable');
          }
          return {
            'volumePath': '/storage/emulated/0',
            'totalBytes': 256 * 1024 * 1024 * 1024,
            'freeBytes': 100 * 1024 * 1024 * 1024,
            'availableBytes': 98 * 1024 * 1024 * 1024,
            'measuredAtEpochMillis': 1_798_614_000_000,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          appChannel,
          (call) async => appResponse(call),
        );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: StorageHomePage(
          service: StorageStatsService(channel: channel),
          appService: const AndroidAppService(channel: appChannel),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Penyimpanan belum dapat dibaca'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);

    await tester.ensureVisible(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(readCount, 2);
    expect(find.text('Penyimpanan belum dapat dibaca'), findsNothing);
    expect(find.text('98,0 GB'), findsWidgets);
  });

  testWidgets('reflows at a narrow width and large text scale', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return {
            'volumePath': '/storage/emulated/0',
            'totalBytes': 256 * 1024 * 1024 * 1024,
            'freeBytes': 100 * 1024 * 1024 * 1024,
            'availableBytes': 98 * 1024 * 1024 * 1024,
            'measuredAtEpochMillis': 1_798_614_000_000,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          appChannel,
          (call) async => appResponse(call),
        );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
          child: StorageHomePage(
            service: StorageStatsService(channel: channel),
            appService: const AndroidAppService(channel: appChannel),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Penyimpanan'), findsOneWidget);
    expect(find.text('98,0 GB'), findsWidgets);

    await tester.tap(find.text('Hasil').first);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada hasil pemindaian.'), findsOneWidget);

    await tester.tap(find.text('Pengaturan').first);
    await tester.pumpAndSettle();
    expect(find.text('Cache aplikasi lain'), findsOneWidget);
  });

  testWidgets('denied media access does not hide actual storage capacity', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return {
            'volumePath': '/storage/emulated/0',
            'totalBytes': 256 * 1024 * 1024 * 1024,
            'freeBytes': 100 * 1024 * 1024 * 1024,
            'availableBytes': 98 * 1024 * 1024 * 1024,
            'measuredAtEpochMillis': 1_798_614_000_000,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appChannel, (call) async {
          return appResponse(call);
        });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: StorageHomePage(
          service: StorageStatsService(channel: channel),
          appService: const AndroidAppService(channel: appChannel),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('98,0 GB'), findsWidgets);
    expect(find.text('Izin media belum diberikan'), findsOneWidget);
    expect(find.text('Pindai penyimpanan'), findsNothing);
    await tester.tap(find.text('Tinjau izin'));
    await tester.pumpAndSettle();
    expect(find.text('98,0 GB'), findsWidgets);
    expect(find.text('Pindai penyimpanan'), findsNothing);
  });

  testWidgets('cache settings return triggers a fresh storage measurement', (
    tester,
  ) async {
    var reads = 0;
    var availableBytes = 98 * 1024 * 1024 * 1024;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          reads++;
          return {
            'volumePath': '/storage/emulated/0',
            'totalBytes': 256 * 1024 * 1024 * 1024,
            'freeBytes': 100 * 1024 * 1024 * 1024,
            'availableBytes': availableBytes,
            'measuredAtEpochMillis': 1_798_614_000_000,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appChannel, (call) async {
          return switch (call.method) {
            'getMediaAccess' => 'denied',
            'openCacheSettings' => true,
            'consumeScanLaunch' => null,
            'getBackgroundScanState' => {'active': false},
            _ => false,
          };
        });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: StorageHomePage(
          service: StorageStatsService(channel: channel),
          appService: const AndroidAppService(channel: appChannel),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(reads, 1);

    await tester.ensureVisible(find.text('Buka Pengaturan Android').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka Pengaturan Android').first);
    await tester.pumpAndSettle();
    availableBytes = 97 * 1024 * 1024 * 1024;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(reads, 2);
    expect(find.text('97,0 GB'), findsWidgets);
  });
}
