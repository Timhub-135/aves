import 'package:aves/services/common/channel.dart';

/// Keeps an analysis job alive in the background through a foreground service.
class AiForegroundService {
  static const _channel = AvesMethodChannel('deckers.thibault/aves/ai_service');

  static Future<void> start({required String text, required int progress}) async {
    try {
      await _channel.invokeMethod('start', {'text': text, 'progress': progress});
    } catch (_) {}
  }

  static Future<void> update({required String text, required int progress}) async {
    try {
      await _channel.invokeMethod('update', {'text': text, 'progress': progress});
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
  }
}
