import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../routers/domain/router_profile.dart';
import '../../vouchers/domain/voucher_draft.dart';
import '../../../core/security/secure_credential_store.dart';
import '../data/legacy_test_repository.dart';

class LegacyTestProgress {
  const LegacyTestProgress({
    required this.sessionId,
    required this.status,
    required this.total,
    required this.completed,
    required this.success,
    required this.failure,
    required this.technical,
    required this.currentCard,
    required this.message,
    this.screenshot,
    this.screenshotFrameSequence = 0,
    this.screenshotCapturedAtMs = 0,
  });

  final String sessionId;
  final String status;
  final int total;
  final int completed;
  final int success;
  final int failure;
  final int technical;
  final String currentCard;
  final String message;
  final Uint8List? screenshot;
  final int screenshotFrameSequence;
  final int screenshotCapturedAtMs;

  bool get active => const {
        'queued',
        'running',
        'paused',
        'waiting_wifi',
        'cancelling',
      }.contains(status);

  double get fraction =>
      total <= 0 ? 0 : (completed / total).clamp(0.0, 1.0).toDouble();

  factory LegacyTestProgress.fromPlatform(Object? event) {
    final map = event is Map ? event : const <Object?, Object?>{};
    final rawScreenshot = map['screenshotBytes'];
    Uint8List? screenshot;
    if (rawScreenshot is Uint8List) {
      screenshot = rawScreenshot;
    } else if (rawScreenshot is List<int>) {
      screenshot = Uint8List.fromList(rawScreenshot);
    }
    return LegacyTestProgress(
      sessionId: map['sessionId'] as String? ?? '',
      status: map['status'] as String? ?? 'standby',
      total: (map['total'] as num?)?.toInt() ?? 0,
      completed: (map['completed'] as num?)?.toInt() ?? 0,
      success: (map['success'] as num?)?.toInt() ?? 0,
      failure: (map['failure'] as num?)?.toInt() ?? 0,
      technical: (map['technical'] as num?)?.toInt() ?? 0,
      currentCard: map['currentCard'] as String? ?? '',
      message: map['message'] as String? ?? '',
      screenshot: screenshot,
      screenshotFrameSequence:
          (map['screenshotFrameSequence'] as num?)?.toInt() ?? 0,
      screenshotCapturedAtMs:
          (map['screenshotCapturedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Flutter bridge for the original Android WebView captive-portal engine.
///
/// Only the native process owns WebViews and portal interaction. Flutter owns
/// encrypted draft storage and commits each result before acknowledging it.
class LegacyVoucherTestEngine {
  LegacyVoucherTestEngine(this._repository);

  static const MethodChannel _methods =
      MethodChannel('wifi_card/legacy_test');
  static const EventChannel _events =
      EventChannel('wifi_card/legacy_test_events');
  static const MethodChannel _callbacks =
      MethodChannel('wifi_card/legacy_test_callbacks');
  static const MethodChannel _foreground =
      MethodChannel('wifi_card/foreground');

  final LegacyTestRepository _repository;
  final StreamController<LegacyTestProgress> _progress =
      StreamController<LegacyTestProgress>.broadcast();

  StreamSubscription<Object?>? _eventSubscription;
  LegacyTestProgress _snapshot = const LegacyTestProgress(
    sessionId: '',
    status: 'standby',
    total: 0,
    completed: 0,
    success: 0,
    failure: 0,
    technical: 0,
    currentCard: '',
    message: '',
  );
  bool _initialized = false;
  bool _disposed = false;

  LegacyTestProgress get snapshot => _snapshot;
  Stream<LegacyTestProgress> get progress => _progress.stream;

  Future<void> initialize() async {
    if (_initialized) return;
    if (_disposed) throw StateError('Legacy test engine has been disposed.');

    _callbacks.setMethodCallHandler(_handleNativeCallback);
    _eventSubscription = _events.receiveBroadcastStream().listen(
      _handleNativeEvent,
      onError: (Object error, StackTrace stack) {
        _publish(_snapshot.copyWith(
          status: 'failed',
          message: 'تعذر استقبال حالة محرك الاختبار من Android.',
        ));
      },
    );
    _initialized = true;
  }

  Future<Object?> _handleNativeCallback(MethodCall call) async {
    final arguments = call.arguments is Map
        ? Map<Object?, Object?>.from(call.arguments as Map)
        : const <Object?, Object?>{};

    switch (call.method) {
      case 'recordResult':
        try {
          return await _repository.recordResult(
            sessionId: arguments['sessionId'] as String? ?? '',
            draftId: arguments['draftId'] as String? ?? '',
            state: arguments['state'] as String? ?? 'Engine_Error',
            category: arguments['category'] as String? ?? 'ENGINE_ERROR',
            subReason: arguments['subReason'] as String? ?? 'UNKNOWN',
            message: arguments['message'] as String? ?? '',
            durationMs: (arguments['durationMs'] as num?)?.toInt() ?? 0,
            successReason: arguments['successReason'] as String?,
          );
        } catch (_) {
          return false;
        }
      case 'updateState':
        try {
          await _repository.updateSessionState(
            sessionId: arguments['sessionId'] as String? ?? '',
            state: _normalizeStatus(arguments['state'] as String? ?? 'failed'),
            message: arguments['message'] as String? ?? '',
          );
          return true;
        } catch (_) {
          return false;
        }
      default:
        return null;
    }
  }

  void _handleNativeEvent(Object? event) {
    final incoming = LegacyTestProgress.fromPlatform(event);
    // Reuse the last frame only for progress events from the same session.
    // Never carry a previous router/session image into a fresh test run.
    final sameSession = incoming.sessionId.isNotEmpty &&
        incoming.sessionId == _snapshot.sessionId;
    _publish(
      sameSession && incoming.screenshot == null && _snapshot.screenshot != null
          ? incoming.copyWith(
              screenshot: _snapshot.screenshot,
              screenshotFrameSequence: _snapshot.screenshotFrameSequence,
              screenshotCapturedAtMs: _snapshot.screenshotCapturedAtMs,
            )
          : incoming,
    );
  }

  void _publish(LegacyTestProgress value) {
    if (_disposed) return;
    _snapshot = value;
    if (!_progress.isClosed) _progress.add(value);
  }

  Future<void> start({
    required String sessionId,
    required RouterProfile router,
    required RouterCredentials credentials,
    required List<VoucherDraftSecret> drafts,
    required bool preloadEnabled,
    required int workerCount,
    required int interCardDelayMs,
    required int pageLoadDelayMs,
    required int cardTestDelayMs,
    required bool pageLoadWaitForResult,
    required bool cardResultWaitForResult,
    required int screenshotDelayMs,
    required bool vibrateOnSuccess,
    required bool soundOnSuccess,
    required Map<String, String> notificationLabels,
  }) async {
    await initialize();
    if (drafts.isEmpty || drafts.length > 5000) {
      throw const FormatException('اختر دفعة بطاقات صحيحة للاختبار.');
    }
    if (!router.isActive || router.integrationKind != RouterIntegrationKind.manual) {
      throw const FormatException(
        'محرك بوابة الدخول القديم يتطلب ملف راوتر يدوياً ومفعّلاً.',
      );
    }

    final routerPayload = <String, Object?>{
      'name': router.name,
      'host': router.host,
      'ip': router.host,
      'protocol': router.protocol.databaseValue,
      'username': credentials.username,
      'password': credentials.password,
      'passwordEnabled': router.passwordEnabled,
      'strategyId': router.strategyId,
      'loginPath': router.loginPath,
      'usernameSelector': router.usernameSelector,
      'passwordSelector': router.passwordSelector,
      'submitSelector': router.submitSelector,
      'logoutSelector': router.logoutSelector,
      'successIndicator': router.successIndicator,
      'failureIndicator': router.failureIndicator,
      'customJs': router.customJs,
      'md5Salt': router.md5Salt,
      'authType': router.authType.databaseValue,
      'isActive': router.isActive,
      'isDefault': router.isDefault,
    };

    final config = <String, Object?>{
      'sessionId': sessionId,
      'router': routerPayload,
      'cards': drafts.map((item) => item.code).toList(growable: false),
      'draftIds': drafts.map((item) => item.draftId).toList(growable: false),
      'preloadEnabled': preloadEnabled,
      'workerCount': workerCount.clamp(1, 3).toInt(),
      'interCardDelayMs': interCardDelayMs.clamp(0, 60000).toInt(),
      'pageLoadDelayMs': pageLoadDelayMs.clamp(1000, 10000).toInt(),
      'cardTestDelayMs': cardTestDelayMs.clamp(2000, 15000).toInt(),
      'pageLoadWaitForResult': pageLoadWaitForResult,
      'cardResultWaitForResult': cardResultWaitForResult,
      'screenshotDelayMs': screenshotDelayMs.clamp(250, 5000).toInt(),
      'vibrateOnSuccess': vibrateOnSuccess,
      'soundOnSuccess': soundOnSuccess,
      'labels': notificationLabels,
    };

    final notificationPermission =
        await _foreground.invokeMethod<bool>('ensureNotificationPermission') ?? false;
    if (!notificationPermission) {
      throw StateError('يجب السماح بإشعارات الاختبار قبل بدء الجلسة.');
    }
    final started = await _methods.invokeMethod<bool>('start', config) ?? false;
    if (!started) {
      await _repository.updateSessionState(
        sessionId: sessionId,
        state: 'failed',
        message: 'تعذر تشغيل خدمة اختبار WebView في Android.',
      );
      _publish(LegacyTestProgress(
        sessionId: sessionId,
        status: 'failed',
        total: drafts.length,
        completed: 0,
        success: 0,
        failure: 0,
        technical: 0,
        currentCard: '',
        message: 'تعذر تشغيل خدمة اختبار WebView في Android.',
      ));
      throw StateError('رفض Android بدء محرك الاختبار. تحقق من صلاحية الإشعارات وحاول مجدداً.');
    }
    await _repository.updateSessionState(
      sessionId: sessionId,
      state: 'running',
    );
    // ACTION_START already publishes the native service snapshot. Avoid
    // overwriting an early WebView frame if it arrived before the method call
    // acknowledgement was delivered back to Dart.
    if (_snapshot.sessionId != sessionId) {
      _publish(LegacyTestProgress(
        sessionId: sessionId,
        status: 'running',
        total: drafts.length,
        completed: 0,
        success: 0,
        failure: 0,
        technical: 0,
        currentCard: '',
        message: '',
      ));
    }
  }

  String _normalizeStatus(String value) => switch (value) {
        'running' => 'running',
        'paused' => 'paused',
        'waiting_wifi' || 'waitingForWifi' => 'waiting_wifi',
        'completed' => 'completed',
        'partial' => 'partial',
        'cancelled' => 'cancelled',
        'indeterminate' => 'indeterminate',
        _ => 'failed',
      };

  Future<void> pause() => _sendCommand('pause');
  Future<void> resume() => _sendCommand('resume');
  Future<void> cancel() => _sendCommand('cancel');

  Future<void> _sendCommand(String command) async {
    await initialize();
    await _methods.invokeMethod<void>(command);
  }

  Future<void> dispose() async {
    _disposed = true;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    _callbacks.setMethodCallHandler(null);
    await _progress.close();
  }
}

extension on LegacyTestProgress {
  LegacyTestProgress copyWith({
    String? status,
    String? message,
    Uint8List? screenshot,
    int? screenshotFrameSequence,
    int? screenshotCapturedAtMs,
  }) =>
      LegacyTestProgress(
        sessionId: sessionId,
        status: status ?? this.status,
        total: total,
        completed: completed,
        success: success,
        failure: failure,
        technical: technical,
        currentCard: currentCard,
        message: message ?? this.message,
        screenshot: screenshot ?? this.screenshot,
        screenshotFrameSequence:
            screenshotFrameSequence ?? this.screenshotFrameSequence,
        screenshotCapturedAtMs:
            screenshotCapturedAtMs ?? this.screenshotCapturedAtMs,
      );
}
