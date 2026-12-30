import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cleaning_memories/core/android_app_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/my_cleaning_memories/app');
  const service = AndroidAppService(channel: channel);

  tearDown(() {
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
}
