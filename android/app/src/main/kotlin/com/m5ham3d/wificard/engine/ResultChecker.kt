package com.m5ham3d.wificard.engine

import com.m5ham3d.wificard.engine.LegacyRouterProfile

/**
 * Result evaluation engine for captive portal responses.
 * Provides both heuristic and profile-specific verification for success, failure, and session states.
 */
object ResultChecker {

    fun isTwoDevicesSuccess(html: String, bodyText: String): Boolean {
        val text = bodyText.lowercase()
        val phrases = listOf(
            "لا يمكن استعمال البطاقة في جهازين", "لا يمكن استخدام البطاقة في جهازين",
            "لا يمكن استعمال الكرت في جهازين", "لا يمكن استخدام الكرت في جهازين",
            "لا يمكن استعمال هذا الكرت في جهازين", "لا يمكن استخدام هذا الكرت في جهازين",
            "لا يمكن استعمال هذه البطاقة في جهازين", "لا يمكن استخدام هذه البطاقة في جهازين",
            "لا يمكن استعمال الكارت في جهازين", "لا يمكن استخدام الكارت في جهازين"
        )
        return phrases.any(text::contains) ||
            ((text.contains("لا يمكن") || text.contains("لايمكن")) &&
             (text.contains("جهازين") || text.contains("جهازان")) &&
             (text.contains("بطاق") || text.contains("كرت") || text.contains("كارت")))
    }

    /**
     * Detects intermediate captive portal redirect pages (e.g. Motasem redirect page with 4s delay).
     */
    fun isRedirecting(html: String, bodyText: String): Boolean {
        val text = bodyText.lowercase()
        return text.contains("سيتم الآن تحويلك") || text.contains("سيتم الان تحويلك") ||
            text.contains("تحويلك الى الموقع المطلوب") || text.contains("تحويلك إلى الموقع المطلوب")
    }

    fun isSuccess(html: String, bodyText: String, router: LegacyRouterProfile): Boolean {
        // Priority 1: Specific "cannot use card on two devices" portal notification is an immediate SUCCESS condition
        if (isTwoDevicesSuccess(html, bodyText)) {
            return true
        }

        // Intermediate redirect page is not yet an authenticated success status page
        if (isRedirecting(html, bodyText)) {
            return false
        }

        val lowerHtml = html.lowercase()
        val lowerText = bodyText.lowercase()

        // 1. Explicit profile indicator match
        if (router.successIndicator.isNotBlank() && router.successIndicator != "null") {
            if (lowerHtml.contains(router.successIndicator.lowercase())) {
                return true
            }
        }

        // 2. AlBasha (MikroTicket Status)
        if (lowerHtml.contains("mikroticket status") ||
            (lowerHtml.contains("mform") && lowerText.contains("عنوان ip")) ||
            lowerText.contains("خطة الإنترنت")
        ) {
            return true
        }

        // 3. Bello (MHTRF SYRIA)
        if ((lowerHtml.contains("id=\"card\"") || lowerHtml.contains("id='card'")) &&
            (lowerHtml.contains("id=\"timeleft\"") || lowerHtml.contains("id='timeleft'") || lowerText.contains("المتبقي من الرصيد"))
        ) {
            return true
        }

        // 4. Motasem Net (شبكة معتصم نت)
        if ((lowerText.contains("تفاصيل الأستخدام") || lowerText.contains("تفاصيل الاستخدام")) &&
            (lowerHtml.contains("timeleft") || lowerText.contains("الوقت المتبقي") || lowerText.contains("الرصيد المتبقي"))
        ) {
            return true
        }
        if (lowerHtml.contains("timeleft") && (lowerHtml.contains("section username") || lowerHtml.contains("wifi.sd.net/logout") || lowerHtml.contains("r.com/logout"))) {
            return true
        }

        // 5. Universal Heuristic: Logout form/link present AND usage/connection stats present
        val hasLogout = lowerHtml.contains("logout") || lowerHtml.contains("تسجيل الخروج") || lowerHtml.contains("خروج")
        val hasStats = lowerText.contains("الوقت المتبقي") ||
                lowerText.contains("الميغبايت") ||
                lowerText.contains("الرصيد المتبقي") ||
                lowerText.contains("المتبقي") ||
                lowerText.contains("وقت الاتصال") ||
                lowerText.contains("عنوان ip")

        return hasLogout && hasStats
    }

