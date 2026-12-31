import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/android_app_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/my_cleaning_memories/app');
  const service = AndroidAppService(channel: channel);

  tearDown(() {
    service.setScanLaunchHandler(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('maps full, partial, denied, and unknown access safely', () async {
    var value = 'partial';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => value);

    expect(await service.getMediaAccess(), MediaAccess.partial);
    value = 'full';
    expect(await service.requestMediaAccess(), MediaAccess.full);
    value = 'invalid';
    expect(await service.getMediaAccess(), MediaAccess.unknown);
  });

  test('uses local introduction and system-settings methods', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return switch (call.method) {
            'hasCompletedIntroduction' => false,
            'openAppSettings' || 'openCacheSettings' => true,
            _ => null,
          };
        });

    expect(await service.hasCompletedIntroduction(), isFalse);
    await service.completeIntroduction();
    expect(await service.openAppSettings(), isTrue);
    expect(await service.openCacheSettings(), isTrue);
    expect(calls, [
      'hasCompletedIntroduction',
      'completeIntroduction',
      'openAppSettings',
      'openCacheSettings',
    ]);
  });

  test(
    'bridges notification permission, service controls, and scan launch',
    () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'requestScanNotificationAccess' ||
              'startBackgroundScan' ||
              'controlBackgroundScan' => true,
              'getBackgroundScanState' => {
                'active': true,
                'source': 'media',
                'session': 's1',
              },
              'consumeScanLaunch' => {'source': 'media', 'session': 's1'},
              _ => null,
            };
          });
      final launch = <String, Object?>{'source': 'media', 'session': 's1'};
      Map<String, Object?>? received;
      service.setScanLaunchHandler((value) async => received = value);

      expect(await service.requestScanNotificationAccess(), isTrue);
      expect(
        await service.startBackgroundScan(source: 'media', session: 's1'),
        isTrue,
      );
      expect(
        await service.controlBackgroundScan(
          action: 'pause',
          source: 'media',
          session: 's1',
        ),
        isTrue,
      );
      expect((await service.getBackgroundScanState())?['session'], 's1');
      expect(await service.consumeScanLaunch(), launch);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final codec = const StandardMethodCodec();
      final response = await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(MethodCall('openScanFromNotification', launch)),
        null,
      );
      expect(codec.decodeEnvelope(response!), isTrue);
      expect(received, launch);
      await service.acknowledgeScanLaunch(launch);
      expect(calls.map((call) => call.method), [
        'requestScanNotificationAccess',
        'startBackgroundScan',
        'controlBackgroundScan',
        'getBackgroundScanState',
        'consumeScanLaunch',
        'acknowledgeScanLaunch',
      ]);
    },
  );
}
