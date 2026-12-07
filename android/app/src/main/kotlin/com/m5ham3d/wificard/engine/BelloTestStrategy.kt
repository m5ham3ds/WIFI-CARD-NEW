package com.m5ham3d.wificard.engine

import android.os.SystemClock
import android.webkit.WebView
import com.m5ham3d.wificard.engine.LegacyRouterProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * Test Strategy for Bello captive portals (MHTRF SYRIA).
 * Matches portals with http://www.bello.com/login and status pages with battery/card info.
 */
object BelloTestStrategy : RouterTestStrategy {
    override val strategyName: String = "Bello"

    override suspend fun verifyFreshLoginPage(
        router: LegacyRouterProfile,
        webView: WebView?,
        evaluateJsSafely: suspend (String) -> String
    ): Boolean {
        val checkJs = """
        (function() {
            var html = (document.documentElement.innerHTML || '').toLowerCase();
            var title = (document.title || '').toLowerCase();
            var bodyText = (document.body.innerText || '').toLowerCase();
            if (document.getElementById('card') || document.getElementById('battery') || html.indexOf('bello.com/logout') !== -1 || (html.indexOf('تسجيل الخروج') !== -1 && html.indexOf('تسجيل الدخول') === -1)) {
                return 'on_logout_page';
            }
            var u = document.querySelector('#uname') || 
                    document.querySelector('form[name="login"] input[name="username"]') || 
                    document.querySelector('#username') || 
                    document.querySelector('input[name="username"]:not([type="hidden"])');
            return u ? 'ready' : 'not_ready';
        })();
        """.trimIndent()
        val res = evaluateJsSafely(checkJs)
        return res == "ready"
    }

    override suspend fun detectPreflightState(
        router: LegacyRouterProfile,
        webView: WebView?,
        evaluateJsSafely: suspend (String) -> String
    ): PreflightSessionState {
        val checkJs = """
        (function() {
            if (document.readyState !== 'complete') return 'not_ready';
            var html = (document.documentElement.innerHTML || '').toLowerCase();
            var bodyText = (document.body.innerText || '').toLowerCase();
            var title = (document.title || '').toLowerCase();

            var isNetErr = title.indexOf('webpage not available') !== -1 ||
                           document.getElementById('main-frame-error') !== null ||
                           document.querySelector('.neterror') !== null;
            if (isNetErr) return 'network_error';

            if (document.getElementById('card') !== null || 
                document.getElementById('battery') !== null || 
                document.getElementById('timeLeft') !== null || 
                html.indexOf('bello.com/logout') !== -1 || 
                document.querySelector('form[action*="logout"]') !== null || 
                document.querySelector('form[name="logout"]') !== null || 
                (bodyText.indexOf('تفاصيل الحساب') !== -1 && (bodyText.indexOf('المتبقي من الرصيد') !== -1 || bodyText.indexOf('المتبقي من الوقت') !== -1))) {
                return 'active_session';
            }

            var u = document.querySelector('#uname') || 
                    document.querySelector('form[name="login"] input[name="username"]') || 
                    document.querySelector('#username') || 
                    document.querySelector('input[name="username"]:not([type="hidden"])');
            if (u) return 'login_page_ready';

            return 'unknown_page';
        })();
        """.trimIndent()

        val res = evaluateJsSafely(checkJs)
        return when (res) {
            "network_error" -> PreflightSessionState.NETWORK_ERROR
            "active_session" -> PreflightSessionState.ACTIVE_SESSION
            "login_page_ready" -> PreflightSessionState.LOGIN_PAGE_READY
            else -> PreflightSessionState.UNKNOWN_PAGE
        }
    }

    override suspend fun executePortalLogout(
        router: LegacyRouterProfile,
        webView: WebView?,
        evaluateJsSafely: suspend (String) -> String
    ): Boolean {
        val logoutJs = """
        (function() {
            try {
                var f = document.querySelector('form[name="logout"], form[action*="logout"]');
                if (f) {
                    var btn = f.querySelector('button[type="submit"], input[type="submit"], button, input[value*="خروج"]');
                    if (btn) {
                        btn.click();
                        return 'clicked_btn';
                    }
                    f.submit();
                    return 'form_submitted';
                }
                return 'not_found';
            } catch(e) { return 'error:' + e.message; }
        })();
        """.trimIndent()
        val res = evaluateJsSafely(logoutJs)
        return res in listOf("clicked_btn", "form_submitted")
    }