    fun isFailure(html: String, bodyText: String, router: LegacyRouterProfile): Boolean {
        if (isTwoDevicesSuccess("", bodyText) || isRedirecting("", bodyText)) return false
        val text = bodyText.lowercase()
        val indicator = router.failureIndicator.trim().lowercase()
        if (indicator.isNotBlank() && indicator != "null" && text.contains(indicator)) return true
        val keywords = listOf("خطأ","فشل","غير صحيح","غير صالح","invalid","not found",
            "incorrect","expired","منتهي","نفذ الرصيد","رفض")
        if (keywords.any(text::contains)) return true
        return text.contains("لا يمكن") && !text.contains("جهازين") && !text.contains("جهازان")
    }

    fun isAuthorizing(html: String, bodyText: String): Boolean {
        val text = bodyText.lowercase()
        return text.contains("already authorizing") || text.contains("جاري التحقق") ||
            text.contains("يرجى الانتظار") || text.contains("authorizing...")
    }

    fun isLoggedIn(html: String, bodyText: String, router: LegacyRouterProfile): Boolean {
        return isSuccess(html, bodyText, router)
    }

    fun extractRemainingTime(html: String, bodyText: String): String? {
        val timeRegex = Regex("""(\d+\s*(?:يوم|ساعة|دقيقة|ثانية|أسبوع|d|h|m|s)(?:[,\s\d]*(?:يوم|ساعة|دقيقة|ثانية|أسبوع|d|h|m|s))*)""")
        val match = timeRegex.find(bodyText)
        return match?.value?.trim()
    }

    fun extractRemainingData(html: String, bodyText: String): String? {
        val dataRegex = Regex("""(\d+(?:\.\d+)?\s*(?:MB|GB|TB|ميجابايت|جيجابايت|تيرابايت|بايت|كيلوبايت))""", RegexOption.IGNORE_CASE)
        val match = dataRegex.find(bodyText)
        return match?.value?.trim()
    }

    fun classifyFailureSubReason(html: String, bodyText: String): ResultSubReason {
        val lower = bodyText.lowercase()
        return when {
            lower.contains("منتهي") || lower.contains("expired") || lower.contains("انتهت صلاحية") -> ResultSubReason.EXPIRED_CARD
            lower.contains("نفذ الرصيد") || lower.contains("رصيد غير كاف") || lower.contains("insufficient") || lower.contains("no quota") || lower.contains("لا يوجد رصيد") -> ResultSubReason.INSUFFICIENT_BALANCE
            lower.contains("غير صحيح") || lower.contains("invalid") || lower.contains("not found") || lower.contains("اسم المستخدم غير موجود") || lower.contains("user not found") || lower.contains("كلمة المرور غير صحيحة") -> ResultSubReason.INVALID_CARD
            lower.contains("رفض") || lower.contains("rejected") || lower.contains("unauthorized") || lower.contains("already authorizing") -> ResultSubReason.PORTAL_REJECTED
            else -> ResultSubReason.INVALID_CARD
        }
    }

    fun classifyOutcome(
        html: String,
        bodyText: String,
        router: LegacyRouterProfile,
        durationMs: Long = 0L
    ): CardTestOutcome {
        if (isTwoDevicesSuccess(html, bodyText)) {
            return CardTestOutcome.twoDevicesSuccess(
                message = "تم التحقق بنجاح: لا يمكن استعمال البطاقة في جهازين (البطاقة نشطة وصالحة)",
                durationMs = durationMs
            )
        }
        if (isSuccess(html, bodyText, router)) {
            return CardTestOutcome.success(
                message = "تم تسجيل الدخول بنجاح على الراوتر (${router.name})",
                durationMs = durationMs
            )
        }
        if (isFailure(html, bodyText, router)) {
            val sub = classifyFailureSubReason(html, bodyText)
            val msg = when (sub) {
                ResultSubReason.EXPIRED_CARD -> "فشلت عملية الاختبار: البطاقة منتهية الصلاحية"
                ResultSubReason.INSUFFICIENT_BALANCE -> "فشلت عملية الاختبار: رصيد البطاقة غير كافٍ أو منتهٍ"
                ResultSubReason.PORTAL_REJECTED -> "فشلت عملية الاختبار: تم رفض الطلب من البوابة"
                else -> "فشلت عملية الاختبار: البطاقة أو كلمة المرور غير صحيحة"
            }
            return CardTestOutcome.failure(
                message = msg,
                durationMs = durationMs,
                subReason = sub
            )
        }
        if (isRedirecting(html, bodyText)) {
            return CardTestOutcome.timeout(
                message = "انتهت مهلة استجابة الراوتر أثناء التحويل (Redirect Timeout)",
                durationMs = durationMs
            )
        }
        return CardTestOutcome.timeout(
            message = "انتهت مهلة استجابة الراوتر (Timeout)",
            durationMs = durationMs
        )
    }
}
