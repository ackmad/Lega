import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';
import 'package:my_cleaning_memories/features/home/storage_home_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const app = MethodChannel('com.mycleaningmemories/app');
  const storage = MethodChannel('com.mycleaningmemories/storage');
  const documents = MethodChannel('com.mycleaningmemories/documents');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final entry = {
    'documentKey': 8,
    'name': 'ujian.txt',
    'kind': 'text',
    'folder': 'Contoh/',
    'size': null,
    'modified': null,
    'sensitive': true,
  };
  var picked = false;
  bool masked = false;
  String? failure;
  var cancel = false;
  var cancelledScan = false;
  var pending = false;
  var allowBackground = false;
  var backgroundActive = false;
  var scanState = 'complete';
  setUp(() {
    masked = false;
    picked = false;
    cancel = false;
    cancelledScan = false;
    pending = false;
    allowBackground = false;
    backgroundActive = false;
    scanState = 'complete';
    failure = null;
    calls.clear();
    messenger.setMockMethodCallHandler(app, (call) async {
      return switch (call.method) {
        'getMediaAccess' || 'requestMediaAccess' => 'denied',
        'requestScanNotificationAccess' => allowBackground,
        'startBackgroundScan' => () {
          backgroundActive = true;
          scanState = 'running';
          return true;
        }(),
        'controlBackgroundScan' => () {
          final command = (call.arguments as Map)['action'];
          backgroundActive = false;
          scanState = command == 'cancel' ? 'cancelled' : 'paused';
          return true;
        }(),
        'getBackgroundScanState' => {
          'active': backgroundActive,
          'mask': true,
          'item': 'rahasia.pdf',
          if (backgroundActive)
            'progress': {
              'session': 's',
              'tree': true,
              'processed': 5,
              'skipped': 2,
              'ready': false,
              'state': 'running',
            },
          'source': 'documents',
          'session': 's',
        },
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(
      storage,
      (call) async => {
        'volumePath': '/test',
        'totalBytes': 200,
        'freeBytes': 50,
        'availableBytes': 25,
        'measuredAtEpochMillis': 1798614000000,
      },
    );
    messenger.setMockMethodCallHandler(documents, (call) async {
      if (call.method == 'scanStatus')
        return picked
            ? {'session': 's', 'state': scanState, 'processed': 3}
            : null;
      calls.add(call);
      final args = call.arguments as Map? ?? {};
      expect(
        args.keys,
        isNot(contains(anyOf('id', 'uri', 'action', 'volume', 'decision'))),
      );
      if (failure != null) throw PlatformException(code: failure!);
      switch (call.method) {
        case 'pick':
          if (cancel) return null;
          picked = true;
          scanState = pending ? 'running' : 'complete';
        case 'forget':
          picked = false;
          return true;
        case 'cancelScan':
          cancelledScan = true;
          scanState = 'cancelled';
          return true;
        case 'preview':
          expect(args, {'session': 's', 'documentKey': 8});
          expect(args['session'], 's');
          return {
            ...entry,
            'session': 's',
            'text': 'Isi uji',
            'truncated': true,
          };
        case 'batch':
          pending = false;
          scanState = 'complete';
        case 'page':
          break;
        default:
          fail('Unexpected method');
      }
      if (!picked) return null;
      final show =
          args['kind'] == null ||
          args['kind'] == 'all' ||
          args['kind'] == 'text';
      return {
        'session': 's',
        'source': 'Contoh',
        'mask': masked,
        'tree': true,
        'ready': !pending && !cancelledScan,
        'state': cancelledScan ? 'cancelled' : scanState,
        'processed': 3,
        'skipped': 1,
        'count': show ? 1 : 0,
        'offset': 0,
        'rows': [if (show && !pending) entry],
      };
    });
  });
  tearDown(() {
    for (final c in [app, storage, documents]) {
      messenger.setMockMethodCallHandler(c, null);
    }
  });

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label);
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(
        f,
        160,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t, {double scale = 1}) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const StorageHomePage(),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, 'Dokumen');
    expect(calls.single.method, 'page');
  }

  testWidgets(
    'masked SAF metadata stays hidden while TXT preview remains read only',
    (t) async {
      masked = true;
      await open(t);
      await tap(t, 'Pilih folder');
      expect(find.text('Sumber disamarkan'), findsOneWidget);
      expect(find.text('ujian.txt'), findsNothing);
      expect(find.textContaining('Contoh'), findsNothing);
      await tap(t, 'Dokumen disamarkan');
      expect(find.text('Isi uji'), findsOneWidget);
      expect(find.text('ujian.txt'), findsNothing);
      expect(find.textContaining('Contoh'), findsNothing);
      expect(find.text('Hapus'), findsNothing);
    },
  );
  testWidgets('release a local source in settings without media access', (
    t,
  ) async {
    picked = true;
    await t.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const StorageHomePage()),
    );
    await t.pumpAndSettle();
    await tap(t, 'Pengaturan');
    await tap(t, 'Sumber dokumen');
    await tap(t, 'Lepas sumber');
    expect(calls.map((c) => c.method), ['page', 'forget']);
    expect(calls.last.arguments, {'session': 's'});
    expect(find.textContaining('File asli tetap di tempatnya'), findsOneWidget);
    expect(find.text('ujian.txt'), findsNothing);
  });

  testWidgets('cancel and reject unknown providers before reading', (t) async {
    await open(t);
    cancel = true;
    await tap(t, 'Pilih file');
    expect(find.textContaining('dibatalkan'), findsOneWidget);
    failure = 'not_local';
    await tap(t, 'Pilih folder');
    expect(find.textContaining('tidak dapat dipastikan lokal'), findsOneWidget);
    failure = 'restricted';
    await tap(t, 'Pilih folder');
    expect(find.textContaining('Android/data'), findsOneWidget);
    expect(calls.map((e) => e.method), ['page', 'pick', 'pick', 'pick']);
  });
  testWidgets(
    'read only review with denied media access and missing metadata',
    (t) async {
      await open(t);
      pending = true;
      await tap(t, 'Pilih folder');
      expect(calls.any((c) => c.method == 'batch'), isTrue);
      expect(find.textContaining('Ukuran tidak diketahui'), findsWidgets);
      expect(
        find.textContaining('Tanggal perubahan tidak diketahui'),
        findsWidgets,
      );
      await tap(t, 'ujian.txt');
      expect(find.text('Isi uji'), findsOneWidget);
      expect(find.textContaining('Bagian awal'), findsOneWidget);
      expect(find.text('Pilih'), findsNothing);
      expect(find.text('Hapus'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      failure = 'revoked';
      await tap(t, 'ujian.txt');
      expect(find.textContaining('Akses baca'), findsWidgets);
      expect(find.text('Isi uji'), findsNothing);
      expect(find.text('ujian.txt'), findsNothing);
    },
  );

  testWidgets(
    'resume only on request, filter and release a remembered source',
    (t) async {
      picked = true;
      pending = true;
      await open(t);
      await tap(t, 'Lanjutkan pemindaian');
      expect(calls.last.method, 'batch');
      await tap(t, 'Semua jenis');
      await t.tap(find.text('PDF').last);
      await t.pumpAndSettle();
      expect(calls.last.arguments['kind'], 'pdf');
      expect(find.textContaining('Tidak ada dokumen'), findsOneWidget);
      await tap(t, 'Lepas sumber');
      expect(calls.last.method, 'forget');
      expect(calls.last.arguments['session'], 's');
      expect(find.textContaining('File asli tetap'), findsOneWidget);
    },
  );
  testWidgets('cancels a local document scan without releasing its source', (
    t,
  ) async {
    picked = true;
    pending = true;
    await open(t);
    await tap(t, 'Batalkan pemindaian');
    expect(calls.any((call) => call.method == 'cancelScan'), isTrue);
    expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
    expect(calls.any((call) => call.method == 'forget'), isFalse);
  });
  testWidgets(
    'background document scan pauses, resumes, and cancels by session',
    (t) async {
      allowBackground = true;
      pending = true;
      await open(t);
      await tap(t, 'Pilih folder');
      expect(find.text('Jeda'), findsOneWidget);
      await tap(t, 'Jeda');
      await t.pump(const Duration(milliseconds: 700));
      await t.pumpAndSettle();
      expect(find.text('Lanjutkan pemindaian'), findsOneWidget);
      await tap(t, 'Lanjutkan pemindaian');
      await tap(t, 'Batalkan pemindaian');
      await t.pump(const Duration(milliseconds: 700));
      await t.pumpAndSettle();
      expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
      expect(calls.any((call) => call.method == 'batch'), isFalse);
      expect(calls.any((call) => call.method == 'cancelScan'), isFalse);
    },
  );
  testWidgets(
    'document shortcut follows background, hides names and resumes the checkpoint',
    (t) async {
      allowBackground = true;
      pending = true;
      await open(t);
      await tap(t, 'Pilih folder');
      expect(find.text('5 entri diperiksa · 2 dilewati'), findsOneWidget);
      expect(find.text('Nama file disamarkan'), findsOneWidget);
      expect(find.textContaining('rahasia.pdf'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Pemindaian dokumen berlangsung'), findsOneWidget);
      await tap(t, 'Hasil');
      await tap(t, 'Buka Pemindaian');
      await tap(t, 'Jeda');
      await t.pump(const Duration(milliseconds: 700));
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, 'Lanjutkan pemindaian dokumen');
      expect(backgroundActive, isTrue);
      await tap(t, 'Batalkan pemindaian');
      await t.pump(const Duration(milliseconds: 700));
      await t.pumpAndSettle();
      expect(find.textContaining('Pemindaian dibatalkan'), findsOneWidget);
      expect(find.textContaining('Tidak ada dokumen'), findsNothing);
      expect(calls.where((c) => c.method == 'batch'), isEmpty);
    },
  );
  testWidgets('recheck access and close private preview in background', (
    t,
  ) async {
    picked = true;
    await open(t);
    await tap(t, 'ujian.txt');
    expect(find.text('Isi uji'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pumpAndSettle();
    failure = 'revoked';
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Isi uji'), findsNothing);
    expect(find.text('ujian.txt'), findsNothing);
    expect(find.textContaining('Akses baca sudah'), findsOneWidget);
  });
  testWidgets('narrow screen with large text shows accessible metadata', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    picked = true;
    await open(t, scale: 1.8);
    await tap(t, 'ujian.txt');
    expect(t.takeException(), isNull);
    expect(find.textContaining('akademik'), findsOneWidget);
  });
}
