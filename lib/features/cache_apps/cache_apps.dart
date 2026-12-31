import 'dart:convert';

import 'package:flutter/services.dart';

class CachedApp {
  const CachedApp({
    required this.packageName,
    required this.name,
    required this.bytes,
    required this.icon,
  });

  final String packageName, name;
  final int? bytes;
  final Uint8List? icon;
}

class CacheAppsService {
  const CacheAppsService({
    this.channel = const MethodChannel('com.mycleaningmemories/cache_apps'),
  });

  final MethodChannel channel;

  Future<bool> hasAccess() async =>
      await channel.invokeMethod<bool>('hasUsageAccess') ?? false;

  Future<bool> openAccess() async =>
      await channel.invokeMethod<bool>('openUsageSettings') ?? false;

  Future<bool> openApp(String packageName) async =>
      await channel.invokeMethod<bool>('openAppDetails', {
        'packageName': packageName,
      }) ??
      false;

  Future<String?> readQueue() => channel.invokeMethod<String>('readQueue');

  Future<bool> saveQueue(String state) async =>
      await channel.invokeMethod<bool>('saveQueue', state) ?? false;

  Future<List<CachedApp>> listApps() async {
    final rows = await channel.invokeListMethod<Object?>('listApps');
    if (rows == null)
      throw const FormatException('Daftar aplikasi tidak tersedia');
    final apps = <CachedApp>[];
    for (final row in rows.whereType<Map>()) {
      final name = row['packageName'];
      if (name is! String || name.isEmpty) continue;
      final revision = row['iconRevision'];
      final cached = _icons[name];
      final image = row['icon'];
      final icon = cached != null && cached.$1 == revision
          ? cached.$2
          : image is Uint8List
          ? image
          : null;
      if (icon != null) _icons[name] = (revision, icon);
      apps.add(
        CachedApp(
          packageName: name,
          name: row['appName'] as String? ?? name,
          bytes: row['cacheBytes'] as int?,
          icon: icon,
        ),
      );
    }
    final installed = apps.map((app) => app.packageName).toSet();
    _icons.removeWhere((name, _) => !installed.contains(name));
    apps.sort((a, b) {
      final bySize = (b.bytes ?? -1).compareTo(a.bytes ?? -1);
      return bySize != 0 ? bySize : a.name.compareTo(b.name);
    });
    return apps;
  }

  static final _icons = <String, (Object?, Uint8List)>{};
}

/// Tracks a guided review. A reduced cache completes the step, even if some
/// cache remains. Only a measured zero is described as clean in the UI.
class CacheQueue {
  CacheQueue();

  final Set<String> candidates = {};
  final Set<String> completed = {};
  String? pending;
  int? before;

  factory CacheQueue.restore(String? state) {
    final queue = CacheQueue();
    if (state == null) return queue;
    try {
      final data = jsonDecode(state) as Map<String, dynamic>;
      queue.candidates.addAll((data['candidates'] as List).whereType<String>());
      queue.completed.addAll(
        (data['completed'] as List).whereType<String>().where(
          queue.candidates.contains,
        ),
      );
      final pending = data['pending'];
      final before = data['before'];
      if (pending is String && before is int && before > 0) {
        queue.pending = pending;
        queue.before = before;
      }
    } on FormatException {
      return CacheQueue();
    } on TypeError {
      return CacheQueue();
    }
    return queue;
  }

  String encode() => jsonEncode({
    'candidates': candidates.toList(),
    'completed': completed.toList(),
    'pending': pending,
    'before': before,
  });

  void reconcile(List<CachedApp> apps) {
    final byPackage = {for (final app in apps) app.packageName: app};
    candidates.removeWhere((name) => !byPackage.containsKey(name));
    completed.removeWhere((name) => !candidates.contains(name));
    if (pending case final name?) {
      final current = byPackage[name]?.bytes;
      if (current != null || !byPackage.containsKey(name)) {
        if (current != null && before != null && current < before!) {
          completed.add(name);
        }
        clearPending();
      }
    }
    for (final app in apps) {
      if ((app.bytes ?? 0) > 0) candidates.add(app.packageName);
      if (app.bytes == 0 && candidates.contains(app.packageName)) {
        completed.add(app.packageName);
      }
    }
    completed.retainAll(candidates);
  }

  void open(CachedApp app) {
    pending = app.packageName;
    before = app.bytes;
  }

  void clearPending() {
    pending = null;
    before = null;
  }

  CachedApp? active(List<CachedApp> apps) {
    for (final app in apps) {
      if ((app.bytes ?? 0) > 0 && !completed.contains(app.packageName)) {
        return app;
      }
    }
    return null;
  }
}
