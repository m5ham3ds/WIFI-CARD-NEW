package com.m5ham3d.wificard.engine

import org.json.JSONObject

object InjectionManager {

    fun quote(str: String): String {
        return try {
            JSONObject.quote(str)
        } catch (_: Throwable) {
            "\"" + str.replace("\\", "\\\\")
                .replace("\"", "\\\"")
                .replace("\n", "\\n")
                .replace("\r", "\\r")
                .replace("\t", "\\t") + "\""
        }
    }

    fun buildInjectionJs(
        card: String,
        usernameSel: String,
        passwordSel: String,
        submitSel: String,
        password: String = ""
    ): String {
        val cardJson = quote(card)
        val uSelJson = quote(usernameSel)
        val pSelJson = quote(passwordSel)
        val sSelJson = quote(submitSel)
        val pwdJson = quote(password)

        val js = """
        (function() {
            try {
                var uSel = $uSelJson;
                var pSel = $pSelJson;
                var sSel = $sSelJson;
                var cardVal = $cardJson;
                var pwdVal = $pwdJson;

                function triggerEvents(el) {
                    if(!el) return;
                    try {
                        var ev1 = document.createEvent('Event'); ev1.initEvent('input', true, true); el.dispatchEvent(ev1);
                        var ev2 = document.createEvent('Event'); ev2.initEvent('change', true, true); el.dispatchEvent(ev2);
                    } catch(e) {}
                }

                var uFound = false, pFound = false, sFound = null;

                // Try to fill all inputs that match username / card
                var uNodes = uSel ? document.querySelectorAll(uSel) : document.querySelectorAll('#username, #uname, input[type="text"]:not([type="hidden"]), input[name="username"]');
                for(var i=0; i<uNodes.length; i++) {
                    uNodes[i].value = cardVal;
                    triggerEvents(uNodes[i]);
                    uFound = true;
                }

                // Try to fill all inputs that match password
                var pNodes = pSel ? document.querySelectorAll(pSel) : document.querySelectorAll('#password, input[type="password"]:not([type="hidden"]), input[name="password"]');
                for(var i=0; i<pNodes.length; i++) {
                    pNodes[i].value = pwdVal;
                    triggerEvents(pNodes[i]);
                    pFound = true;
                }

                // Fill hidden sendin form if present
                var sendin = document.querySelector('form[name="sendin"]');
                if (sendin) {
                    var su = sendin.querySelector('input[name="username"]');
                    if (su) {
                        su.value = cardVal;
                        uFound = true;
                    }
                    var sp = sendin.querySelector('input[name="password"]');
                    if (sp) sp.value = pwdVal;
                }

                // Never call a portal submit routine unless the current card was
                // actually written into a username field for this attempt.
                if (!uFound) return 'username_selector_not_found';

                // Portal-native CHAP MD5 submission
                if (typeof doLogin === 'function') {
                    try {
                        doLogin();
                        return 'injected_dologin';
                    } catch(err) {}
                }

                var s = sSel ? document.querySelector(sSel) : null;
                if (!s) s = document.querySelector('button[type="submit"], input[type="submit"], form input[type="submit"], .submit button, .button-submit, .btn-main');

                if (uFound) {
                    if (s) {
                        s.click();
                        return 'injected_clicked';
                    } else if (sendin) {
                        sendin.submit();
                        return 'injected_sendin';
                    } else if (uNodes.length > 0 && uNodes[0].form) {
                        try {
                            var evt = document.createEvent('Event');
                            evt.initEvent('submit', true, true);
                            if (uNodes[0].form.dispatchEvent(evt)) {
                                uNodes[0].form.submit();
                            }
                        } catch(e) { uNodes[0].form.submit(); }
                        return 'injected_form';
                    }
                    return 'submit_control_not_found';
                }

                return 'selectors_not_found';
            } catch(e) { return 'error:' + e.message; }
        })();
        """.trimIndent()
        LegacyLog.d("Constructed injection JS for selector: $usernameSel (card len: ${card.length})")
        return js
    }

