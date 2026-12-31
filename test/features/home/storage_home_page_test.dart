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
      expect(find.text('dari 256,0 GB'), findsOneWidget);
      expect(find.text('Masih Aman'), findsOneWidget);
      expect(find.textContaining('/storage/emulated/0'), findsOneWidget);
      expect(readCount, 1);

      await tester.tap(find.byTooltip('Perbarui kapasitas'));
      await tester.pumpAndSettle();

      expect(readCount, 2);
    },
  );

  testWidgets(
    'capacity levels use raw usage and keep the thumb inside the track',
    (tester) async {
      var used = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => {
          'volumePath': '/storage/emulated/0',
          'totalBytes': 10000,
          'freeBytes': 10000 - used,
          'availableBytes': 0,
          'measuredAtEpochMillis': 1798614000000,
        },
      );
      messenger.setMockMethodCallHandler(
        appChannel,
        (call) async => appResponse(call),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: StorageHomePage(
              service: StorageStatsService(channel: channel),
              appService: const AndroidAppService(channel: appChannel),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Penyimpanan terpakai',
      );
      for (final (bytes, label, start, end) in const [
        (0, 'Masih Aman', 0xFF10B981, 0xFF059669),
        (7499, 'Masih Aman', 0xFF10B981, 0xFF059669),
        (7500, 'Mulai Penuh', 0xFFF59E0B, 0xFFD97706),
        (8999, 'Mulai Penuh', 0xFFF59E0B, 0xFFD97706),
        (9000, 'Hampir Penuh', 0xFFF43F5E, 0xFFDC2626),
        (10000, 'Hampir Penuh', 0xFFF43F5E, 0xFFDC2626),
      ]) {
        if (bytes != 0) {
          used = bytes;
          await tester.tap(find.byTooltip('Perbarui kapasitas'));
          await tester.pump();
          await tester.pump();
        }
        expect(find.text(label), findsOneWidget);
        final fill = find.descendant(
          of: bar,
          matching: find.byType(FractionallySizedBox),
        );
        expect(
          tester.widget<FractionallySizedBox>(fill).widthFactor,
          (used / 100).round() / 100,
        );
        final boxes = tester
            .widgetList<DecoratedBox>(
              find.descendant(of: bar, matching: find.byType(DecoratedBox)),
            )
            .map((w) => w.decoration)
            .whereType<BoxDecoration>();
        expect(
          boxes.any(
            (b) =>
                b.gradient ==
                LinearGradient(colors: [Color(start), Color(end)]),
          ),
          isTrue,
        );
        final thumb = boxes.singleWhere((b) => b.shape == BoxShape.circle);
        expect(thumb.border, Border.all(color: Color(end), width: 3));
        final marker = find.descendant(
          of: bar,
          matching: find.byWidgetPredicate(
            (w) => w is DecoratedBox && w.decoration == thumb,
          ),
        );
        final track = tester.getRect(bar);
        expect(
          tester.getCenter(marker).dx,
          closeTo(
            track.left + track.width * (used / 10000).clamp(.03, .97),
            .01,
          ),
        );
        expect(tester.takeException(), isNull);
      }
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
    expect(find.text('Masih Aman'), findsNothing);
    expect(find.bySemanticsLabel('Penyimpanan terpakai'), findsNothing);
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
    expect(find.bySemanticsLabel('Logo Lega Pembersih Memori'), findsOneWidget);
    expect(find.text('Penyimpanan'), findsOneWidget);
    expect(find.text('98,0 GB'), findsWidgets);

    await tester.tap(find.text('Hasil').first);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada hasil pemindaian.'), findsOneWidget);

    await tester.tap(find.text('Pengaturan').first);
    await tester.pumpAndSettle();
    expect(find.text('Cache Aplikasi'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Versi 2.3.0+6 · Android 11+ · 100% Lokal'),
      200,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Versi 2.3.0+6 · Android 11+ · 100% Lokal'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Logo Lega Pembersih Memori'), findsOneWidget);
    expect(tester.takeException(), isNull);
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

  testWidgets('returning from the cache page refreshes storage measurement', (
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

    const cacheChannel = MethodChannel('com.mycleaningmemories/cache_apps');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(cacheChannel, (call) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(cacheChannel, null));
    await tester.ensureVisible(find.text('Buka Cache Aplikasi').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka Cache Aplikasi').first);
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan Akses Penggunaan'), findsOneWidget);
    availableBytes = 97 * 1024 * 1024 * 1024;
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(reads, 2);
    expect(find.text('97,0 GB'), findsWidgets);
  });
}
