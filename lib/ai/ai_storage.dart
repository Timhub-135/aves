import 'package:aves/services/common/channel.dart';

/// Bridge to the Android side for the personal AI feature.
class AiStorage {
  static const _channel = AvesMethodChannel('deckers.thibault/aves/ai_storage');

  static Future<bool> isExternalStorageManager() async {
    try {
      final granted = await _channel.invokeMethod<bool>('isExternalStorageManager');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestExternalStorageManager() async {
    try {
      final requested = await _channel.invokeMethod<bool>('requestExternalStorageManager');
      return requested ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> externalStorageDirectory() async {
    try {
      return await _channel.invokeMethod<String>('externalStorageDirectory');
    } catch (_) {
      return null;
    }
  }
}