    fun buildClearStaleMessagesJs(): String = """
        (function() {
            try {
                var nodes = document.querySelectorAll(
                    '.alert, .alert-danger, .alert-error, .alert-back, .alert1, .alert2, .alert3, #danger, #error, .error-message, .error-msg, .error:not(input):not(form):not(button), [role="alert"]'
                );
                for (var i = 0; i < nodes.length; i++) {
                    nodes[i].textContent = '';
                    nodes[i].style.display = 'none';
                    nodes[i].setAttribute('aria-hidden', 'true');
                }
                return 'cleared';
            } catch (e) { return 'cleanup_failed'; }
        })();
        """.trimIndent()

    fun buildVisibleBodyTextJs(): String = """
        (function() {
            try { return document.body ? (document.body.innerText || '') : ''; }
            catch (e) { return ''; }
        })();
        """.trimIndent()

    fun buildLogoutJs(logoutSel: String): String {
        val lSelJson = quote(logoutSel)
        return """
        (function() {
            try {
                var lSel = $lSelJson;
                var btn = lSel ? document.querySelector(lSel) : null;
                if (btn) {
                    if (btn.tagName && btn.tagName.toLowerCase() === 'form') {
                        var formBtn = btn.querySelector('button[type="submit"], input[type="submit"], button, .submit button');
                        if (formBtn) { formBtn.click(); return 'clicked'; }
                        btn.submit();
                        return 'form_submitted';
                    }
                    btn.click();
                    return 'clicked';
                }

                var logoutForm = document.querySelector('form[name="logout"], form[action*="logout"]');
                if (logoutForm) {
                    var sBtn = logoutForm.querySelector('button[type="submit"], input[type="submit"], button, .submit button');
                    if (sBtn) { sBtn.click(); return 'clicked'; }
                }

                var mForm = document.getElementById('mForm');
                if (mForm) {
                    var mBtn = document.querySelector('button.btn-main') || mForm.querySelector('button, input[type="submit"]');
                    if (mBtn) { mBtn.click(); return 'clicked'; }
                    mForm.submit();
                    return 'mForm';
                }

                if (logoutForm) {
                    if (typeof openLogout === 'function') {
                        try { openLogout(); return 'openLogout'; } catch(e) {}
                    }
                    logoutForm.submit();
                    return 'logout_form';
                }

                var links = document.querySelectorAll('a, button, input[type="button"], input[type="submit"]');
                for (var i = 0; i < links.length; i++) {
                    var text = (links[i].textContent || '').toLowerCase();
                    var value = (links[i].value || '').toLowerCase();
                    if (text.indexOf('logout') !== -1 || text.indexOf('تسجيل الخروج') !== -1 || text.indexOf('خروج') !== -1 || value.indexOf('logout') !== -1 || value.indexOf('تسجيل الخروج') !== -1) {
                        links[i].click();
                        return 'clicked_fallback';
                    }
                }
                if (typeof openLogout === 'function') { openLogout(); return 'openLogout'; }
                return 'not_found';
            } catch(e) { return 'error:' + e.message; }
        })();
        """.trimIndent()
    }

