import 'package:flutter/services.dart';

class BackgroundExecutionStatus {
  const BackgroundExecutionStatus({
    required this.batteryOptimizationApplicable,
    required this.ignoringBatteryOptimizations,
    required this.powerSaveMode,
    required this.manufacturer,
    required this.brand,
    required this.model,
    required this.sdkInt,
    required this.foregroundServiceRunning,
    required this.sessionRunning,
    required this.cpuWakeLockHeld,
    required this.wifiLockHeld,
    required this.sessionStatus,
  });

  final bool batteryOptimizationApplicable;
  final bool ignoringBatteryOptimizations;
  final bool powerSaveMode;
  final String manufacturer;
  final String brand;
  final String model;
  final int sdkInt;
  final bool foregroundServiceRunning;
  final bool sessionRunning;
  final bool cpuWakeLockHeld;
  final bool wifiLockHeld;
  final String sessionStatus;

  bool get isHonorFamily {
    final vendor = '${manufacturer.toLowerCase()} ${brand.toLowerCase()}';
    return vendor.contains('honor') || vendor.contains('huawei');
  }

  factory BackgroundExecutionStatus.fromMap(Map<String, dynamic> values) {
    return BackgroundExecutionStatus(
      batteryOptimizationApplicable:
          values['batteryOptimizationApplicable'] == true,
      ignoringBatteryOptimizations:
          values['ignoringBatteryOptimizations'] == true,
      powerSaveMode: values['powerSaveMode'] == true,
      manufacturer: values['manufacturer'] as String? ?? '',
      brand: values['brand'] as String? ?? '',
      model: values['model'] as String? ?? '',
      sdkInt: (values['sdkInt'] as num?)?.toInt() ?? 0,
      foregroundServiceRunning: values['foregroundServiceRunning'] == true,
      sessionRunning: values['sessionRunning'] == true,
      cpuWakeLockHeld: values['cpuWakeLockHeld'] == true,
      wifiLockHeld: values['wifiLockHeld'] == true,
      sessionStatus: values['sessionStatus'] as String? ?? 'standby',
    );
  }
}

/// Read-only status and explicit links to Android-managed settings.
/// OEM battery controls are never changed silently by the application.
class BackgroundExecutionService {
  static const MethodChannel _channel =
      MethodChannel('wifi_card/background_execution');

  Future<BackgroundExecutionStatus> readStatus() async {
    final values =
        await _channel.invokeMapMethod<String, dynamic>('getStatus');
    if (values == null) {
      throw PlatformException(
        code: 'background_status_empty',
        message: 'Android returned an empty background execution status.',
      );
    }
    return BackgroundExecutionStatus.fromMap(values);
  }

  Future<bool> openBatteryOptimizationSettings() async {
    return await _channel.invokeMethod<bool>(
          'openBatteryOptimizationSettings',
        ) ??
        false;
  }

  Future<bool> openAppSettings() async {
    return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
  }
}
