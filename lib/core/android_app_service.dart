import 'dart:async';

import 'package:flutter/services.dart';

enum MediaAccess { unknown, denied, partial, full }

class AndroidAppService {
  const AndroidAppService({
    this.channel = const MethodChannel('com.mycleaningmemories/app'),
  });

  final MethodChannel channel;

  // Notification actions update visible pages without changing navigation.
  static final _controls = StreamController<String>.broadcast();
  Stream<String> get scanControls => _controls.stream;

  Future<bool> openNotificationSettings() async =>
      await channel.invokeMethod<bool>('openNotificationSettings') ?? false;

  void setScanLaunchHandler(
    Future<void> Function(Map<String, Object?> launch)? handler,
  ) {
    channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              if (call.method == 'scanControlChanged') {
                final source = call.arguments;
                if (source != 'media' && source != 'documents') return false;
                _controls.add(source as String);
                return true;
              }
              if (call.method != 'openScanFromNotification' ||
                  call.arguments is! Map) {
                throw MissingPluginException();
              }
              await handler(Map<String, Object?>.from(call.arguments as Map));
              return true;
            },
    );
  }

  Future<bool> requestScanNotificationAccess() async =>
      await channel.invokeMethod<bool>('requestScanNotificationAccess') ??
      false;

  Future<bool> startBackgroundScan({
    required String source,
    String? session,
  }) async =>
      await channel.invokeMethod<bool>('startBackgroundScan', {
        'source': source,
        if (session != null) 'session': session,
      }) ??
      false;

  Future<bool> controlBackgroundScan({
    required String action,
    required String source,
    required String session,
  }) async =>
      await channel.invokeMethod<bool>('controlBackgroundScan', {
        'action': action,
        'source': source,
        'session': session,
      }) ??
      false;

  Future<Map<String, Object?>?> _optionalMap(String method) async {
    final value = await channel.invokeMethod<Object?>(method);
    return value is Map ? Map<String, Object?>.from(value) : null;
  }

  Future<Map<String, Object?>?> getBackgroundScanState() =>
      _optionalMap('getBackgroundScanState');

  Future<Map<String, Object?>?> consumeScanLaunch() =>
      _optionalMap('consumeScanLaunch');

  Future<void> acknowledgeScanLaunch(Map<String, Object?> launch) =>
      channel.invokeMethod<void>('acknowledgeScanLaunch', {
        'source': launch['source'],
        'session': launch['session'],
      });

  Future<bool> hasCompletedIntroduction() async =>
      await channel.invokeMethod<bool>('hasCompletedIntroduction') ?? false;

  Future<void> completeIntroduction() =>
      channel.invokeMethod<void>('completeIntroduction');

  Future<MediaAccess> getMediaAccess() async =>
      _parseAccess(await channel.invokeMethod<String>('getMediaAccess'));

  Future<MediaAccess> requestMediaAccess() async =>
      _parseAccess(await channel.invokeMethod<String>('requestMediaAccess'));

  Future<void> closeReview(String revision) async {
    try {
      await channel.invokeMethod<void>('closeReview', {'revision': revision});
    } on PlatformException {
      // The native plan is also invalidated on stop or another review.
    } on MissingPluginException {
      // The engine can already be detached during disposal.
    }
  }

  Future<bool> openAppSettings() async =>
      await channel.invokeMethod<bool>('openAppSettings') ?? false;

  Future<bool> openCacheSettings() async =>
      await channel.invokeMethod<bool>('openCacheSettings') ?? false;

  static MediaAccess _parseAccess(String? value) => switch (value) {
    'full' => MediaAccess.full,
    'partial' => MediaAccess.partial,
    'denied' => MediaAccess.denied,
    _ => MediaAccess.unknown,
  };
}
