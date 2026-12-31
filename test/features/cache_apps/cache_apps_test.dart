import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/features/cache_apps/cache_apps.dart';
import 'package:my_cleaning_memories/features/cache_apps/cache_apps_page.dart';

CachedApp app(String name, int? bytes) =>
    CachedApp(packageName: 'test.$name', name: name, bytes: bytes, icon: null);

void main() {
  test('queue resumes after a partial reduction and survives restoration', () {
    final queue = CacheQueue()
      ..reconcile([app('large', 900), app('small', 300)]);
    queue.open(app('large', 900));
    final restored = CacheQueue.restore(queue.encode())
      ..reconcile([app('large', 100), app('small', 300)]);
    expect(restored.completed, contains('test.large'));
    expect(restored.pending, isNull);
    expect(
      restored.active([app('small', 300), app('large', 100)])?.name,
      'small',
    );
  });

  test('unknown or unchanged sizes never count as cleaned', () {
    final queue = CacheQueue()
      ..reconcile([app('large', 900)])
      ..open(app('large', 900))
      ..reconcile([app('large', null)]);
    expect(queue.pending, 'test.large');
    expect(queue.completed, isEmpty);
    queue.reconcile([app('large', 900)]);
    expect(queue.pending, isNull);
    expect(queue.completed, isEmpty);
    queue.reconcile([app('large', 0)]);
    expect(queue.completed, contains('test.large'));
  });

  testWidgets('usage access and return from app settings advance the queue', (
    tester,
  ) async {
    const channel = MethodChannel('test/cache_apps');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var access = false;
    var large = 900;
    String? saved;
    final opened = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'hasUsageAccess':
          return access;
        case 'openUsageSettings':
          opened.add('usage');
          return true;
        case 'readQueue':
          return saved;
        case 'saveQueue':
          saved = call.arguments as String;
          return true;
        case 'listApps':
          return [
            {
              'packageName': 'test.small',
              'appName': 'Small',
              'cacheBytes': 300,
              'iconRevision': 1,
            },
            {
              'packageName': 'test.large',
              'appName': 'Large',
              'cacheBytes': large,
              'iconRevision': 1,
            },
          ];
        case 'openAppDetails':
          opened.add((call.arguments as Map)['packageName'] as String);
          return true;
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const MaterialApp(
        home: CacheAppsPage(service: CacheAppsService(channel: channel)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan Akses Penggunaan'), findsOneWidget);
    await tester.tap(find.text('Buka Akses Penggunaan'));
    await tester.pump();
    expect(opened, ['usage']);
    access = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('ANTREAN AKTIF'), findsOneWidget);
    expect(
      find.textContaining('Mulai Bersihkan Antrean (Large)'),
      findsOneWidget,
    );
    await tester.tap(find.textContaining('Mulai Bersihkan Antrean'));
    await tester.pumpAndSettle();
    expect(opened, ['usage', 'test.large']);
    large = 0;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Sudah Bersih ✓'), findsOneWidget);
    expect(
      find.textContaining('Mulai Bersihkan Antrean (Small)'),
      findsOneWidget,
    );
    expect(find.text('Selesai: 1 dari 2 Aplikasi'), findsOneWidget);
  });
}
