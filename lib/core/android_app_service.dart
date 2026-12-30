import 'package:flutter/services.dart';

enum MediaAccess { unknown, denied, partial, full }

class AndroidAppService {
  const AndroidAppService({
    this.channel = const MethodChannel('com.mycleaningmemories/app'),
  });

  final MethodChannel channel;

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
