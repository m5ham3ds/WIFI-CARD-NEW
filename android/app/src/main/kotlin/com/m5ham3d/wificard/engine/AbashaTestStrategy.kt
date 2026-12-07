package com.m5ham3d.wificard.engine

import android.os.SystemClock
import android.webkit.WebView
import com.m5ham3d.wificard.engine.LegacyRouterProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * Test Strategy for ALBASHA.NET captive portals supported by MikroTicket.
 * Matches portals with http://www.Abasha.com/login and MikroTicket Status logout pages.
 */
object AbashaTestStrategy : RouterTestStrategy {
    override val strategyName: String = "Abasha"

    override suspend fun verifyFreshLoginPage(
        router: LegacyRouterProfile,
        webView: WebView?,
        evaluateJsSafely: suspend (String) -> String
    ): Boolean {
        val checkJs = """
        (function() {
            var html = document.documentElement.innerHTML.toLowerCase();
            var title = document.title.toLowerCase();
            if (title.indexOf('mikroticket status') !== -1 || html.indexOf('mikroticket status') !== -1 || document.getElementById('mForm')) {
                return 'on_logout_page';
            }
            var u = document.querySelector('form[name="login"] input[name="username"]') || 
                    document.querySelector('form[name="login"] input[type="text"]') ||
                    document.querySelector('input[name="username"]:not([type="hidden"])') ||
                    document.querySelector('.input-text');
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

            if (title.indexOf('mikroticket status') !== -1 || 
                html.indexOf('mikroticket status') !== -1 || 
                document.getElementById('mForm') !== null || 
                document.getElementById('infoTable') !== null || 
                html.indexOf('abasha.com/logout') !== -1 || 
                document.querySelector('form[action*="logout"]') !== null || 
                (bodyText.indexOf('عنوان ip') !== -1 && bodyText.indexOf('وقت الاتصال') !== -1)) {
                return 'active_session';
            }

            var u = document.querySelector('form[name="login"] input[name="username"]') || 
                    document.querySelector('form[name="login"] input[type="text"]') ||
                    document.querySelector('input[name="username"]:not([type="hidden"])') ||
                    document.querySelector('.input-text');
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
                var mForm = document.getElementById('mForm') || document.querySelector('form[action*="logout"], form[name="logout"]');
                var btn = document.querySelector('button.btn-main') || 
                          document.querySelector('button[onclick*="mForm"]') ||
                          (mForm ? mForm.querySelector('button, input[type="submit"]') : null);
                if (btn) {
                    btn.click();
                    return 'clicked_btn';
                }
                if (typeof openLogout === 'function') {
                    try { openLogout(); return 'called_openLogout'; } catch(e) {}
                }
                if (mForm) {
                    mForm.submit();
                    return 'form_submitted';
                }
                return 'not_found';
            } catch(e) { return 'error:' + e.message; }
        })();
        """.trimIndent()
        val res = evaluateJsSafely(logoutJs)
        return res in listOf("clicked_btn", "called_openLogout", "form_submitted")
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
                    LegacyLog.w("[Abasha] Login page did not become ready; refusing to inject a card into an incomplete page.")
                    return@withContext CardTestOutcome.timeout(
                        message = "لم تصبح صفحة تسجيل الدخول جاهزة؛ لم يتم إرسال البطاقة لتجنب تخطي خطوات البوابة",
                        durationMs = duration
                    )
                }

                // Pre-flight check: Detects if already logged in prior to test
                val preFlightJs = """
                (function() {
                    var html = document.documentElement.innerHTML.toLowerCase();
                    var bodyText = (document.body.innerText || '').toLowerCase();
                    var title = document.title.toLowerCase();
                    
                    if (title.indexOf('mikroticket status') !== -1 || html.indexOf('mikroticket status') !== -1) return 'logged_in';
                    if (document.getElementById('mForm') || document.getElementById('infoTable')) return 'logged_in';
                    if (html.indexOf('abasha.com/logout') !== -1 || html.indexOf('openlogout()') !== -1) return 'logged_in';
                    if (bodyText.indexOf('عنوان ip') !== -1 || bodyText.indexOf('وقت الاتصال') !== -1 || bodyText.indexOf('البيانات المتبقية') !== -1) return 'logged_in';
                    if (document.querySelector('form[action*="logout"], button[onclick*="mForm"]')) return 'logged_in';
                    
                    return 'login_page';
                })();
                """.trimIndent()

