import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LauncherIconService {
  static const MethodChannel _channel = MethodChannel('app.globalmeow/launcher_icon');

  static Future<void> syncGoldIcon(bool hasMedal) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('setGoldIcon', {'enabled': hasMedal});
    } catch (e) {
      debugPrint('LauncherIconService warning: $e');
    }
  }
}