    fun buildCheckResultJs(
        successInd: String,
        failureInd: String,
        loginSel: String,
        logoutSel: String,
        baselineBodyText: String = ""
    ): String {
        val successIndJson = quote(successInd.lowercase())
        val failureIndJson = quote(failureInd.lowercase())
        val loginSelJson = quote(loginSel)
        val logoutSelJson = quote(logoutSel)
        val baselineTextJson = quote(baselineBodyText.lowercase())

        return """
        (function() {
            try {
                var bodyText = (document.body && document.body.innerText ? document.body.innerText : '').toLowerCase();
                var title = (document.title || '').toLowerCase();
                var baselineText = $baselineTextJson;
                var safeSuccess = $successIndJson;
                var safeFailure = $failureIndJson;
                var loginSelector = $loginSelJson;
                var logoutSelector = $logoutSelJson;

                function isNewPhrase(phrase) {
                    if (!phrase) return false;
                    var value = String(phrase).toLowerCase();
                    return bodyText.indexOf(value) !== -1 && baselineText.indexOf(value) === -1;
                }
                function isVisible(node) {
                    if (!node) return false;
                    var style = window.getComputedStyle(node);
                    return style.display !== 'none' && style.visibility !== 'hidden' &&
                        node.getClientRects().length > 0;
                }
                function hasLoginForm() {
                    var selectors = [];
                    if (loginSelector) selectors.push(loginSelector);
                    selectors.push('input[name="username"]:not([type="hidden"])', '#username', '#uname',
                        'input[type="text"]:not([type="hidden"])');
                    for (var s = 0; s < selectors.length; s++) {
                        try {
                            var nodes = document.querySelectorAll(selectors[s]);
                            for (var n = 0; n < nodes.length; n++) if (isVisible(nodes[n])) return true;
                        } catch (e) {}
                    }
                    return false;
                }

                var loginVisible = hasLoginForm();
                var twoDevicePhrases = [
                    'لا يمكن استعمال البطاقة في جهازين',
                    'لا يمكن استخدام البطاقة في جهازين',
                    'لا يمكن استعمال الكرت في جهازين',
                    'لا يمكن استخدام الكرت في جهازين',
                    'لا يمكن استعمال هذا الكرت في جهازين',
                    'لا يمكن استخدام هذه البطاقة في جهازين'
                ];
                if (twoDevicePhrases.some(isNewPhrase) ||
                    (isNewPhrase('لا يمكن') && bodyText.indexOf('جهازين') !== -1 &&
                     (bodyText.indexOf('بطاق') !== -1 || bodyText.indexOf('كرت') !== -1))) {
                    return 'success_two_devices';
                }

                // Only new visible response text can reject the active card. Never scan raw HTML.
                if (isNewPhrase(safeFailure)) return 'failure';
                var failureKeywords = ['خطأ','فشل','غير صحيح','غير صالح','invalid',
                    'incorrect','not found','expired','منتهي','نفذ الرصيد','رفض'];
                if (failureKeywords.some(isNewPhrase)) return 'failure';

                if (isNewPhrase('already authorizing') || isNewPhrase('جاري التحقق') ||
                    isNewPhrase('يرجى الانتظار')) return 'authorizing';
                if (!loginVisible && isNewPhrase(safeSuccess)) return 'success';

                if (!loginVisible) {
                    if (title.indexOf('mikroticket status') !== -1) return 'success';
                    var statusNodes = [
                        document.getElementById('mForm'), document.getElementById('infoTable'),
                        document.getElementById('card'), document.getElementById('battery'),
                        document.getElementById('timeLeft')
                    ];
                    if (statusNodes.some(isVisible)) return 'success';
                    var logoutNode = null;
                    try { logoutNode = logoutSelector ? document.querySelector(logoutSelector) : null; } catch (e) {}
                    var hasLogout = isVisible(logoutNode) || bodyText.indexOf('logout') !== -1 ||
                        bodyText.indexOf('تسجيل الخروج') !== -1;
                    var usage = ['الوقت المتبقي','الميغبايت','الرصيد المتبقي','المتبقي','عنوان ip','وقت الاتصال'];
                    if (hasLogout && usage.some(isNewPhrase)) return 'success';
                }

                if (isNewPhrase('سيتم الآن تحويلك') || isNewPhrase('سيتم الان تحويلك') ||
                    isNewPhrase('تحويلك إلى الموقع المطلوب') || isNewPhrase('تحويلك الى الموقع المطلوب') ||
                    document.querySelector('meta[http-equiv="refresh" i]')) return 'redirecting';
                return 'unknown';
            } catch (e) { return 'error:' + e.message; }
        })();
        """.trimIndent()
    }
}