                val preFlightResult = evaluateJsSafely(preFlightJs)
                if (preFlightResult == "logged_in") {
                    if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                    LegacyLog.d("[Abasha] Pre-flight showed ALREADY LOGGED IN. Forcing logout...")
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

                if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")

                val safeCard = JSONObject.quote(card).removeSurrounding("\"").replace("'", "\\'")
                val safePassword = if (router.passwordEnabled) JSONObject.quote(router.getEffectivePassword()).removeSurrounding("\"").replace("'", "\\'") else ""

                // Wait for the real username field and a portal submit path before injecting.
                val abashaFormReadyJs = """
                (function() {
                    if (document.readyState !== 'complete') return 'not_ready';
                    var u = document.querySelector('form[name="login"] input[name="username"]') ||
                            document.querySelector('input[name="username"]:not([type="hidden"])') ||
                            document.querySelector('.input-text');
                    var hasLoginAction = typeof doLogin === 'function' ||
                            document.querySelector('form[name="login"], form[name="sendin"], input[type="submit"], button[type="submit"]');
                    return (u && hasLoginAction) ? 'ready' : 'not_ready';
                })();
                """.trimIndent()
                var abashaFormReady = false
                val abashaFormStart = SystemClock.elapsedRealtime()
                val abashaFormDeadlineMs = PortalTiming.formReadyTimeout(pageLoadDelay)
                while (pageLoadWaitForResult ||
                    SystemClock.elapsedRealtime() - abashaFormStart < abashaFormDeadlineMs
                ) {
                    pauseCondition()
                    if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                    if (evaluateJsSafely(abashaFormReadyJs) == "ready") {
                        abashaFormReady = true
                        break
                    }
                    delay(PortalTiming.POLL_INTERVAL_MS)
                }
                if (!abashaFormReady) {
                    return@withContext CardTestOutcome.timeout(
                        message = "لم يكتمل نموذج تسجيل الدخول؛ لم يتم إرسال البطاقة",
                        durationMs = SystemClock.elapsedRealtime() - startTime
                    )
                }

                // Clear residual portal feedback and snapshot the login page before submitting this card.
                evaluateJsSafely(InjectionManager.buildClearStaleMessagesJs())
                val baselineBodyText = evaluateJsSafely(
                    InjectionManager.buildVisibleBodyTextJs()
                ).lowercase()
                val baselineTextJson = InjectionManager.quote(baselineBodyText)
                val failureIndicatorJson = InjectionManager.quote(router.failureIndicator.lowercase())

                // Injection: fill and submit
                val injectionJs = """
                (function() {
                    try {
                        // Purge any stale alert/error containers from previous card
                        try {
                            var oldAlerts = document.querySelectorAll('.alert, .error, .alert-back, .alert1, .alert2, .alert3, #danger');
                            for (var i = 0; i < oldAlerts.length; i++) {
                                oldAlerts[i].style.display = 'none';
                            }
                        } catch(e) {}

                        function triggerEvents(el) {
                            if(!el) return;
                            try {
                                var ev1 = document.createEvent('Event'); ev1.initEvent('input', true, true); el.dispatchEvent(ev1);
                                var ev2 = document.createEvent('Event'); ev2.initEvent('change', true, true); el.dispatchEvent(ev2);
                            } catch(e) {}
                        }

                        var cardValue = '$safeCard';
                        var passwordValue = '$safePassword';

                        // 1. Fill visible username/card field
                        var u = document.querySelector('form[name="login"] input[name="username"]') || 
                                document.querySelector('input[name="username"]:not([type="hidden"])') ||
                                document.querySelector('.input-text');
                        if (u) {
                            u.value = cardValue;
                            triggerEvents(u);
                        }

                        // 2. Fill password field if provided
                        var p = document.querySelector('form[name="login"] input[name="password"]') || 
                                document.querySelector('#userInput input[name="password"]') ||
                                document.querySelector('input[name="password"]');
                        if (p) {
                            p.value = passwordValue;
                            triggerEvents(p);
                        }

                        // 3. Set hidden sendin form directly
                        var sendin = document.querySelector('form[name="sendin"]');
                        if (sendin) {
                            var su = sendin.querySelector('input[name="username"]');
                            if (su) su.value = cardValue;
                            var sp = sendin.querySelector('input[name="password"]');
                            if (sp) sp.value = passwordValue;
                        }

                        // 4. Prefer portal's own doLogin() which hashes with MikroTicket CHAP salt
                        if (typeof doLogin === 'function') {
                            try {
                                doLogin();
                                return 'injected_dologin';
                            } catch (err) {}
                        }

                        // 5. Click submit button
                        var submitBtn = document.querySelector('form[name="login"] input[type="submit"], input[value="اتصال"], .button-submit, form[name="login"] button');
                        if (submitBtn) {
                            submitBtn.click();
                            return 'injected_click';
                        }

                        // 6. Direct form submission fallback
                        if (sendin) {
                            sendin.submit();
                            return 'injected_sendin';
                        }
                        var form = document.querySelector('form[name="login"]');
                        if (form) {
                            form.submit();
                            return 'injected_form';
                        }

                        return 'injected_form_fallback';
                    } catch(e) { return 'error: ' + e.message; }
                })();
                """.trimIndent()

                if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")
                val injectResult = evaluateJsSafely(injectionJs)
                LegacyLog.d("[Abasha] Injection result: $injectResult")

                if (!(injectResult == "injected_dologin" || injectResult == "injected_click" || injectResult == "injected_sendin" || injectResult == "injected_form")) {
                    val duration = SystemClock.elapsedRealtime() - startTime
                    LegacyLog.e("[Abasha] Submission was not positively confirmed; result observation will not start. result=$injectResult")
                    return@withContext CardTestOutcome.engineError(
                        message = "لم يؤكد محرك الباشا إرسال نموذج تسجيل الدخول؛ لم يتم تخمين النتيجة أو الانتقال للخطوة التالية",
                        durationMs = duration,
                        isJs = true
                    )
                }

                val checkJs = """
                (function() {
                    var bodyText = (document.body && document.body.innerText ? document.body.innerText : '').toLowerCase();
                    var baselineText = $baselineTextJson;
                    var configuredFailureIndicator = $failureIndicatorJson;
                    var title = (document.title || '').toLowerCase();
                    function isNewPhrase(value) {
                        value = String(value || '').toLowerCase();
                        return value.length > 0 && bodyText.indexOf(value) !== -1 && baselineText.indexOf(value) === -1;
                    }
                    function isVisible(node) {
                        if (!node) return false;
                        var style = window.getComputedStyle(node);
                        return style.display !== 'none' && style.visibility !== 'hidden' && node.getClientRects().length > 0;
                    }
                    var loginField = document.querySelector('form[name="login"] input[name="username"]:not([type="hidden"]), input[name="username"]:not([type="hidden"]), #username, #uname, .input-text');
                    var hasLoginForm = isVisible(loginField);
                    var twoDevicePhrases = ['لا يمكن استعمال البطاقة في جهازين','لا يمكن استخدام البطاقة في جهازين','لا يمكن استعمال الكرت في جهازين','لا يمكن استخدام الكرت في جهازين'];
                    if (twoDevicePhrases.some(isNewPhrase) ||
                        (isNewPhrase('لا يمكن') && bodyText.indexOf('جهازين') !== -1 &&
                         (bodyText.indexOf('بطاق') !== -1 || bodyText.indexOf('كرت') !== -1))) return 'success_two_devices';
                    if (!hasLoginForm) {
                        if (title.indexOf('mikroticket status') !== -1) return 'success';
                        var statusNodes = [document.getElementById('mForm'),document.getElementById('infoTable'),document.getElementById('infoData')];
                        if (statusNodes.some(isVisible)) return 'success';
                        if (isNewPhrase('عنوان ip') || isNewPhrase('وقت الاتصال') ||
                            isNewPhrase('البيانات المتبقية') || isNewPhrase('خطة الإنترنت')) return 'success';
                    }
                    if (isNewPhrase('already authorizing') || isNewPhrase('جاري التحقق') ||
                        isNewPhrase('يرجى الانتظار')) return 'authorizing';
                    var failures = ['خطأ','فشل','غير صحيح','غير صالح','invalid','not found','incorrect','منتهي','expired','نفذ الرصيد','رفض'];
                    if ((configuredFailureIndicator && configuredFailureIndicator !== 'null' && isNewPhrase(configuredFailureIndicator)) ||
                        failures.some(isNewPhrase)) return 'failure';
                    return 'unknown';
                })();
                """.trimIndent()

                // Condition-based polling loop
                var maxResultWaitMs = PortalTiming.resultTimeout(cardTestDelay)
                val checkStartTime = SystemClock.elapsedRealtime()
                var resultStr = "unknown"
                var authorizingObserved = false
                var failureObservedOnce = false

                delay(150L) // Initial dispatch yield

                while (cardResultWaitForResult ||
                    SystemClock.elapsedRealtime() - checkStartTime < maxResultWaitMs
                ) {
                    pauseCondition()
                    if (isBlockedBySuccess()) return@withContext CardTestOutcome.failure("مقاطعة بنجاح بطاقة أخرى")

                    // First check captured JS Alert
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
                    LegacyLog.w("[Abasha] Portal remained authorizing until the safe result deadline; recovering the session after the wait completed.")
                    onRequiresGlobalRelogin()
                }

                val duration = SystemClock.elapsedRealtime() - startTime
                LegacyLog.d("[Abasha] Check result: $resultStr (duration: ${duration}ms)")

                return@withContext when (resultStr) {
                    "success_two_devices" -> CardTestOutcome.twoDevicesSuccess(
                        message = "تم التحقق بنجاح: لا يمكن استعمال البطاقة في جهازين (البطاقة صالحة ونشطة)",
                        durationMs = duration
                    )
                    "success" -> CardTestOutcome.success(
                        message = "تم اختبار البطاقة بنجاح: تم تسجيل الدخول إلى شبكة الباشا",
                        durationMs = duration
                    )
                    "failure" -> CardTestOutcome.failure(
                        message = "فشلت عملية الاختبار: بطاقة غير صالحة أو منتهية",
                        durationMs = duration
                    )
                    else -> CardTestOutcome.timeout(
                        message = "انتهت مهلة استجابة بوابة الباشا (Timeout)",
                        durationMs = duration
                    )
                }
            } catch (e: Exception) {
                if (e is kotlinx.coroutines.CancellationException) throw e
                val duration = SystemClock.elapsedRealtime() - startTime
                LegacyLog.e(e, "Error in Abasha specific test")
                return@withContext CardTestOutcome.engineError("خطأ غير متوقع: ${e.localizedMessage}", duration)
            }
        }
    }
}
