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
        return phrases.any { text.contains(it) } ||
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
        val text = bodyText.lowercase()
        if (isTwoDevicesSuccess("", text)) return true
        if (isRedirecting("", text)) return false

        val successIndicator = router.successIndicator.trim().lowercase()
        if (successIndicator.isNotBlank() && successIndicator != "null" &&
            text.contains(successIndicator)
        ) return true

        if (text.contains("mikroticket status")) return true
        if (text.contains("خطة الإنترنت") && text.contains("عنوان ip")) return true
        if ((text.contains("تفاصيل الحساب") || text.contains("المتبقي من الرصيد") ||
             text.contains("المتبقي من الوقت")) && text.contains("تسجيل الخروج")) return true
        if ((text.contains("تفاصيل الاستخدام") || text.contains("تفاصيل الأستخدام")) &&
            (text.contains("الوقت المتبقي") || text.contains("الرصيد المتبقي") ||
             text.contains("المتبقي"))) return true

        val hasLogout = text.contains("logout") || text.contains("تسجيل الخروج") || text.contains("خروج")
        val hasStats = text.contains("الوقت المتبقي") || text.contains("الميغبايت") ||
            text.contains("الرصيد المتبقي") || text.contains("المتبقي") ||
            text.contains("وقت الاتصال") || text.contains("عنوان ip")
        return hasLogout && hasStats
    }

    fun isFailure(html: String, bodyText: String, router: LegacyRouterProfile): Boolean {
        if (isTwoDevicesSuccess("", bodyText) || isRedirecting("", bodyText)) return false
        val text = bodyText.lowercase()
        val indicator = router.failureIndicator.trim().lowercase()
        if (indicator.isNotBlank() && indicator != "null" && text.contains(indicator)) return true
        val keywords = listOf("خطأ","فشل","غير صحيح","غير صالح","invalid","not found",
            "incorrect","expired","منتهي","نفذ الرصيد","رفض")
        if (keywords.any { text.contains(it) }) return true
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
