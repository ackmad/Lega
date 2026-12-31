import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';
import 'package:my_cleaning_memories/core/scan_visual.dart';
import 'package:my_cleaning_memories/features/home/storage_home_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const inventory = MethodChannel('com.mycleaningmemories/inventory');
  const app = MethodChannel('com.mycleaningmemories/app');
  const storage = MethodChannel('com.mycleaningmemories/storage');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late String access;
  var masked = true;
  var reject = false;
  String? outcome;
  String? pending;
  var notificationAccess = false;
  var backgroundServiceActive = false;
  Map<String, Object?>? saved;
  late List<MethodCall> calls;
  late List<MethodCall> appCalls;
  Map<String, Object?> page({int offset = 0, bool empty = false}) => {
    'session': 's1',
    'offset': offset,
    'limit': 1,
    'finished': 1798614000000,
    'partial': access == 'partial',
    'images': empty ? 0 : 1,
    'videos': empty ? 0 : 1,
    'bytes': empty ? 0 : 1048576,
    'unknown': empty ? 0 : 1,
    'rows': empty
        ? []
        : [
            if (offset == 0)
              {
                'name': 'test.mp4',
                'folder': 'Test/',
                'volume': 'external_primary',
                'video': true,
                'size': 1048576,
              }
            else
              {'volume': 'external_primary', 'video': false},
          ],
  };

  setUp(() {
    access = 'full';
    masked = true;
    reject = false;
    pending = outcome = null;
    notificationAccess = false;
    backgroundServiceActive = false;
    calls = [];
    appCalls = [];
    saved = null;
    messenger.setMockMethodCallHandler(app, (call) async {
      appCalls.add(call);
      return switch (call.method) {
        'getMediaAccess' || 'requestMediaAccess' => access,
        'requestScanNotificationAccess' => notificationAccess,
        'startBackgroundScan' => backgroundServiceActive = true,
        'controlBackgroundScan' => () {
          final args = call.arguments as Map;
          if (reject) return false;
          outcome = args['action'] == 'cancel' ? 'cancelled' : 'paused';
          if (args['action'] == 'cancel') saved = null;
          backgroundServiceActive = false;
          return true;
        }(),
        'getBackgroundScanState' => {
          'active': backgroundServiceActive,
          'progress': saved,
          'mask': masked,
          'item': 'pribadi.jpg',
          'pending': pending,
          'outcome': outcome,
          'source': 'media',
          'session': 's1',
        },
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(
      storage,
      (call) async => {
        'volumePath': '/test',
        'totalBytes': 100,
        'freeBytes': 50,
        'availableBytes': 40,
        'measuredAtEpochMillis': 1798614000000,
      },
    );
  });
  tearDown(() {
    for (final channel in [inventory, app, storage]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
  Future<void> open(
    WidgetTester tester,
    Future<Object?> Function(MethodCall) handler,
  ) async {
    messenger.setMockMethodCallHandler(inventory, (call) async {
      calls.add(call);
      if (call.method == 'getScanState') return saved;
      if (call.method == 'publishScan') return true;
      return handler(call);
    });
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const StorageHomePage()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).first;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'explicit scan reads consecutive batches and pages, with missing metadata',
    (tester) async {
      access = 'partial';
      final batch = Completer<Object?>();
      await open(tester, (call) async {
        final args = call.arguments as Map;
        if (call.method == 'readBatch') {
          if (args['session'] == null)
            return {'session': 's1', 'processed': 1, 'ready': false};
          expect(args['session'], 's1');
          return batch.future;
        }
        if (args['session'] == null) return null;
        return page(offset: args['offset']);
      });
      expect(calls.where((c) => c.method == 'readBatch'), isEmpty);
      await tap(tester, 'Pindai penyimpanan');
      expect(find.text('1 file diperiksa'), findsOneWidget);
      expect(
        find.textContaining('Izin notifikasi tidak diberikan'),
        findsOneWidget,
      );
      batch.complete({'session': 's1', 'processed': 2, 'ready': true});
      await tester.pumpAndSettle();
      expect(find.textContaining('Akses terbatas'), findsOneWidget);
      expect(find.text('Pemindaian selesai.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('test.mp4'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('test.mp4'), findsOneWidget);
      expect(find.textContaining('1,0 MB'), findsWidgets);
      await tap(tester, 'Berikutnya');
      expect(find.text('test.mp4'), findsNothing);
      expect(find.text('Tanpa nama'), findsOneWidget);
      expect(find.textContaining('Ukuran tidak diketahui'), findsOneWidget);
      await tap(tester, 'Sebelumnya');
      expect(find.text('test.mp4'), findsOneWidget);
    },
  );

  testWidgets('no access means no inventory reads', (tester) async {
    access = 'denied';
    await open(tester, (call) async => null);
    await tap(tester, 'Hasil');
    expect(find.text('Pindai penyimpanan'), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('valid empty inventory is distinct from a failed scan', (
    tester,
  ) async {
    var fail = true;
    await open(tester, (call) async {
      if (call.method == 'readBatch') {
        if (fail) throw PlatformException(code: 'storage_full');
        return {'session': 's1', 'processed': 0, 'ready': true};
      }
      return fail ? null : page(empty: true);
    });
    await tap(tester, 'Pindai penyimpanan');
    expect(
      find.textContaining('Ruang penyimpanan tidak cukup'),
      findsOneWidget,
    );
    expect(find.textContaining('Tidak ada media'), findsNothing);
    fail = false;
    await tap(tester, 'Pindai penyimpanan');
    expect(find.textContaining('Tidak ada media'), findsOneWidget);
  });

  testWidgets(
    'restores completed inventory and hides it when permission is revoked',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, (call) async => page());
      await tap(tester, 'Hasil');
      await tester.scrollUntilVisible(
        find.text('test.mp4'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      access = 'denied';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('test.mp4'), findsNothing);
      expect(find.text('Pindai penyimpanan'), findsNothing);
    },
  );

  testWidgets(
    'failed rescan keeps the previous snapshot but changed access hides it',
    (tester) async {
      var errorCode = 'inventory_unavailable';
      await open(tester, (call) async {
        if (call.method == 'readBatch')
          throw PlatformException(code: errorCode);
        return page();
      });
      await tap(tester, 'Pindai ulang');
      expect(find.textContaining('Hasil sebelumnya'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('test.mp4'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('test.mp4'), findsOneWidget);
      await tap(tester, 'Beranda');
      errorCode = 'access_changed';
      await tap(tester, 'Pindai ulang');
      expect(find.textContaining('Akses media berubah'), findsOneWidget);
      expect(find.text('File besar'), findsNothing);
      expect(find.text('test.mp4'), findsNothing);
    },
  );

  testWidgets('late batches cannot publish after losing access', (
    tester,
  ) async {
    final batch = Completer<Object?>();
    await open(tester, (call) async {
      if (call.method == 'readBatch') return batch.future;
      return null;
    });
    await tap(tester, 'Pindai penyimpanan');
    access = 'denied';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    batch.complete({'session': 'old', 'processed': 1, 'ready': false});
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'readBatch').length, 1);
    expect(find.text('Ke Beranda'), findsOneWidget);
  });

  Map<String, Object?> checkpoint(int n) => {
    'session': 's1',
    'processed': n,
    'ready': false,
    'stage': 'video',
    'reused': 0,
  };

  testWidgets(
    'restored low battery checkpoint resumes the same session at halfway',
    (tester) async {
      saved = {
        ...checkpoint(50),
        'state': 'paused',
        'pauseReason': 'low_battery',
      };
      final nextBatch = Completer<Object?>();
      await open(tester, (call) async {
        if (call.method == 'readBatch') {
          final args = call.arguments as Map;
          expect(args['session'], 's1');
          expect(args['resume'], true);
          return nextBatch.future;
        }
        return {...page(), 'images': 50};
      });
      await tap(tester, 'Hasil');
      expect(find.text('Dijeda · Baterai rendah'), findsOneWidget);
      expect(find.text('50 file diperiksa'), findsOneWidget);
      await tap(tester, 'Lanjutkan pemindaian');
      nextBatch.complete({...checkpoint(51), 'ready': true});
      await tester.pumpAndSettle();
      expect(find.text('Pemindaian selesai.'), findsOneWidget);
    },
  );

  testWidgets(
    'pause waits for the in-flight batch and resumes the saved session',
    (tester) async {
      final batch = Completer<Object?>();
      var reads = 0;
      await open(tester, (call) async {
        final args = call.arguments as Map;
        switch (call.method) {
          case 'readBatch':
            reads++;
            if (reads == 1) return checkpoint(1);
            if (reads == 2) return batch.future;
            expect(args['session'], 's1');
            expect(args['resume'], true);
            return {...checkpoint(2), 'ready': true};
          case 'pauseScan':
            expect(args['session'], 's1');
            return checkpoint(2);
          default:
            return args['session'] == null ? null : page();
        }
      });
      await tap(tester, 'Pindai penyimpanan');
      await tap(tester, 'Jeda');
      batch.complete(checkpoint(2));
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('2 file diperiksa'), findsOneWidget);
      expect(calls.last.method, 'pauseScan');
      await tap(tester, 'Lanjutkan pemindaian');
      expect(reads, 3);
      expect(find.text('File besar'), findsOneWidget);
    },
  );

  testWidgets(
    'reopening offers resume, cancelling keeps the last published result',
    (tester) async {
      saved = checkpoint(1);
      await open(tester, (call) async {
        if (call.method == 'cancelScan') {
          expect(call.arguments['session'], 's1');
          saved = null;
          return true;
        }
        return page();
      });
      expect(find.text('Lanjutkan pemindaian'), findsOneWidget);
      expect(calls.any((c) => c.method == 'readBatch'), isFalse);
      await tap(tester, 'Hasil');
      await tap(tester, 'Batalkan pemindaian');
      expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
      expect(find.text('File besar'), findsOneWidget);
      expect(find.text('Lanjutkan pemindaian'), findsNothing);
    },
  );

  testWidgets('background scan resumes checkpoint and pauses through service', (
    tester,
  ) async {
    saved = checkpoint(4);
    notificationAccess = true;
    await open(tester, (call) async => page());
    await tap(tester, 'Lanjutkan pemindaian');
    expect(calls.where((call) => call.method == 'readBatch'), isEmpty);
    final start = appCalls.singleWhere(
      (call) => call.method == 'startBackgroundScan',
    );
    expect(start.arguments, {'source': 'media', 'session': 's1'});
    expect(
      calls.where((call) => call.method == 'getScanState').length,
      greaterThan(0),
    );
    expect(find.text('Jeda'), findsOneWidget);
    await tap(tester, 'Jeda');
    final pause = appCalls.singleWhere(
      (call) => call.method == 'controlBackgroundScan',
    );
    expect((pause.arguments as Map)['action'], 'pause');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('Lanjutkan pemindaian'), findsOneWidget);
    await tap(tester, 'Lanjutkan pemindaian');
    await tap(tester, 'Batalkan pemindaian');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(
      appCalls.where((call) => call.method == 'startBackgroundScan').length,
      2,
    );
    expect(
      (appCalls
              .where((call) => call.method == 'controlBackgroundScan')
              .last
              .arguments
          as Map)['action'],
      'cancel',
    );
    expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
  });

  testWidgets(
    'live scan follows notification, masking and measured stage through publish',
    (tester) async {
      saved = checkpoint(6);
      backgroundServiceActive = true;
      await open(tester, (call) async => page());
      expect(find.text('6 media diperiksa'), findsOneWidget);
      await tap(tester, 'Hasil');
      expect(find.text('Buka Pemindaian'), findsOneWidget);
      await tap(tester, 'Buka Pemindaian');
      expect(find.text('Total belum diketahui'), findsOneWidget);
      expect(find.text('Memindai'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\d+%$')), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('pribadi.jpg'), findsNothing);
      expect(find.text('Nama file disamarkan'), findsOneWidget);
      await tap(tester, 'Beranda');
      masked = false;
      saved = {
        ...checkpoint(6),
        'stage': 'similar',
        'hashChecked': 2,
        'hashTotal': 2,
        'visualChecked': 2,
        'visualTotal': 4,
        'visualSkipped': 1,
      };
      await messenger.handlePlatformMessage(
        app.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('openScanFromNotification', {
            'source': 'media',
            'session': 's1',
          }),
        ),
        null,
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.text('Tahap 1 dari 4 • Foto mirip'), findsOneWidget);
      expect(find.text('2 / 4 gambar'), findsWidgets);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('1 dilewati'), findsOneWidget);
      expect(tester.widget<ScanVisual>(find.byType(ScanVisual)).value, 0.5);
      expect(find.textContaining('pribadi.jpg'), findsNothing);
      expect(calls.where((c) => c.method == 'getScanState'), isEmpty);
      expect(appCalls.where((c) => c.method == 'startBackgroundScan'), isEmpty);
      masked = true;
      pending = 'pause';
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.text('Menyimpan progres…'), findsOneWidget);
      expect(find.textContaining('pribadi.jpg'), findsNothing);
      outcome = 'complete';
      saved = null;
      backgroundServiceActive = false;
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.text('Pemindaian selesai.'), findsOneWidget);
      expect(find.text('File besar'), findsOneWidget);
      expect(find.text('Lanjutkan pemindaian'), findsNothing);
    },
  );

  testWidgets(
    'early pause is sent once at first session and rejected controls can retry',
    (tester) async {
      notificationAccess = true;
      reject = true;
      await open(tester, (call) async => null);
      await tap(tester, 'Pindai penyimpanan');
      await tap(tester, 'Jeda');
      expect(find.text('Menyimpan progres…'), findsOneWidget);
      saved = checkpoint(2);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.textContaining('belum diterima'), findsOneWidget);
      expect(
        appCalls.where((c) => c.method == 'controlBackgroundScan'),
        hasLength(1),
      );
      reject = false;
      await tap(tester, 'Batalkan pemindaian');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
      expect(find.textContaining('belum diterima'), findsNothing);
    },
  );

  testWidgets(
    'notification resume updates Home in place and restores after Android background',
    (tester) async {
      saved = checkpoint(3);
      await open(tester, (call) async => null);
      expect(find.text('Pemindaian dijeda'), findsOneWidget);
      backgroundServiceActive = true;
      saved = checkpoint(4);
      await messenger.handlePlatformMessage(
        app.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('scanControlChanged', 'media'),
        ),
        null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Penyimpanan'), findsWidgets);
      expect(find.text('4 media diperiksa'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      saved = checkpoint(8);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tap(tester, 'Buka Pemindaian');
      expect(find.text('8 file diperiksa'), findsOneWidget);
      expect(appCalls.where((c) => c.method == 'startBackgroundScan'), isEmpty);
      await tap(tester, 'Jeda');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.text('Dijeda'), findsOneWidget);
      await tap(tester, 'Pengaturan');
      await tap(tester, 'Izin notifikasi pemindaian');
      expect(
        appCalls.where((c) => c.method == 'openNotificationSettings'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'settled cancellation after process death never offers a restart of staging',
    (tester) async {
      saved = {'state': 'cancelled'};
      await open(tester, (call) async => page());
      expect(find.text('Lanjutkan pemindaian'), findsNothing);
      await tap(tester, 'Hasil');
      expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
      expect(find.text('File besar'), findsOneWidget);
      expect(
        calls.any((c) => c.method == 'readBatch' || c.method == 'publishScan'),
        isFalse,
      );
    },
  );

  testWidgets(
    'notification launch restores the media checkpoint on the scan screen',
    (tester) async {
      saved = checkpoint(3);
      await open(tester, (call) async => page());
      final codec = const StandardMethodCodec();
      final response = await messenger.handlePlatformMessage(
        app.name,
        codec.encodeMethodCall(
          const MethodCall('openScanFromNotification', {
            'source': 'media',
            'session': 's1',
          }),
        ),
        null,
      );
      expect(codec.decodeEnvelope(response!), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Pemindaian'), findsOneWidget);
      expect(find.text('Dijeda'), findsOneWidget);
      expect(find.text('Lanjutkan pemindaian'), findsOneWidget);
    },
  );

  testWidgets('cancel during a batch never requests another batch', (
    tester,
  ) async {
    final batch = Completer<Object?>();
    await open(tester, (call) async {
      if (call.method == 'readBatch') return batch.future;
      if (call.method == 'cancelScan') return true;
      return null;
    });
    await tap(tester, 'Pindai penyimpanan');
    await tap(tester, 'Batalkan pemindaian');
    batch.complete(checkpoint(1));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'readBatch').length, 1);
    expect(calls.last.method, 'cancelScan');
    expect(find.text('Pindai penyimpanan'), findsOneWidget);
  });

  testWidgets(
    'volume unavailable preserves a checkpoint and gives no loss report',
    (tester) async {
      saved = checkpoint(1);
      await open(tester, (call) async {
        if (call.method == 'readBatch')
          throw PlatformException(code: 'volume_unavailable');
        return page();
      });
      await tap(tester, 'Lanjutkan pemindaian');
      expect(find.textContaining('Volume penyimpanan'), findsOneWidget);
      expect(find.text('Lanjutkan pemindaian'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('File besar'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('File besar'), findsOneWidget);
      expect(find.textContaining('hilang'), findsNothing);
    },
  );

  testWidgets(
    'resume accepts a lower count only for a revalidated changed volume',
    (tester) async {
      saved = checkpoint(90);
      final nextBatch = Completer<Object?>();
      await open(tester, (call) async {
        if (call.method == 'readBatch') {
          if (call.arguments['resume'] == true)
            return {...checkpoint(1), 'restarted': true, 'reused': 1};
          return nextBatch.future;
        }
        return page();
      });
      await tap(tester, 'Lanjutkan pemindaian');
      expect(find.textContaining('Volume yang berubah'), findsOneWidget);
      expect(find.textContaining('Metadata 1 file'), findsOneWidget);
      nextBatch.complete({...checkpoint(2), 'ready': true});
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'publishScan').length, 1);
      expect(find.text('File besar'), findsOneWidget);
    },
  );

  testWidgets('a mismatched session cannot publish another scan', (
    tester,
  ) async {
    saved = checkpoint(1);
    await open(tester, (call) async {
      if (call.method == 'readBatch')
        return {...checkpoint(2), 'session': 'other', 'ready': true};
      return page();
    });
    await tap(tester, 'Lanjutkan pemindaian');
    expect(calls.any((c) => c.method == 'publishScan'), isFalse);
    expect(find.textContaining('Hasil belum dapat dibaca'), findsOneWidget);
  });

  testWidgets(
    'duplicate groups show readable bytes, locations and failed reads',
    (tester) async {
      await open(tester, (call) async {
        if (call.method == 'readDuplicates') {
          expect(call.arguments['session'], 's1');
          return {
            'session': 's1',
            'group': 0,
            'offset': 0,
            'copies': 2,
            'size': 1048576,
            'limit': 40,
            'rows': [
              for (final name in ['a.jpg', 'b.jpg'])
                {
                  'name': name,
                  'folder': 'Test/',
                  'volume': 'external_primary',
                  'video': false,
                  'size': 1048576,
                },
            ],
          };
        }
        return {
          ...page(),
          'images': 3,
          'videos': 0,
          'unknown': 0,
          'bytes': 3145728,
          'duplicates': {
            'groups': 1,
            'files': 2,
            'failed': 1,
            'skipped': 0,
            'bytes': 2097152,
          },
        };
      });
      await tap(tester, 'Hasil');
      await tap(tester, 'Duplikat');
      expect(find.textContaining('SHA-256'), findsWidgets);
      expect(find.textContaining('1 file gagal diverifikasi'), findsOneWidget);
      expect(find.text('a.jpg'), findsOneWidget);
      expect(find.text('b.jpg'), findsOneWidget);
      expect(find.textContaining('Test/'), findsNWidgets(2));
      expect(find.byType(Checkbox), findsNothing);
      access = 'denied';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('a.jpg'), findsNothing);
    },
  );

  testWidgets(
    'an incomplete duplicate check is never shown as a clean result',
    (tester) async {
      await open(
        tester,
        (call) async => {
          ...page(),
          'duplicates': {
            'groups': 0,
            'files': 0,
            'failed': 1,
            'skipped': 1,
            'bytes': 0,
          },
        },
      );
      await tap(tester, 'Duplikat');
      expect(find.textContaining('1 file gagal diverifikasi'), findsOneWidget);
      expect(
        find.textContaining('Belum ada grup terverifikasi'),
        findsOneWidget,
      );
      expect(calls.any((c) => c.method == 'readDuplicates'), isFalse);
    },
  );

  testWidgets(
    'duplicate stage pauses with committed counts and finishes only on resume',
    (tester) async {
      final batch = Completer<Object?>();
      Map<String, Object?> hash(int n) => {
        ...checkpoint(2),
        'stage': 'duplicates',
        'hashChecked': n,
        'hashTotal': 2,
        'hashFailed': 0,
      };
      await open(tester, (call) async {
        if (call.method == 'readBatch') {
          if (call.arguments['session'] == null) return hash(0);
          if (call.arguments['resume'] == true)
            return {...hash(2), 'ready': true};
          return batch.future;
        }
        if (call.method == 'pauseScan') return hash(1);
        return call.arguments['session'] == null ? null : page();
      });
      await tap(tester, 'Pindai penyimpanan');
      expect(find.text('Memeriksa duplikat'), findsOneWidget);
      await tap(tester, 'Jeda');
      batch.complete(hash(1));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2 kandidat duplikat'), findsOneWidget);
      expect(calls.any((c) => c.method == 'publishScan'), isFalse);
      await tap(tester, 'Lanjutkan pemindaian');
      expect(calls.where((c) => c.method == 'publishScan').length, 1);
    },
  );

  testWidgets(
    'duplicate navigation separates groups on narrow screens with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, (call) async {
        if (call.method == 'readDuplicates') {
          final group = call.arguments['group'] as int;
          final offset = call.arguments['offset'] as int;
          return {
            'session': 's1',
            'group': group,
            'offset': offset,
            'copies': 2,
            'size': 100 - group,
            'limit': 1,
            'rows': [
              {
                'name': 'test-$group-$offset.jpg',
                'volume': 'external_primary',
                'video': false,
                'size': 100 - group,
              },
            ],
          };
        }
        return {
          ...page(),
          'images': 4,
          'unknown': 0,
          'videos': 0,
          'bytes': 398,
          'duplicates': {
            'groups': 2,
            'files': 4,
            'failed': 0,
            'skipped': 0,
            'bytes': 398,
          },
        };
      });
      await tap(tester, 'Hasil');
      await tap(tester, 'Duplikat');
      await tester.scrollUntilVisible(
        find.text('Salinan berikutnya'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, 'Salinan berikutnya');
      await tester.scrollUntilVisible(
        find.text('test-0-1.jpg'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('test-0-0.jpg'), findsNothing);
      await tap(tester, 'Grup berikutnya');
      await tester.scrollUntilVisible(
        find.text('test-1-0.jpg'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('test-0-1.jpg'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  Map<String, Object?> visualPage({int pairs = 2}) => {
    ...page(),
    'rows': [
      {
        'volume': 'external_primary',
        'video': false,
        'id': 1,
        'name': 'one.jpg',
        'size': 1048576,
      },
    ],
    'images': 3,
    'videos': 0,
    'bytes': 3145728,
    'unknown': 0,
    'duplicates': {
      'groups': 0,
      'files': 0,
      'bytes': 0,
      'failed': 0,
      'skipped': 0,
    },
    'similar': {
      'pairs': pairs,
      'failed': pairs == 0 ? 1 : 0,
      'skipped': 0,
      'total': 3,
    },
  };

  testWidgets(
    'similar photo pairs preserve protections, navigation and access',
    (tester) async {
      await open(tester, (call) async {
        if (call.method == 'readPage') return visualPage();
        if (call.method == 'readSimilar') {
          final index = call.arguments['pair'] as int;
          expect(call.arguments['session'], 's1');
          return {
            'session': 's1',
            'pair': index,
            'distance': index == 0 ? 4 : 10,
            'rows': [
              for (final id in [1, index + 2])
                {
                  'id': id,
                  'volume': 'external_primary',
                  'name': 'visual-$id.jpg',
                  'video': false,
                  'size': 1048576,
                  'decision': id == 1 ? 'save' : 'none',
                  'favorite': false,
                  'width': 800,
                  'height': 600,
                },
            ],
          };
        }
        fail('unexpected ${call.method}');
      });
      await tap(tester, 'Hasil');
      await tap(tester, 'Foto mirip');
      expect(find.textContaining('4 dari 64'), findsOneWidget);
      expect(find.text('Disimpan'), findsOneWidget);
      expect(find.text('visual-2.jpg'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      await tap(tester, 'Berikutnya');
      expect(find.text('visual-3.jpg'), findsOneWidget);
      expect(find.textContaining('10 dari 64'), findsOneWidget);
      expect(calls.where((c) => c.method == 'setDecision'), isEmpty);
      access = 'denied';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('visual-3.jpg'), findsNothing);
    },
  );

  testWidgets('similar photo empty state reports unreadable images', (
    tester,
  ) async {
    await open(tester, (call) async => visualPage(pairs: 0));
    await tap(tester, 'Hasil');
    await tap(tester, 'Foto mirip');
    expect(find.textContaining('1 gambar gagal'), findsWidgets);
    expect(find.textContaining('Tidak ada pasangan'), findsOneWidget);
    expect(calls.where((c) => c.method == 'readSimilar'), isEmpty);
  });

  testWidgets(
    'similar photo comparison supports two zoom panels with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final pixel = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      await open(tester, (call) async {
        if (call.method == 'readPage') return visualPage(pairs: 1);
        return {
          'session': 's1',
          'pair': 0,
          'distance': 0,
          'rows': [
            for (final volume in ['external_primary', 'other'])
              {
                'id': 1,
                'volume': volume,
                'name': 'one.jpg',
                'video': false,
                'width': 1200,
                'height': 1600,
                'preview': pixel,
              },
          ],
        };
      });
      await tap(tester, 'Hasil');
      await tap(tester, 'Foto mirip');
      final viewers = find.byType(InteractiveViewer);
      expect(viewers, findsNWidgets(2));
      expect(
        tester.getTopLeft(viewers.first).dy,
        tester.getTopLeft(viewers.last).dy,
      );
      expect(
        tester.getTopRight(viewers.first).dx,
        lessThan(tester.getTopLeft(viewers.last).dx),
      );
      expect(
        tester.widget<InteractiveViewer>(viewers.first).maxScale,
        greaterThan(1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'similar photo scan can pause before matching and publish only on completion',
    (tester) async {
      final batch = Completer<Object?>();
      Map<String, Object?> progress(int n) => {
        ...checkpoint(3),
        'stage': 'similar',
        'hashChecked': 0,
        'hashTotal': 0,
        'visualTotal': 3,
        'visualChecked': n,
      };
      await open(tester, (call) async {
        if (call.method == 'readBatch') {
          if (call.arguments['session'] == null) return progress(0);
          if (call.arguments['resume'] == true)
            return {...progress(3), 'stage': 'verify', 'ready': true};
          return batch.future;
        }
        if (call.method == 'pauseScan') return progress(1);
        return call.arguments['session'] == null ? null : visualPage();
      });
      await tap(tester, 'Pindai penyimpanan');
      expect(find.text('Tahap 1 dari 4 • Foto mirip'), findsOneWidget);
      await tap(tester, 'Jeda');
      batch.complete(progress(1));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 gambar'), findsOneWidget);
      expect(calls.any((c) => c.method == 'publishScan'), isFalse);
      await tap(tester, 'Lanjutkan pemindaian');
      expect(calls.where((c) => c.method == 'publishScan').length, 1);
      expect(find.text('Foto mirip'), findsOneWidget);
    },
  );

  testWidgets('completed visual matches can be reviewed during local OCR', (
    tester,
  ) async {
    saved = {
      ...checkpoint(12),
      'stage': 'receipts',
      'hashTotal': 0,
      'hashChecked': 0,
      'visualTotal': 8,
      'visualChecked': 8,
      'visualPairs': 1,
      'ocrTotal': 4,
      'ocrChecked': 2,
    };
    backgroundServiceActive = true;
    await open(tester, (call) async {
      if (call.method == 'readSimilar') {
        expect((call.arguments as Map)['session'], 's1');
        return {
          'session': 's1',
          'pair': 0,
          'distance': 3,
          'rows': [
            for (final id in [1, 2])
              {
                'id': id,
                'volume': 'external_primary',
                'video': false,
                'size': 100,
                'name': 'sample-$id.jpg',
              },
          ],
        };
      }
      return null;
    });
    await tap(tester, 'Hasil');
    await tap(tester, 'Buka Pemindaian');
    expect(find.text('Tahap 3 dari 4 • OCR lokal'), findsOneWidget);
    expect(find.text('Tinjau hasil →'), findsNWidgets(2));
    expect(find.textContaining('Tahap ini lebih lama'), findsOneWidget);
    await tap(tester, 'Tinjau hasil →');
    expect(find.text('Pasangan 1 dari 1'), findsOneWidget);
    expect(calls.where((c) => c.method == 'setDecision'), isEmpty);
    await tester.pageBack();
    backgroundServiceActive = false;
    saved = null;
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
  });
}
