import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/app_theme.dart';
import 'package:my_cleaning_memories/features/home/storage_home_page.dart';
import 'package:my_cleaning_memories/features/inventory/media_inventory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const app = MethodChannel('com.mycleaningmemories/app');
  const storage = MethodChannel('com.mycleaningmemories/storage');
  const documents = MethodChannel('com.mycleaningmemories/documents');
  const inventory = MethodChannel('com.mycleaningmemories/inventory');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final decisions = <int, String>{};
  final calls = <String>[];
  var access = 'full';
  var favorite = false;
  var reject = false;
  var masked = false;
  String? failure;
  Map<String, Object>? savedReport;
  Map<String, Object> report({bool interrupted = false}) => {
    'operation': 'op1',
    'count': 2,
    'bytes': 200,
    'verified': 1,
    'verifiedBytes': 100,
    'cancelled': interrupted ? 0 : 1,
    'unknown': interrupted ? 1 : 0,
    'failed': 0,
    'skipped': 0,
    'available': 40,
    'offset': 0,
    'limit': 40,
    'rows': [
      {'position': 1, 'status': 'trashed', 'size': 100},
      {
        'position': 2,
        'status': interrupted ? 'unknown' : 'cancelled',
        'size': 100,
      },
    ],
  };
  int version = 0;
  List<Map<String, Object>> rows() => [
    for (var i = 1; i <= 3; i++)
      {
        'id': i,
        'volume': 'external_primary',
        'video': false,
        'name': 'test-$i.jpg',
        'folder': 'Test/',
        'size': 100,
        'decision': decisions[i] ?? 'none',
        'favorite': favorite,
      },
  ];
  List<Map<String, Object>> selected() =>
      rows().where((r) => r['decision'] == 'select').toList();
  setUp(() {
    access = 'full';
    favorite = false;
    reject = false;
    masked = false;
    failure = null;
    savedReport = null;
    version = 0;
    decisions.clear();
    calls.clear();
    messenger.setMockMethodCallHandler(app, (call) async {
      if (call.method == 'closeReview') {
        calls.add('closed-${(call.arguments as Map)['revision']}');
        return null;
      }
      return access;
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
    messenger.setMockMethodCallHandler(inventory, (call) async {
      switch (call.method) {
        case 'clearMediaIndex':
          calls.add('reset');
          if (failure != null) throw PlatformException(code: failure!);
          return true;
        case 'setProtectionMask':
          masked = (call.arguments as Map)['mask'] as bool;
          return true;
        case 'readProtections':
          expect(call.arguments, {'session': 's1', 'offset': 0});
          final protected = rows()
              .where(
                (r) =>
                    r['decision'] == 'save' ||
                    r['decision'] == 'ambiguous' ||
                    favorite,
              )
              .toList();
          return {
            'session': 's1',
            'offset': 0,
            'limit': 40,
            'more': false,
            'missing': 1,
            'mask': masked,
            'rows': protected,
          };
        case 'getScanState':
          return savedReport == null
              ? null
              : {'cleanup': savedReport, 'progress': null};
        case 'confirmTrash':
          final args = call.arguments as Map;
          expect(args, {'session': 's1', 'revision': 'v0', 'plan': 'token'});
          calls.add('confirm');
          if (failure != null) throw PlatformException(code: failure!);
          savedReport = report();
          return savedReport;
        case 'readPage':
          return {
            'mask': masked,
            'session': 's1',
            'finished': 1798614000000,
            'partial': false,
            'offset': 0,
            'limit': 40,
            'selected': selected().length,
            'images': 3,
            'videos': 0,
            'unknown': 0,
            'bytes': 300,
            'rows': rows(),
            'duplicates': {
              'groups': 1,
              'files': 3,
              'failed': 0,
              'skipped': 0,
              'bytes': 300,
            },
          };
        case 'readDuplicates':
          return {
            'session': 's1',
            'group': 0,
            'copies': 3,
            'size': 100,
            'offset': 0,
            'limit': 40,
            'rows': rows(),
          };
        case 'readSelection':
        case 'removeSelection':
        case 'prepareCleanup':
          final args = call.arguments as Map;
          expect(args['session'], 's1');
          expect(args.containsKey('uri'), false);
          if (call.method != 'readSelection')
            expect(args['revision'], 'v$version');
          if (call.method == 'prepareCleanup') {
            if (failure == 'access_changed')
              throw PlatformException(code: 'access_changed');
            return {
              'session': 's1',
              'revision': 'v$version',
              'count': selected().length,
              'bytes': selected().length * 100,
              'videos': 0,
              'batchLimit': 1,
              'unknown': 0,
              if (failure == null)
                'plan': 'token'
              else ...{
                'reason': failure,
                'id': 1,
                'volume': 'external_primary',
                'offset': 0,
              },
            };
          }
          if (call.method == 'removeSelection') {
            expect(args['volume'], 'external_primary');
            decisions.remove(args['id']);
            version++;
          }
          return {
            'session': 's1',
            'revision': 'v$version',
            'count': selected().length,
            'bytes': selected().length * 100,
            'unknown': 0,
            'offset': 0,
            'limit': 40,
            'rows': selected(),
          };
        case 'getPreview':
        case 'setDecision':
          final args = call.arguments as Map;
          final id = args['id'] as int;
          expect(args['session'], 's1');
          expect(args['volume'], 'external_primary');
          expect(args.containsKey('uri'), isFalse);
          if (call.method == 'setDecision') {
            final action = args['action'] as String;
            expect(args['expected'], decisions[id] ?? 'none');
            calls.add(action);
            if (reject) throw PlatformException(code: 'last_copy');
            decisions[id] = action == 'clear' ? 'none' : action;
          }
          return {
            ...rows()[id - 1],
            'session': 's1',
            'selected': selected().length,
            'modified': 1798614000,
            'block': favorite
                ? 'favorite'
                : decisions[id] != 'select' &&
                      decisions.values.where((d) => d == 'select').length == 2
                ? 'last_copy'
                : null,
            'remaining':
                3 - decisions.values.where((a) => a == 'select').length,
          };
        default:
          throw MissingPluginException();
      }
    });
  });
  tearDown(() {
    for (final channel in [app, storage, inventory, documents]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const StorageHomePage()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = find.text(text);
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        120,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 45,
      );
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  testWidgets('settings reset needs consent and leaves a failed reset intact', (
    tester,
  ) async {
    decisions[1] = 'select';
    await launch(tester);
    await tap(tester, 'Pengaturan');
    await tap(tester, 'Hapus indeks media');
    await tap(tester, 'Batal');
    expect(calls, isEmpty);
    failure = 'cleanup_pending';
    await tap(tester, 'Hapus indeks media');
    await tap(tester, 'Hapus indeks');
    expect(find.textContaining('pembersihan sebelumnya'), findsOneWidget);
    await tap(tester, 'Hasil');
    expect(find.text('Tinjau pilihan'), findsOneWidget);
    failure = null;
    await tap(tester, 'Pengaturan');
    await tap(tester, 'Hapus indeks media');
    await tap(tester, 'Hapus indeks');
    await tap(tester, 'Hasil');
    expect(find.text('Tinjau pilihan'), findsNothing);
    expect(find.textContaining('Pindai ulang'), findsOneWidget);
    expect(calls, ['reset', 'reset']);
  });

  testWidgets('settings reset works without permission on narrow large text', (
    tester,
  ) async {
    access = 'denied';
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester);
    await tap(tester, 'Pengaturan');
    await tap(tester, 'Hapus indeks media');
    await tap(tester, 'Hapus indeks');
    expect(calls, ['reset']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mask setting hides identities in large files, preview and selection review',
    (tester) async {
      await launch(tester);
      await tap(tester, 'Pengaturan');
      await tap(tester, 'Samarkan nama dan folder');
      expect(masked, isTrue);
      await tap(tester, 'Beranda');
      await tap(tester, 'File besar');
      expect(find.textContaining('test-'), findsNothing);
      await tap(tester, 'Media 1');
      expect(find.text('Media disamarkan'), findsOneWidget);
      expect(find.textContaining('Test/'), findsNothing);
      expect(find.text('test-1.jpg'), findsNothing);
      await tap(tester, 'Pilih');
      await back(tester);
      await tap(tester, 'Tinjau pilihan');
      expect(find.text('Media disamarkan'), findsOneWidget);
      expect(find.textContaining('Test/'), findsNothing);
      expect(find.text('test-1.jpg'), findsNothing);
      expect(calls, ['select']);
    },
  );

  testWidgets('protection list masks details and locks ambiguous identities', (
    tester,
  ) async {
    decisions.addAll({1: 'save', 2: 'ambiguous'});
    await launch(tester);
    await tap(tester, 'Pengaturan');
    await tap(tester, 'Daftar perlindungan');
    expect(find.text('test-3.jpg'), findsNothing);
    expect(find.textContaining('1 keputusan Simpan'), findsOneWidget);
    await tap(tester, 'test-2.jpg');
    for (final label in [
      'Pilih',
      'Lewati',
      'Simpan',
      'Buka perlindungan',
      'Periksa teks',
    ]) {
      expect(find.text(label), findsNothing);
    }
    await back(tester);
    await tap(tester, 'test-1.jpg');
    await tap(tester, 'Buka perlindungan');
    await back(tester);
    expect(find.text('test-1.jpg'), findsNothing);
    expect(calls, ['clear']);
    await tap(tester, 'Samarkan nama dan folder');
    expect(masked, isTrue);
    await back(tester);
    await tap(tester, 'Daftar perlindungan');
    expect(find.text('test-2.jpg'), findsNothing);
    expect(find.textContaining('Test/'), findsNothing);
    expect(find.text('Perlindungan perlu diperiksa'), findsOneWidget);
  });

  testWidgets('revoking access clears the open protection list at large text', (
    tester,
  ) async {
    favorite = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester);
    await tap(tester, 'Pengaturan');
    await tap(tester, 'Daftar perlindungan');
    await tester.scrollUntilVisible(
      find.text('test-1.jpg'),
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('test-1.jpg'), findsOneWidget);
    access = 'denied';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('Akses media berubah'), findsOneWidget);
    expect(find.text('test-1.jpg'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('rejects document fields in a media selection even when IDs match', () {
    decisions[1] = 'select';
    for (final extra in [
      {'documentKey': 1},
      {'kind': 'pdf'},
      {'uri': 'content://unverified/test'},
    ]) {
      expect(
        () => SelectionPage({
          'revision': 'v1',
          'count': 1,
          'bytes': 100,
          'unknown': 0,
          'offset': 0,
          'limit': 40,
          'rows': [
            {...rows().first, ...extra},
          ],
        }),
        throwsFormatException,
      );
    }
  });

  testWidgets(
    'SAF review, rejected provider and release preserve the media queue',
    (tester) async {
      final actions = <String>[];
      var remembered = true;
      final document = {
        'documentKey': 1,
        'kind': 'pdf',
        'name': 'contoh.pdf',
        'folder': 'Test',
        'size': 200,
        'sensitive': false,
      };
      messenger.setMockMethodCallHandler(documents, (call) async {
        if (call.method == 'scanStatus') {
          expect(call.arguments, isEmpty);
          return remembered ? {'session': 'docs', 'state': 'complete'} : null;
        }
        actions.add(call.method);
        switch (call.method) {
          case 'page':
            if (!remembered) return null;
            return {
              'session': 'docs',
              'source': 'Test',
              'tree': false,
              'ready': true,
              'processed': 1,
              'skipped': 0,
              'offset': 0,
              'count': 1,
              'rows': [document],
            };
          case 'preview':
            expect(call.arguments, {'session': 'docs', 'documentKey': 1});
            return {...document, 'session': 'docs'};
          case 'pick':
            throw PlatformException(code: 'not_local');
          case 'forget':
            expect(call.arguments, {'session': 'docs'});
            remembered = false;
            return true;
          default:
            fail('Unexpected documents method');
        }
      });
      await launch(tester);
      await tap(tester, 'Hasil');
      await tap(tester, 'test-1.jpg');
      await tap(tester, 'Pilih');
      await back(tester);
      await tap(tester, 'Dokumen');
      await tap(tester, 'contoh.pdf');
      expect(find.text('Detail dokumen'), findsOneWidget);
      for (final action in [
        'Pilih',
        'Hapus',
        'Simpan',
        'Lewati',
        'Pindahkan ke sampah',
        'Tinjau pilihan',
      ]) {
        expect(find.text(action), findsNothing);
      }
      await back(tester);
      await tap(tester, 'Pilih file');
      expect(
        find.textContaining('tidak dapat dipastikan lokal'),
        findsOneWidget,
      );
      await tap(tester, 'Lepas sumber');
      await back(tester);
      expect(actions, ['page', 'preview', 'pick', 'forget']);
      expect(calls, ['select']);
      expect(decisions, {1: 'select'});
      await tester.scrollUntilVisible(
        find.text('Tinjau pilihan'),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, 'Tinjau pilihan');
      expect(find.text('test-1.jpg'), findsOneWidget);
      expect(find.text('contoh.pdf'), findsNothing);
      expect(find.textContaining('1 media · 100 B'), findsOneWidget);
      expect(find.text('Keluarkan'), findsOneWidget);
    },
  );

  testWidgets('one identity across both lists, skip, undo, save and reopen', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, 'Duplikat');
    await tap(tester, 'test-1.jpg');
    expect(calls, isEmpty);
    await tap(tester, 'Pilih');
    await back(tester);
    expect(find.text('Dipilih'), findsOneWidget);
    await back(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'test-1.jpg');
    await tap(tester, 'Batalkan pilihan');
    await tap(tester, 'Lewati');
    await tap(tester, 'Batalkan lewati');
    await tap(tester, 'Pilih');
    await tap(tester, 'Simpan');
    expect(find.text('Pilih'), findsNothing);
    expect(calls, ['select', 'clear', 'skip', 'clear', 'select', 'save']);
    await tester.pumpWidget(const SizedBox.shrink());
    await launch(tester);
    await tap(tester, 'Duplikat');
    expect(find.text('Disimpan'), findsOneWidget);
    await tap(tester, 'test-1.jpg');
    await tap(tester, 'Buka perlindungan');
    expect(calls.last, 'clear');
    expect(decisions[1], 'none');
  });

  testWidgets('three copies share decisions and preserve scroll on return', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, 'Duplikat');
    await tap(tester, 'test-1.jpg');
    await tap(tester, 'Pilih');
    await back(tester);
    await back(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'test-2.jpg');
    await tap(tester, 'Pilih');
    await back(tester);
    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(list).position;
    final before = position.pixels;
    expect(before, greaterThan(0));
    await tap(tester, 'test-3.jpg');
    expect(find.text('Pilih'), findsNothing);
    expect(find.textContaining('salinan yang bisa dibaca'), findsOneWidget);
    await back(tester);
    expect(position.pixels, before);
    expect(decisions, {1: 'select', 2: 'select'});
    expect(find.text('Dipilih'), findsNWidgets(2));
  });

  testWidgets('last copy is refused and no choice is invented', (tester) async {
    reject = true;
    await launch(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'test-2.jpg');
    await tap(tester, 'Pilih');
    expect(find.textContaining('salinan yang bisa dibaca'), findsOneWidget);
    expect(find.text('Dipilih'), findsNothing);
    expect(decisions, isEmpty);
  });
  testWidgets('favorite, missing preview and permission loss at large text', (
    tester,
  ) async {
    favorite = true;
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'test-3.jpg');
    expect(find.textContaining('Pratinjau tidak tersedia'), findsOneWidget);
    expect(find.textContaining('Favorit Android'), findsWidgets);
    expect(find.text('Pilih'), findsNothing);
    expect(tester.takeException(), isNull);
    access = 'denied';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('test-3.jpg'), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('review validates a unique list and invalidates on removal', (
    tester,
  ) async {
    decisions.addAll({1: 'select', 2: 'select', 3: 'skip'});
    await launch(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'Tinjau pilihan');
    expect(find.textContaining('2 media'), findsWidgets);
    expect(find.text('test-3.jpg'), findsNothing);
    await tap(tester, 'Periksa pilihan');
    expect(find.textContaining('Pemeriksaan selesai'), findsOneWidget);
    await tap(tester, 'Keluarkan');
    expect(find.textContaining('Pemeriksaan selesai'), findsNothing);
    expect(find.text('test-1.jpg'), findsNothing);
    await tap(tester, 'Keluarkan');
    expect(find.text('Periksa pilihan'), findsNothing);
    await back(tester);
    expect(find.text('Dipilih'), findsNothing);
  });
  testWidgets('review on narrow screen, large text and exit revokes ticket', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    decisions[1] = 'select';
    await launch(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'Tinjau pilihan');
    await tap(tester, 'Periksa pilihan');
    expect(find.textContaining('Pemeriksaan selesai'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await back(tester);
    expect(calls, contains('closed-v0'));
    expect(decisions[1], 'select');
  });

  for (final reason in [
    'not_media',
    'content_changed',
    'last_copy',
    'access_changed',
    'selection_changed',
  ]) {
    testWidgets('no valid plan after $reason', (tester) async {
      decisions[1] = 'select';
      failure = reason;
      await launch(tester);
      await tap(tester, 'Hasil');
      await tap(tester, 'Tinjau pilihan');
      await tap(tester, 'Periksa pilihan');
      expect(find.textContaining('Pemeriksaan selesai'), findsNothing);
      expect(find.textContaining('Pindahkan ke sampah'), findsNothing);
      if (reason == 'not_media') {
        expect(find.textContaining('foto atau video'), findsWidgets);
        expect(calls, isNot(contains('confirm')));
      }
      if (reason == 'access_changed') {
        expect(find.text('test-1.jpg'), findsNothing);
        expect(find.textContaining('Akses media berubah'), findsWidgets);
      } else {
        expect(find.textContaining('Perlu ditinjau'), findsWidgets);
        await tap(tester, 'Keluarkan');
        expect(decisions, isEmpty);
      }
    });
  }

  Future<void> openConfirmation(WidgetTester tester) async {
    decisions.addAll({1: 'select', 2: 'select'});
    await launch(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'Tinjau pilihan');
    await tap(tester, 'Periksa pilihan');
    await tap(tester, 'Pindahkan ke sampah');
    expect(find.textContaining('2 media'), findsWidgets);
    expect(find.textContaining('2 kelompok'), findsOneWidget);
    expect(calls, isNot(contains('confirm')));
  }

  testWidgets('cancel before Android never dispatches', (tester) async {
    await openConfirmation(tester);
    await tap(tester, 'Kembali');
    expect(calls, isNot(contains('confirm')));
    expect(decisions.length, 2);
  });
  testWidgets(
    'double tap dispatches once, cancellation preserves earlier results',
    (tester) async {
      await openConfirmation(tester);
      final target = find.text('Minta persetujuan');
      await tester.tap(target);
      await tester.tap(target, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(calls.where((call) => call == 'confirm'), hasLength(1));
      expect(find.text('Hasil pembersihan'), findsOneWidget);
      expect(find.textContaining('100 B'), findsWidgets);
      expect(find.textContaining('40 B'), findsWidgets);
      expect(find.textContaining('Dibatalkan'), findsWidgets);
      await tap(tester, 'Kembali ke Beranda');
      expect(find.text('Penyimpanan'), findsOneWidget);
      expect(calls.where((call) => call == 'confirm'), hasLength(1));
    },
  );
  testWidgets('reopening an interrupted operation never sends it again', (
    tester,
  ) async {
    savedReport = report(interrupted: true);
    await launch(tester);
    await tap(tester, 'Hasil');
    await tap(tester, 'Hasil pembersihan terakhir');
    expect(find.textContaining('Belum pasti'), findsWidgets);
    expect(calls, isNot(contains('confirm')));
  });
  testWidgets('revalidation rejects a stale plan', (tester) async {
    await openConfirmation(tester);
    failure = 'source_changed';
    await tap(tester, 'Minta persetujuan');
    expect(find.textContaining('Perlu ditinjau'), findsWidgets);
    expect(find.text('Pindahkan ke sampah'), findsNothing);
    expect(find.text('Hasil pembersihan'), findsNothing);
  });

  testWidgets(
    'narrow dialog explains batches and keeps confirmation accessible',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openConfirmation(tester);
      expect(find.textContaining('2 kelompok'), findsOneWidget);
      await tap(tester, 'Minta persetujuan');
      expect(find.text('Hasil pembersihan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
