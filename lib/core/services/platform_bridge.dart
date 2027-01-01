import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Small native platform information bridge. It does not launch Minecraft.
class PlatformBridge {
  static const MethodChannel _channel = MethodChannel('com.snowyclient/platform');

  Future<Map<String, Object?>> getPlatformInfo() async {
    if (kIsWeb) return const {'platform': 'web'};
    if (defaultTargetPlatform != TargetPlatform.android) {
      return {'platform': defaultTargetPlatform.name};
    }
    final result = await _channel.invokeMapMethod<String, Object?>('getPlatformInfo');
    return result ?? const {'platform': 'android', 'available': false};
  }
}