    override suspend fun testCard(
        card: String,
        router: LegacyRouterProfile,
        webView: WebView?,
        evaluateJsSafely: suspend (String) -> String,
        pauseCondition: suspend () -> Unit,
        isPreloaded: Boolean,
        onRequiresGlobalRelogin: (suspend () -> Unit)?,
        isBlockedBySuccess: () -> Boolean
    ): Boolean {
        return testCardWithDetails(
            card = card,
            router = router,
            webView = webView,
            evaluateJsSafely = evaluateJsSafely,
            pauseCondition = pauseCondition,
            isPreloaded = isPreloaded,
            onRequiresGlobalRelogin = onRequiresGlobalRelogin,
            isBlockedBySuccess = isBlockedBySuccess
        ).isSuccess
    }

    override suspend fun testCardWithDetails(
        card: String,
        router: LegacyRouterProfile,
        webView: WebView?,
        evaluateJsSafely: suspend (String) -> String,
        pauseCondition: suspend () -> Unit,
        isPreloaded: Boolean,
        onRequiresGlobalRelogin: (suspend () -> Unit)?,
        isBlockedBySuccess: () -> Boolean,
        capturedAlert: () -> String,
        onCardSuccessDetected: (() -> Unit)?
    ): CardTestOutcome {
        val wv = webView ?: return CardTestOutcome.engineError("WebView null")
        val context = wv.context ?: return CardTestOutcome.engineError("Context null")

        return withContext(Dispatchers.Main) {
            val startTime = SystemClock.elapsedRealtime()
            try {
                val prefs = context.getSharedPreferences("wifi_card_legacy_engine", android.content.Context.MODE_PRIVATE)
                val pageLoadDelay = try {
                    prefs.getString("page_load_delay", "2000")?.toLongOrNull() ?: 2000L
                } catch (e: Exception) {
                    try { prefs.getLong("page_load_delay", 2000L) } catch (_: Exception) { 2000L }
                }
                val cardTestDelay = try {
                    prefs.getString("card_test_delay", "3000")?.toLongOrNull() ?: 3000L
                } catch (e: Exception) {
                    try { prefs.getLong("card_test_delay", 3000L) } catch (_: Exception) { 3000L }
                }
                val pageLoadWaitForResult =
                    prefs.getBoolean("page_load_wait_for_result", true)
                val cardResultWaitForResult =
                    prefs.getBoolean("card_result_wait_for_result", true)

                pauseCondition()
                if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("تم مقاطعة الفحص بنجاح بطاقة أخرى")

                val url = router.getFullLoginUrl()

                // Confirm fresh login page readiness. A preference value is a timeout hint,
                // not permission to continue with an incomplete document.
                var isLoginReady = verifyFreshLoginPage(router, wv, evaluateJsSafely)
                if (!isLoginReady) {
                    wv.stopLoading()
                    wv.loadUrl(url)
                    val maxWait = PortalTiming.pageReadyTimeout(pageLoadDelay)
                    val waitStart = SystemClock.elapsedRealtime()
                    while (pageLoadWaitForResult ||
                        SystemClock.elapsedRealtime() - waitStart < maxWait
                    ) {
                        pauseCondition()
                        if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                        delay(PortalTiming.POLL_INTERVAL_MS)
                        if (verifyFreshLoginPage(router, wv, evaluateJsSafely)) {
                            isLoginReady = true
                            break
                        }
                    }
                }

                if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                if (!isLoginReady) {
                    val duration = SystemClock.elapsedRealtime() - startTime
                    LegacyLog.w("[Bello] Login page did not become ready; refusing to inject a card into an incomplete page.")
                    return@withContext CardTestOutcome.timeout(
                        message = "لم تصبح صفحة تسجيل الدخول جاهزة؛ لم يتم إرسال البطاقة لتجنب تخطي خطوات البوابة",
                        durationMs = duration
                    )
                }

                // Pre-flight check: Detects existing active session on Bello portal
                val preFlightJs = """
                (function() {
                    var html = document.documentElement.innerHTML.toLowerCase();
                    var bodyText = (document.body.innerText || '').toLowerCase();
                    
                    if (document.getElementById('card') || document.getElementById('battery') || document.getElementById('timeLeft')) return 'logged_in';
                    if (html.indexOf('bello.com/logout') !== -1 || document.querySelector('form[action*="logout"]')) return 'logged_in';
                    if (bodyText.indexOf('تفاصيل الحساب') !== -1 || bodyText.indexOf('المتبقي من الرصيد') !== -1 || bodyText.indexOf('المتبقي من الوقت') !== -1) return 'logged_in';
                    if (html.indexOf('تسجيل الخروج') !== -1 && html.indexOf('تسجيل الدخول') === -1) return 'logged_in';
                    
                    return 'login_page';
                })();
                """.trimIndent()

                val preFlightResult = evaluateJsSafely(preFlightJs)
                if (preFlightResult == "logged_in") {
                    if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                    LegacyLog.d("[Bello] Pre-flight showed ALREADY LOGGED IN. Forcing logout...")
                    if (onRequiresGlobalRelogin != null) {
                        onRequiresGlobalRelogin()
                    } else {
                        executePortalLogout(router, wv, evaluateJsSafely)
                        delay(1500L)
                        if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                        wv.loadUrl(url)
                        delay(1000L)
                    }
                }

                // Wait for form to be ready
                val checkReadyJs = """
                (function() {
                    if (document.readyState !== 'complete') return 'not_ready';
                    var u = document.querySelector('#uname') || 
                            document.querySelector('form[name="login"] input[name="username"]') || 
                            document.querySelector('input[name="username"]');
                    return u ? 'ready' : 'not_ready';
                })();
                """.trimIndent()

                val maxFormWaitMs = PortalTiming.formReadyTimeout(pageLoadDelay)
                val formStartTime = SystemClock.elapsedRealtime()
                var isFormReady = false
                while (pageLoadWaitForResult ||
                    SystemClock.elapsedRealtime() - formStartTime < maxFormWaitMs
                ) {
                    pauseCondition()
                    if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                    val readyState = evaluateJsSafely(checkReadyJs)
                    if (readyState == "ready") {
                        isFormReady = true
                        break
                    }
                    delay(PortalTiming.POLL_INTERVAL_MS)
                }

                if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                if (!isFormReady) {
                    return@withContext CardTestOutcome.timeout(
                        message = "لم يكتمل نموذج تسجيل الدخول في بوابة بيلو؛ لم يتم إرسال البطاقة",
                        durationMs = SystemClock.elapsedRealtime() - startTime
                    )
                }

                // Clear old feedback and snapshot visible login text for this exact card attempt.
                evaluateJsSafely(InjectionManager.buildClearStaleMessagesJs())
                val baselineBodyText = evaluateJsSafely(
                    InjectionManager.buildVisibleBodyTextJs()
                ).lowercase()
                val baselineTextJson = InjectionManager.quote(baselineBodyText)
                val failureIndicatorJson = InjectionManager.quote(router.failureIndicator.lowercase())

                val safeCard = JSONObject.quote(card).removeSurrounding("\"").replace("'", "\\'")
                val safePassword = if (router.passwordEnabled) JSONObject.quote(router.getEffectivePassword()).removeSurrounding("\"").replace("'", "\\'") else ""

                val injectionJs = """
                (function() {
                    try {
                        function triggerEvents(el) {
                            if(!el) return;
                            try {
                                var ev1 = document.createEvent('Event'); ev1.initEvent('input', true, true); el.dispatchEvent(ev1);
                                var ev2 = document.createEvent('Event'); ev2.initEvent('change', true, true); el.dispatchEvent(ev2);
                            } catch(e) {}
                        }

                        var cardValue = '$safeCard';
                        var passwordValue = '$safePassword';

                        // 1. Fill Bello username field (#uname)
                        var u = document.querySelector('#uname') || 
                                document.querySelector('form[name="login"] input[name="username"]') || 
                                document.querySelector('#username') || 
                                document.querySelector('input[name="username"]:not([type="hidden"])');
                        if (u) {
                            u.value = cardValue;
                            triggerEvents(u);
                        }

                        // 2. Fill password field if provided
                        var p = document.querySelector('form[name="login"] input[name="password"]') || 
                                document.querySelector('#password') || 
                                document.querySelector('input[name="password"]:not([type="hidden"])');
                        if (p) {
                            p.value = passwordValue;
                            triggerEvents(p);
                        }

                        // 3. Set hidden sendin form if present
                        var sendin = document.querySelector('form[name="sendin"]');
                        if (sendin) {
                            var su = sendin.querySelector('input[name="username"]');
                            if (su) su.value = cardValue;
                            var sp = sendin.querySelector('input[name="password"]');
                            if (sp) sp.value = passwordValue;
                        }

                        // 4. Submit button click
                        var submitBtn = document.querySelector('.submit button, form[name="login"] button[type="submit"], form[name="login"] input[type="submit"], button[type="submit"]');
                        if (submitBtn) {
                            submitBtn.click();
                            return 'injected_click';
                        }

                        // 5. Fallback form submission
                        var form = document.querySelector('form[name="login"]');
                        if (form) {
                            form.submit();
                            return 'injected_form';
                        }

                        return 'injected_fallback';
                    } catch(e) { return 'error: ' + e.message; }
                })();
                """.trimIndent()

                if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                val injectResult = evaluateJsSafely(injectionJs)
                LegacyLog.d("[Bello] Injection result: $injectResult")

                if (!(injectResult == "injected_click" || injectResult == "injected_form")) {
                    val duration = SystemClock.elapsedRealtime() - startTime
                    LegacyLog.e("[Bello] Submission was not positively confirmed; result observation will not start. result=$injectResult")
                    return@withContext CardTestOutcome.engineError(
                        message = "لم يؤكد محرك بيلو إرسال نموذج تسجيل الدخول؛ لم يتم تخمين النتيجة أو الانتقال للخطوة التالية",
                        durationMs = duration,
                        isJs = true
                    )
                }

                val checkJs = """
                (function() {
                    var bodyText = (document.body && document.body.innerText ? document.body.innerText : '').toLowerCase();
                    var baselineText = $baselineTextJson;
                    var configuredFailureIndicator = $failureIndicatorJson;
                    function isNewPhrase(value) {
                        value = String(value || '').toLowerCase();
                        return value.length > 0 && bodyText.indexOf(value) !== -1 && baselineText.indexOf(value) === -1;
                    }
                    function isVisible(node) {
                        if (!node) return false;
                        var style = window.getComputedStyle(node);
                        return style.display !== 'none' && style.visibility !== 'hidden' && node.getClientRects().length > 0;
                    }
                    var loginField = document.querySelector('#uname, #username, form[name="login"] input[name="username"]:not([type="hidden"]), input[name="username"]:not([type="hidden"])');
                    var hasLoginForm = isVisible(loginField);
                    var twoDevicePhrases = ['لا يمكن استعمال البطاقة في جهازين','لا يمكن استخدام البطاقة في جهازين','لا يمكن استعمال الكرت في جهازين','لا يمكن استخدام الكرت في جهازين'];
                    if (twoDevicePhrases.some(isNewPhrase) ||
                        (isNewPhrase('لا يمكن') && bodyText.indexOf('جهازين') !== -1 &&
                         (bodyText.indexOf('بطاق') !== -1 || bodyText.indexOf('كرت') !== -1))) return 'success_two_devices';
                    if (!hasLoginForm) {
                        var statusNodes = [document.getElementById('card'),document.getElementById('battery'),document.getElementById('timeLeft')];
                        if (statusNodes.some(isVisible)) return 'success';
                        var logoutNode = document.querySelector('form[action*="logout"], a[href*="logout"]');
                        if (isVisible(logoutNode)) return 'success';
                        if (isNewPhrase('تفاصيل الحساب') || isNewPhrase('المتبقي من الرصيد') ||
                            isNewPhrase('المتبقي من الوقت')) return 'success';
                        if (isNewPhrase('تسجيل الخروج') && bodyText.indexOf('تسجيل الدخول') === -1) return 'success';
                    }
                    if (isNewPhrase('already authorizing') || isNewPhrase('جاري التحقق') ||
                        isNewPhrase('يرجى الانتظار')) return 'authorizing';
                    var failures = ['خطأ','فشل','غير صحيح','غير صالح','invalid','not found','منتهي','نفذ الرصيد','incorrect','expired','لا يمكن'];
                    if (((configuredFailureIndicator && configuredFailureIndicator !== 'null' && isNewPhrase(configuredFailureIndicator)) ||
                         failures.some(isNewPhrase)) &&
                        !(bodyText.indexOf('جهازين') !== -1 && isNewPhrase('لا يمكن'))) return 'failure';
                    return 'unknown';
                })();
                """.trimIndent()

                var maxResultWaitMs = PortalTiming.resultTimeout(cardTestDelay)
                val checkStartTime = SystemClock.elapsedRealtime()
                var resultStr = "unknown"
                var authorizingObserved = false
                var failureObservedOnce = false

                delay(150L) // Initial short yield for form dispatch

                while (cardResultWaitForResult ||
                    SystemClock.elapsedRealtime() - checkStartTime < maxResultWaitMs
                ) {
                    pauseCondition()
                    if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")

                    val alertText = capturedAlert()
                    if (ResultChecker.isTwoDevicesSuccess("", alertText)) {
                        resultStr = "success_two_devices"
                        onCardSuccessDetected?.invoke()
                        break
                    }
                    if (ResultChecker.isFailure("", alertText, router)) {
                        resultStr = "failure"
                        break
                    }

                    resultStr = evaluateJsSafely(checkJs)
                    if (resultStr == "failure") {
                        if (failureObservedOnce) break
                        failureObservedOnce = true
                        delay(PortalTiming.POLL_INTERVAL_MS)
                        continue
                    }
                    failureObservedOnce = false
                    if (resultStr == "success" || resultStr == "success_two_devices") {
                        onCardSuccessDetected?.invoke()
                        break
                    }
                    if (resultStr == "authorizing") {
                        // The portal acknowledged submission. Continue polling instead of
                        // treating one second of intermediate status as a terminal result.
                        if (!authorizingObserved) {
                            authorizingObserved = true
                            maxResultWaitMs = PortalTiming.acknowledgedDeadline(
                                cardTestDelay,
                                SystemClock.elapsedRealtime() - checkStartTime
                            )
                        }
                        delay(PortalTiming.POLL_INTERVAL_MS)
                        continue
                    }
                    delay(PortalTiming.POLL_INTERVAL_MS)
                }

                if (authorizingObserved && resultStr !in listOf("success", "success_two_devices", "failure") && onRequiresGlobalRelogin != null) {
                    LegacyLog.w("[Bello] Portal remained authorizing until the safe result deadline; recovering the session after the wait completed.")
                    onRequiresGlobalRelogin()
                }

                val duration = SystemClock.elapsedRealtime() - startTime
                LegacyLog.d("[Bello] Check result: $resultStr (duration: ${duration}ms)")

                return@withContext when (resultStr) {
                    "success_two_devices" -> CardTestOutcome.twoDevicesSuccess(
                        message = "تم التحقق بنجاح: لا يمكن استعمال البطاقة في جهازين (البطاقة صالحة ونشطة)",
                        durationMs = duration
                    )
                    "success" -> CardTestOutcome.success(
                        message = "تم اختبار البطاقة بنجاح: تم تسجيل الدخول إلى شبكة بيلو",
                        durationMs = duration
                    )
                    "failure" -> CardTestOutcome.failure(
                        message = "فشلت عملية الاختبار: بطاقة غير صالحة أو منتهية",
                        durationMs = duration
                    )
                    else -> CardTestOutcome.timeout(
                        message = "انتهت مهلة استجابة بوابة بيلو (Timeout)",
                        durationMs = duration
                    )
                }
            } catch (e: Exception) {
                if (e is kotlinx.coroutines.CancellationException) throw e
                val duration = SystemClock.elapsedRealtime() - startTime
                LegacyLog.e(e, "Error in Bello specific test")
                return@withContext CardTestOutcome.engineError("خطأ غير متوقع: ${e.localizedMessage}", duration)
            }
        }
    }
}
