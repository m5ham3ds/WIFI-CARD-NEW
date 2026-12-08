import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../routers/domain/router_profile.dart';
import '../../vouchers/domain/voucher_draft.dart';
import '../../vouchers/domain/voucher_generation_settings.dart';
import '../../vouchers/data/voucher_repository.dart';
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
        'starting',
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
  LegacyVoucherTestEngine(this._repository, this._voucherRepository);

  static const MethodChannel _methods =
      MethodChannel('wifi_card/legacy_test');
  static const EventChannel _events =
      EventChannel('wifi_card/legacy_test_events');
  static const MethodChannel _callbacks =
      MethodChannel('wifi_card/legacy_test_callbacks');
  static const MethodChannel _foreground =
      MethodChannel('wifi_card/foreground');

  final LegacyTestRepository _repository;
  final VoucherRepository _voucherRepository;
  String? _activeSessionId;
  String? _activeBatchId;
  VoucherGenerationSettings? _activeGenerationSettings;
  int _nextDraftIndex = 0;
  final Map<int, VoucherDraftSecret> _pendingDrafts = {};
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
          final sessionId = arguments['sessionId'] as String? ?? '';
          final draftId = arguments['draftId'] as String? ?? '';
          final saved = await _repository.recordResult(
            sessionId: sessionId,
            draftId: draftId,
            state: arguments['state'] as String? ?? 'Engine_Error',
            category: arguments['category'] as String? ?? 'ENGINE_ERROR',
            subReason: arguments['subReason'] as String? ?? 'UNKNOWN',
            message: arguments['message'] as String? ?? '',
            durationMs: (arguments['durationMs'] as num?)?.toInt() ?? 0,
            successReason: arguments['successReason'] as String?,
          );
          if (saved) {
            _pendingDrafts.removeWhere((_, draft) => draft.draftId == draftId);
          }
          return saved;
        } catch (_) {
          return false;
        }
      case 'nextCard':
        try {
          final sessionId = arguments['sessionId'] as String? ?? '';
          final batchId = arguments['batchId'] as String? ?? '';
          final index = (arguments['index'] as num?)?.toInt() ?? -1;
          if (sessionId != _activeSessionId ||
              batchId != _activeBatchId ||
              index < 0) {
            throw StateError('The live card request does not match the active session.');
          }

          // The same index may be retried after a transient channel interruption.
          // Return the same encrypted-and-persisted draft, never generate a replacement.
          final pending = _pendingDrafts[index];
          if (pending != null) {
            return {
              'index': index,
              'draftId': pending.draftId,
              'code': pending.code,
            };
          }
          if (index != _nextDraftIndex) {
            throw StateError('The next card was requested out of sequence.');
          }

          final settings = _activeGenerationSettings;
          if (settings == null) {
            throw StateError('The active generation settings are unavailable.');
          }
          final draft = await _voucherRepository.generateNextDraftForTesting(
            batchId: batchId,
            settings: settings,
          );
          if (draft == null) return null;

          _pendingDrafts[index] = draft;
          _nextDraftIndex = index + 1;
          return {
            'index': index,
            'draftId': draft.draftId,
            'code': draft.code,
          };
        } catch (error) {
          throw PlatformException(
            code: 'next_card_generation_failed',
            message: error.toString(),
          );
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

  void markStarting({
    required String sessionId,
    required String batchId,
    required VoucherGenerationSettings generationSettings,
  }) {
    _activeSessionId = sessionId;
    _activeBatchId = batchId;
    _activeGenerationSettings = generationSettings;
    _nextDraftIndex = 0;
    _pendingDrafts.clear();
    _publish(LegacyTestProgress(
      sessionId: sessionId,
      status: 'starting',
      total: generationSettings.count,
      completed: 0,
      success: 0,
      failure: 0,
      technical: 0,
      currentCard: '',
      message: 'Preparing the router session and first card.',
    ));
  }

  void markFailed({
    required String sessionId,
    required String message,
  }) {
    if (_snapshot.sessionId != sessionId || _snapshot.status != 'starting') {
      return;
    }
    _publish(LegacyTestProgress(
      sessionId: sessionId,
      status: 'failed',
      total: _snapshot.total,
      completed: _snapshot.completed,
      success: _snapshot.success,
      failure: _snapshot.failure,
      technical: _snapshot.technical,
      currentCard: _snapshot.currentCard,
      message: message,
      screenshot: _snapshot.screenshot,
      screenshotFrameSequence: _snapshot.screenshotFrameSequence,
      screenshotCapturedAtMs: _snapshot.screenshotCapturedAtMs,
    ));
  }

  Future<void> prepareNotification({
    required int total,
    required Map<String, String> notificationLabels,
  }) async {
    await initialize();
    final permitted =
        await _foreground.invokeMethod<bool>(
              'ensureLegacyTestNotificationPermission',
            ) ??
            false;
    if (!permitted) {
      throw StateError('يجب السماح بإشعارات الاختبار قبل بدء الجلسة.');
    }
    final prepared = await _methods.invokeMethod<bool>('prepare', {
          'total': total,
          'labels': notificationLabels,
        }) ??
        false;
    if (!prepared) {
      throw StateError('تعذر إظهار إشعار تجهيز عملية الاختبار.');
    }
  }

  Future<void> cancelNotificationPreparation() async {
    await initialize();
    await _methods.invokeMethod<void>('abortPreparation');
  }

  Future<void> start({
    required String sessionId,
    required String batchId,
    required VoucherGenerationSettings generationSettings,
    required RouterProfile router,
    required RouterCredentials credentials,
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
    if (generationSettings.count < 1 ||
        generationSettings.count > 9999 ||
        generationSettings.routerProfileId != router.id ||
        batchId.trim().isEmpty) {
      throw const FormatException('اختر إعدادات ودفعة بطاقات صحيحتين للاختبار.');
    }
    if (_activeSessionId != sessionId ||
        _activeBatchId != batchId ||
        !identical(_activeGenerationSettings, generationSettings)) {
      markStarting(
        sessionId: sessionId,
        batchId: batchId,
        generationSettings: generationSettings,
      );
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
      'batchId': batchId,
      'requestedCount': generationSettings.count,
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

    try {
      final notificationPermission =
          await _foreground.invokeMethod<bool>('ensureNotificationPermission') ?? false;
      if (!notificationPermission) {
        throw StateError('يجب السماح بإشعارات الاختبار قبل بدء الجلسة.');
      }
      final started = await _methods.invokeMethod<bool>('start', config) ?? false;
      if (!started) {
        throw StateError('رفض Android بدء محرك الاختبار. تحقق من صلاحية الإشعارات وحاول مجدداً.');
      }
      await _repository.updateSessionState(
        sessionId: sessionId,
        state: 'running',
      );
      if (_snapshot.sessionId != sessionId || _snapshot.status == 'starting') {
        _publish(LegacyTestProgress(
          sessionId: sessionId,
          status: 'running',
          total: generationSettings.count,
          completed: 0,
          success: 0,
          failure: 0,
          technical: 0,
          currentCard: '',
          message: '',
        ));
      }
    } catch (error) {
      await _repository.updateSessionState(
        sessionId: sessionId,
        state: 'failed',
        message: error.toString(),
      );
      _publish(LegacyTestProgress(
        sessionId: sessionId,
        status: 'failed',
        total: generationSettings.count,
        completed: _snapshot.sessionId == sessionId ? _snapshot.completed : 0,
        success: _snapshot.sessionId == sessionId ? _snapshot.success : 0,
        failure: _snapshot.sessionId == sessionId ? _snapshot.failure : 0,
        technical: _snapshot.sessionId == sessionId ? _snapshot.technical : 0,
        currentCard: '',
        message: error.toString(),
      ));
      rethrow;
    }
  }

  String _normalizeStatus(String value) => switch (value) {
        'starting' => 'queued',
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
