import 'package:flutter/services.dart';

class ForegroundSessionLabels {
  const ForegroundSessionLabels({
    required this.title,
    required this.running,
    required this.paused,
    required this.waitingForWifi,
    required this.cancelling,
    required this.completed,
    required this.interrupted,
    required this.interruptedBody,
    required this.pauseAction,
    required this.resumeAction,
    required this.cancelAction,
    required this.dismissAction,
  });

  final String title;
  final String running;
  final String paused;
  final String waitingForWifi;
  final String cancelling;
  final String completed;
  final String interrupted;
  final String interruptedBody;
  final String pauseAction;
  final String resumeAction;
  final String cancelAction;
  final String dismissAction;

  String forState(String state) => switch (state) {
        'paused' => paused,
        'waitingForWifi' => waitingForWifi,
        'cancelling' || 'cancelled' => cancelling,
        'completed' => completed,
        _ => running,
      };

  Map<String, String> toMap() => {
        'title': title,
        'runningText': running,
        'pausedText': paused,
        'waitingText': waitingForWifi,
        'cancellingText': cancelling,
        'completedText': completed,
        'interruptedText': interrupted,
        'interruptedBody': interruptedBody,
        'pauseAction': pauseAction,
        'resumeAction': resumeAction,
        'cancelAction': cancelAction,
        'dismissAction': dismissAction,
      };
}

/// Owns the Android foreground-service bridge for one verification session.
/// It contains no voucher codes or router credentials.
class ForegroundSessionService {
  static const MethodChannel _methods = MethodChannel('wifi_card/foreground');
  static const EventChannel _events = EventChannel('wifi_card/foreground_events');

  Stream<String> get commands => _events
      .receiveBroadcastStream()
      .where((event) => event is String)
      .cast<String>();

  Future<bool> ensureNotificationPermission() async {
    try {
      return await _methods.invokeMethod<bool>('ensureNotificationPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> start({
    required String sessionId,
    required int totalItems,
    required ForegroundSessionLabels labels,
  }) async {
    try {
      return await _methods.invokeMethod<bool>('start', {
            'sessionId': sessionId,
            'totalItems': totalItems,
            ...labels.toMap(),
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> update({
    required String state,
    required int completedItems,
    required int totalItems,
    required ForegroundSessionLabels labels,
  }) async {
    try {
      await _methods.invokeMethod<bool>('update', {
        'state': state,
        'statusText': labels.forState(state),
        'completedItems': completedItems,
        'totalItems': totalItems,
      });
    } on PlatformException {
      // The database session remains authoritative if notification updates
      // are unavailable after Android has accepted the foreground service.
    } on MissingPluginException {
      // A missing native bridge must not replay a network request.
    }
  }

  Future<void> stop() async {
    try {
      await _methods.invokeMethod<void>('stop');
    } on PlatformException {
      // A stale notification is recoverable on the next app launch.
    } on MissingPluginException {
      // Ignore bridge teardown after the activity has been detached.
    }
  }
}
