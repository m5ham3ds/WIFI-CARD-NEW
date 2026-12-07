package com.m5ham3d.wificard

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.File
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * Runs in the isolated :crash process. It deliberately uses Android Views,
 * not the app's Flutter engine, so it can still be shown when Flutter crashes.
 */
class CrashRecoveryActivity : Activity() {
    private val preferences by lazy {
        getSharedPreferences(WifiCardApplication.CRASH_PREFERENCES_FILE, Context.MODE_PRIVATE)
    }
    private var reportText: String = ""
    private var detailsView: TextView? = null
    private var detailsExpanded = false
    private var dark = true
    private var accent = Color.rgb(25, 118, 210)

    override fun attachBaseContext(newBase: Context) {
        val language = newBase
            .getSharedPreferences(WifiCardApplication.CRASH_PREFERENCES_FILE, Context.MODE_PRIVATE)
            .getString("locale", "system") ?: "system"
        val selectedLocale = when (language) {
            "ar" -> Locale("ar")
            "en" -> Locale("en")
            else -> null
        }
        if (selectedLocale == null) {
            super.attachBaseContext(newBase)
        } else {
            val configuration = Configuration(newBase.resources.configuration)
            configuration.setLocale(selectedLocale)
            configuration.setLayoutDirection(selectedLocale)
            super.attachBaseContext(newBase.createConfigurationContext(configuration))
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val themeMode = preferences.getString("theme", "system") ?: "system"
        dark = when (themeMode) {
            "dark" -> true
            "light" -> false
            else -> (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
        }
        accent = accentColor(preferences.getString("accent", "blue"))
        setTheme(if (dark) android.R.style.Theme_Material_NoActionBar else android.R.style.Theme_Material_Light_NoActionBar)
        super.onCreate(savedInstanceState)

        window.statusBarColor = if (dark) Color.rgb(6, 7, 11) else Color.rgb(241, 245, 249)
        window.navigationBarColor = window.statusBarColor
        if (!dark) {
            window.decorView.systemUiVisibility =
                View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        }
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)

        reportText = try {
            File(filesDir, WifiCardApplication.CRASH_REPORT_FILE)
                .takeIf { it.isFile }?.readText(Charsets.UTF_8).orEmpty()
        } catch (_: Exception) {
            ""
        }.ifBlank { text("لا يتوفر تقرير انهيار محفوظ.", "No saved crash report is available.") }

        renderScreen()
    }

    private fun renderScreen() {
        val background = if (dark) Color.rgb(6, 7, 11) else Color.rgb(241, 245, 249)
        val surface = if (dark) Color.rgb(14, 19, 31) else Color.WHITE
        val raised = if (dark) Color.rgb(10, 15, 26) else Color.rgb(248, 250, 252)
        val border = if (dark) Color.rgb(30, 40, 60) else Color.rgb(203, 213, 225)
        val primaryText = if (dark) Color.WHITE else Color.rgb(15, 23, 42)
        val secondaryText = if (dark) Color.rgb(148, 163, 184) else Color.rgb(71, 85, 105)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(background)
            layoutDirection = View.LAYOUT_DIRECTION_LOCALE
            setPadding(dp(18), dp(18), dp(18), dp(16))
        }

        val scroll = ScrollView(this).apply {
            isFillViewport = true
            addView(root, ScrollView.LayoutParams(
                ScrollView.LayoutParams.MATCH_PARENT,
                ScrollView.LayoutParams.WRAP_CONTENT
            ))
        }

        val header = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(22), dp(26), dp(22), dp(24))
            background = rounded(
                surface,
                border,
                dp(24),
                accent
            )
        }
        val icon = TextView(this).apply {
            text = "!"
            textSize = 34f
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(accent)
            }
        }
        header.addView(icon, LinearLayout.LayoutParams(dp(76), dp(76)))
        header.addView(spacer(14))
        header.addView(label(text("تعذر تشغيل التطبيق بشكل طبيعي", "The app did not start normally"), 21f, primaryText, true))
        header.addView(spacer(8))
        header.addView(label(
            text(
                "تم حفظ معلومات تشخيصية عن المشكلة. يمكنك نسخ السجلات أو محاولة فتح التطبيق مجدداً.",
                "Diagnostic information has been saved. You can copy the logs or try opening the app again."
            ),
            14f,
            secondaryText,
            false
        ).apply { gravity = Gravity.CENTER })
        root.addView(header, matchWidth())

        root.addView(spacer(16))
        val detailCard = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(surface, border, dp(18))
            setPadding(dp(14), dp(12), dp(14), dp(14))
        }
        val detailToggle = Button(this).apply {
            text = text("عرض تفاصيل الخطأ", "Show error details")
            isAllCaps = false
            textSize = 15f
            setTextColor(primaryText)
            background = rounded(raised, border, dp(12))
            setOnClickListener {
                detailsExpanded = !detailsExpanded
                detailsView?.visibility = if (detailsExpanded) View.VISIBLE else View.GONE
                text = if (detailsExpanded) {
                    text("إخفاء تفاصيل الخطأ", "Hide error details")
                } else {
                    text("عرض تفاصيل الخطأ", "Show error details")
                }
            }
        }
        detailCard.addView(detailToggle, matchWidth())
        val detailsScroll = ScrollView(this).apply {
            visibility = View.GONE
            background = rounded(raised, border, dp(12))
            setPadding(dp(12), dp(12), dp(12), dp(12))
        }
        val detailsText = TextView(this).apply {
            text = reportText
            textSize = 11f
            setTextColor(secondaryText)
            typeface = Typeface.MONOSPACE
            textIsSelectable = true
            textDirection = View.TEXT_DIRECTION_LTR
        }
        detailsView = detailsText
        detailsScroll.addView(detailsText)
        val detailsParams = matchWidth().apply { topMargin = dp(10) }
        detailCard.addView(detailsScroll, detailsParams)
        root.addView(detailCard, matchWidth())

        root.addView(spacer(18))
        val restart = Button(this).apply {
            text = text("إعادة فتح البرنامج", "Restart app")
            isAllCaps = false
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(if (preferences.getString("accent", "blue") == "yellow") Color.BLACK else Color.WHITE)
            background = rounded(accent, accent, dp(14))
            setOnClickListener { restartApplication() }
        }
        root.addView(restart, matchWidth().apply { height = dp(54) })

        root.addView(spacer(10))
        val copy = Button(this).apply {
            text = text("نسخ سجلات Logcat", "Copy Logcat logs")
            isAllCaps = false
            textSize = 14f
            setTextColor(primaryText)
            background = rounded(surface, border, dp(14))
            setOnClickListener { copyLogs() }
        }
        root.addView(copy, matchWidth().apply { height = dp(50) })

        root.addView(spacer(12))
        root.addView(label(
            text("تعمل شاشة التعافي بصورة مستقلة عن محرك التطبيق.", "Recovery runs independently from the app engine."),
            11f,
            secondaryText,
            false
        ).apply { gravity = Gravity.CENTER })

        setContentView(scroll)
    }

    private fun copyLogs() {
        Toast.makeText(this, text("جارٍ جمع السجلات…", "Collecting logs…"), Toast.LENGTH_SHORT).show()
        Thread {
            val logcat = try {
                val process = ProcessBuilder("logcat", "-d", "-v", "threadtime", "-t", "1500")
                    .redirectErrorStream(true)
                    .start()
                val output = process.inputStream.bufferedReader().use { it.readText() }
                if (!process.waitFor(2, TimeUnit.SECONDS)) process.destroyForcibly()
                output.takeLast(500 * 1024)
            } catch (error: Exception) {
                "Logcat unavailable: ${error.javaClass.simpleName}: ${error.message}"
            }
            val sanitizedLogcat = WifiCardApplication.sanitizeCrashReport(logcat)
            val combined = buildString {
                appendLine("========== WIFI CARD CRASH REPORT ==========")
                appendLine(reportText)
                appendLine()
                appendLine("========== ANDROID LOGCAT ==========")
                append(sanitizedLogcat.ifBlank { "No Logcat output was returned." })
            }.takeLast(600 * 1024)

            runOnUiThread {
                try {
                    val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(ClipData.newPlainText("WiFi Card crash logs", combined))
                    Toast.makeText(this, text("تم نسخ سجلات التشخيص", "Diagnostic logs copied"), Toast.LENGTH_LONG).show()
                } catch (_: Exception) {
                    Toast.makeText(this, text("تعذر نسخ السجلات", "Could not copy logs"), Toast.LENGTH_LONG).show()
                }
            }
        }.start()
    }

    private fun restartApplication() {
        try {
            File(filesDir, WifiCardApplication.CRASH_REPORT_FILE).delete()
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                ?: throw IllegalStateException("App launch activity is unavailable.")
            launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
            startActivity(launchIntent)
            finish()
        } catch (error: Exception) {
            Toast.makeText(
                this,
                text("تعذرت إعادة تشغيل التطبيق: ${error.message}", "Restart failed: ${error.message}"),
                Toast.LENGTH_LONG
            ).show()
        }
    }

    private fun accentColor(key: String?): Int = when (key) {
        "red" -> Color.rgb(229, 57, 53)
        "purple" -> Color.rgb(94, 53, 177)
        "yellow" -> Color.rgb(251, 192, 45)
        "green" -> Color.rgb(46, 125, 50)
        else -> Color.rgb(25, 118, 210)
    }

    private fun text(arabic: String, english: String): String =
        if (resources.configuration.locales[0].language == "ar") arabic else english

    private fun rounded(color: Int, stroke: Int, radius: Int, accentStroke: Int? = null) =
        GradientDrawable().apply {
            setColor(color)
            cornerRadius = radius.toFloat()
            setStroke(dp(1), accentStroke ?: stroke)
        }

    private fun label(value: String, size: Float, color: Int, bold: Boolean) =
        TextView(this).apply {
            text = value
            textSize = size
            setTextColor(color)
            gravity = Gravity.CENTER
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }

    private fun spacer(heightDp: Int) = View(this).apply {
        layoutParams = LinearLayout.LayoutParams(1, dp(heightDp))
    }

    private fun matchWidth() = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
    )

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density + 0.5f).toInt()

    companion object {
        fun launch(context: Context) {
            val intent = Intent(context, CrashRecoveryActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            }
            context.startActivity(intent)
        }
    }
}
