import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';
import 'package:my_cleaning_memories/features/home/storage_home_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const app = MethodChannel('com.mycleaningmemories/app');
  const storage = MethodChannel('com.mycleaningmemories/storage');
  const inventory = MethodChannel('com.mycleaningmemories/inventory');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final requests = <Map>[];
  var access = 'full';
  var malformed = false;
  var legacy = false;
  var receipt = false;
  var locked = true;
  String? manual;
  final day = DateTime(2025, 3, 1, 17).millisecondsSinceEpoch;
  final row = {
    'id': 4,
    'volume': 'external_primary',
    'video': false,
    'size': 1024,
    'decision': 'save',
    'folder': 'Test/',
    'name': 'uji.jpg',
    'source': 'whatsapp',
    'sourceHint': 'folder',
    'shotHint': 'name',
    'dateKind': 'modified',
    'stamp': day,
  };
  setUp(() {
    access = 'full';
    malformed = false;
    legacy = false;
    receipt = false;
    locked = true;
    manual = null;
    requests.clear();
    messenger.setMockMethodCallHandler(app, (call) async => access);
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
    messenger.setMockMethodCallHandler(inventory, (call) async {
      switch (call.method) {
        case 'getScanState':
          return null;
        case 'readPage':
          return {
            'session': 's',
            'offset': 0,
            'limit': 1,
            'finished': 1798614000000,
            'partial': access == 'partial',
            'images': 3,
            'videos': 0,
            'bytes': 3072,
            'unknown': 0,
            'rows': [row],
            if (!legacy)
              'duplicates': {
                'groups': 0,
                'files': 0,
                'bytes': 0,
                'failed': 0,
                'skipped': 0,
              },
            if (!legacy)
              'similar': {'pairs': 0, 'failed': 0, 'skipped': 0, 'total': 3},
            'photos': {
              'whatsapp': 2,
              'screenshots': 1,
              if (receipt)
                'receipts': {
                  'likely': 1,
                  'uncertain': 0,
                  'failed': 0,
                  'checked': 1,
                },
            },
          };
        case 'readPhotos':
          final args = call.arguments as Map;
          requests.add(args);
          expect(args['session'], 's');
          expect(args.containsKey('uri'), isFalse);
          final unknown = args['date'] == 'unknown';
          final offset = args['offset'] as int;
          final count =
              args['category'] == 'duplicates' || args['category'] == 'similar'
              ? 0
              : args['category'] == 'screenshots' ||
                    unknown ||
                    args['date'] == 'range'
              ? 1
              : 2;
          return {
            ...args,
            'session': malformed ? 'old' : 's',
            'limit': 1,
            'count': count,
            'rows': [
              if (count > 0)
                {
                  ...row,
                  'name': offset == 0 ? 'uji.jpg' : 'unik.jpg',
                  if (args['source'] == 'unknown') ...{
                    'source': 'unknown',
                    'sourceHint': null,
                    'dateKind': 'taken',
                  },
                  if (offset == 1) ...{'id': 5, 'shotHint': null},
                  if (unknown) ...{'dateKind': 'unknown', 'stamp': null},
                },
            ],
          };
        case 'setDecision':
          expect((call.arguments as Map).containsKey('uri'), isFalse);
          if (call.arguments['action'] == 'checkReceipt') {
            manual = manual == null ? 'failed' : 'uncertain';
          } else {
            expect(call.arguments['action'], 'unlockReceipt');
            locked = false;
          }
          continue preview;
        preview:
        case 'getPreview':
          return {
            ...row,
            'session': 's',
            'id': call.arguments['id'],
            if (receipt) ...{
              'receipt': 'likely',
              'reasons': 3,
              'locked': locked,
              'decision': 'none',
              'selected': 0,
            },
            if (manual != null) ...{
              'receipt': manual,
              'locked': locked,
              'receipts': {
                'checked': 1,
                'likely': 0,
                'failed': manual == 'failed' ? 1 : 0,
                'uncertain': manual == 'uncertain' ? 1 : 0,
              },
              'selected': 0,
            },
            'modified': day ~/ 1000,
          };
        default:
          fail('Unexpected ${call.method}');
      }
    });
  });
  tearDown(() {
    for (final c in [app, storage, inventory]) {
      messenger.setMockMethodCallHandler(c, null);
    }
  });
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const StorageHomePage()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text);
    if (target.evaluate().isEmpty)
      await tester.scrollUntilVisible(
        target,
        130,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 40,
      );
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
    await tester.tap(target.first);
    await tester.pumpAndSettle();
  }

  testWidgets('manual OCR failure, retry and unlock preserve Simpan', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, 'Foto WhatsApp');
    await tap(tester, 'uji.jpg');
    await tap(tester, 'Periksa teks');
    expect(find.textContaining('Teks gagal dibaca'), findsOneWidget);
    expect(find.text('Pilih'), findsNothing);
    await tap(tester, 'Periksa ulang teks');
    expect(find.textContaining('Hasil meragukan'), findsOneWidget);
    await tap(tester, 'Buka perlindungan bukti');
    expect(find.text('Buka perlindungan'), findsOneWidget);
    expect(find.text('Pilih'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Disimpan'), findsOneWidget);
  });
  testWidgets('receipt reasons and separate unlock without selection', (
    tester,
  ) async {
    receipt = true;
    await launch(tester);
    await tap(tester, 'Bukti transfer');
    expect(requests.single['category'], 'receipts');
    await tap(tester, 'uji.jpg');
    expect(find.textContaining('nominal rupiah'), findsOneWidget);
    expect(find.text('Pilih'), findsNothing);
    await tap(tester, 'Buka perlindungan bukti');
    expect(find.text('Pilih'), findsOneWidget);
    expect(find.text('Dipilih'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Perlindungan bukti dibuka'), findsOneWidget);
  });
  testWidgets(
    'WhatsApp from home includes unique images and keeps page on preview return',
    (tester) async {
      await launch(tester);
      await tap(tester, 'Foto WhatsApp');
      expect(requests.single['source'], 'whatsapp');
      expect(requests.single['category'], 'all');
      expect(find.textContaining('WhatsApp dari folder'), findsOneWidget);
      expect(find.textContaining('Diubah 1/3/2025'), findsOneWidget);
      await tap(tester, 'Berikutnya');
      expect(requests.last['offset'], 1);
      expect(find.text('Disimpan'), findsOneWidget);
      await tap(tester, 'unik.jpg');
      expect(find.text('Buka perlindungan'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('unik.jpg'), findsOneWidget);
      expect(requests.length, 2);
    },
  );
  testWidgets(
    'screenshot + WhatsApp, local inclusive date range and unknown dates',
    (tester) async {
      await launch(tester);
      await tap(tester, 'Hasil');
      await tap(tester, 'Screenshot');
      expect(requests.single['category'], 'screenshots');
      expect(find.textContaining('Screenshot dari nama'), findsOneWidget);
      await tap(tester, 'Filter Lanjutan');
      await tap(tester, 'WhatsApp');
      await tap(tester, 'Rentang khusus');
      await tester.enterText(find.byType(TextFormField).first, '31/02/2025');
      await tester.enterText(find.byType(TextFormField).last, '01/03/2025');
      await tap(tester, 'Terapkan');
      expect(requests.length, 1);
      await tester.enterText(find.byType(TextFormField).first, '01/03/2025');
      await tap(tester, 'Terapkan');
      expect(requests.last['source'], 'whatsapp');
      expect(requests.last['category'], 'screenshots');
      expect(
        requests.last['start'],
        DateTime(2025, 3, 1).millisecondsSinceEpoch,
      );
      expect(requests.last['end'], DateTime(2025, 3, 2).millisecondsSinceEpoch);
      await tap(tester, 'Filter Lanjutan');
      await tap(tester, 'Tanpa tanggal');
      await tap(tester, 'Terapkan');
      expect(requests.last['date'], 'unknown');
      expect(requests.last['start'], isNull);
      expect(find.text('Tanggal tidak diketahui'), findsOneWidget);
      access = 'denied';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('uji.jpg'), findsNothing);
    },
  );
  testWidgets(
    'advanced filter changes are local until applied and reset clears both fields',
    (tester) async {
      await launch(tester);
      await tap(tester, 'Foto WhatsApp');
      await tap(tester, 'Filter Lanjutan');
      await tap(tester, 'Tanpa tanggal');
      await tester.tap(find.byTooltip('Tutup filter'));
      await tester.pumpAndSettle();
      expect(requests.single['source'], 'whatsapp');
      await tap(tester, 'Filter Lanjutan');
      await tap(tester, 'Tanpa tanggal');
      await tap(tester, 'Reset');
      await tap(tester, 'Terapkan');
      expect(requests.last['date'], 'all');
      expect(requests.last['source'], 'all');
      expect(requests.length, 2);
    },
  );

  testWidgets('a stale photo response never shows filenames', (tester) async {
    malformed = true;
    await launch(tester);
    await tap(tester, 'Foto WhatsApp');
    expect(find.text('uji.jpg'), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets(
    'old scan still has a direct WhatsApp route with no other classifications',
    (tester) async {
      legacy = true;
      await launch(tester);
      await tap(tester, 'Foto WhatsApp');
      expect(requests.single['source'], 'whatsapp');
      expect(find.text('uji.jpg'), findsOneWidget);
    },
  );

  testWidgets(
    'cross-category source filter works even when the category is empty',
    (tester) async {
      await launch(tester);
      await tap(tester, 'Duplikat');
      await tester.tap(find.byTooltip('Filter foto WhatsApp di Duplikat'));
      await tester.pumpAndSettle();
      expect(requests.single['source'], 'whatsapp');
      expect(requests.single['category'], 'duplicates');
      expect(find.textContaining('Tidak ada foto'), findsOneWidget);
      await tap(tester, 'Duplikat');
      await tap(tester, 'Foto mirip');
      expect(requests.last['category'], 'similar');
      expect(requests.last['source'], 'whatsapp');
    },
  );

  testWidgets(
    'partial access and unknown source at large text on a narrow screen',
    (tester) async {
      access = 'partial';
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester);
      await tap(tester, 'Screenshot');
      await tap(tester, 'Filter Lanjutan');
      await tap(tester, 'Sumber tak dikenal');
      await tap(tester, 'Terapkan');
      expect(requests.last['source'], 'unknown');
      await tester.scrollUntilVisible(
        find.text('Sumber tidak diketahui'),
        100,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 30,
      );
      expect(find.textContaining('Diambil 1/3/2025'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
