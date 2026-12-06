import 'package:flutter/services.dart';

/// Reads Android's Wi-Fi transport and streams connection changes.
/// Missing platform support is always treated as disconnected.
class WifiConnectivity {
  static const MethodChannel _channel = MethodChannel('wifi_card/network');
  static const EventChannel _events =
      EventChannel('wifi_card/network_events');

  Stream<bool> get statusChanges => _events
      .receiveBroadcastStream()
      .map((value) => value == true)
      .distinct();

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
