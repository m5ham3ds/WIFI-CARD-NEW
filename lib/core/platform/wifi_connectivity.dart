import 'package:flutter/services.dart';

/// Reads the active Android Wi-Fi transport through the app's narrow platform
/// channel. An unavailable channel is treated as disconnected, never as
/// permission to start a network session.
class WifiConnectivity {
  static const MethodChannel _channel = MethodChannel('wifi_card/network');

  Future<bool> isConnected() async {
    try {
      return await _channel.invokeMethod<bool>('isWifiConnected') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
