package com.example.focus_flow

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Bundle
import android.provider.Browser
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** The page shown over a blocked app or website. Colours follow lib/theme/app_theme.dart. */
class BlockedActivity : Activity() {
    companion object {
        /** Whether a blocked page is on screen. */
        val isShowing get() = current != null

        private var current: BlockedActivity? = null

        /** Closes the page once the block it shows has ended. */
        fun closeIfOver(now: Moment) {
            val page = current ?: return
            val until = page.intent.getLongExtra(UNTIL, 0)
            if (until != 0L && now.millis >= until) page.finish()
        }

        private const val UNTIL = "until"
        private const val SOURCE = "source"
        private const val MESSAGE = "message"
        private const val TITLE = "title"
        private const val DETAIL = "detail"
        private const val LEAVE = "leave"
        private const val NEW_TAB = "newTab"
        private const val BROWSER = "browser"

        fun intent(context: Context, rules: BlockRules, block: Block, packageName: String, site: String?): Intent {
            val name = site ?: context.packageManager.run {
                try {
                    getApplicationLabel(getApplicationInfo(packageName, 0)).toString()
                } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
                    packageName
                }
            }
            val detail = when {
                block.until != null -> rules.string("blocked_until").replace("{time}", formatTime(block.until))
                block.allowanceUsedUp -> rules.string("blocked_allowance")
                else -> rules.string("blocked_always")
            }
            return Intent(context, BlockedActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                .putExtra(TITLE, rules.string("blocked_title").replace("{name}", name))
                .putExtra(DETAIL, detail)
                .putExtra(SOURCE, block.source)
                .putExtra(UNTIL, block.until ?: 0L)
                .putExtra(MESSAGE, rules.string("blocked_message"))
                .putExtra(LEAVE, rules.string("leave"))
                .putExtra(NEW_TAB, rules.string("new_tab"))
                .putExtra(BROWSER, if (site != null) packageName else null)
        }

        private fun formatTime(millis: Long): String {
            val day = SimpleDateFormat("yyyyMMdd", Locale.US)
            val isToday = day.format(Date(millis)) == day.format(Date())
            return SimpleDateFormat(if (isToday) "HH:mm" else "M/d HH:mm", Locale.US).format(Date(millis))
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val browser = intent.getStringExtra(BROWSER)
        setContentView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F2F2F7"))
            setPadding(dp(28), dp(28), dp(28), dp(28))
            addView(badge(), LinearLayout.LayoutParams(dp(84), dp(84)).apply { bottomMargin = dp(20) })
            addView(text(intent.getStringExtra(TITLE), 28f, bold = true))
            addView(text(intent.getStringExtra(DETAIL), 20f), margins(top = 8))
            addView(text(intent.getStringExtra(SOURCE), 18f), margins(top = 4, bottom = 32))
            val message = intent.getStringExtra(MESSAGE)
            if (!message.isNullOrBlank()) {
                addView(
                    text(message, 22f, bold = true).apply {
                        background = rounded("#FFFFFF", 16)
                        setPadding(dp(18), dp(18), dp(18), dp(18))
                    },
                    margins(bottom = 24),
                )
            }
            // A blocked tab stays blocked, so offer a fresh one to keep the browser usable.
            if (browser != null) addView(button(NEW_TAB, isPrimary = true) { openNewTab(browser) }, margins(bottom = 12))
            addView(button(LEAVE, isPrimary = browser == null, onClick = ::goHome), margins())
        })
    }

    override fun onStart() {
        super.onStart()
        current = this
    }

    override fun onStop() {
        super.onStop()
        if (current === this) current = null
    }

    private fun text(value: String?, size: Float, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(Color.parseColor("#1C1C1E"))
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    /** A white "no entry" sign on red, like an iOS icon tile. */
    private fun badge() = object : android.view.View(this) {
        private val white = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = dp(6).toFloat()
        }

        override fun onDraw(canvas: Canvas) {
            val center = width / 2f
            val radius = width * 0.27f
            val edge = radius * 0.707f
            canvas.drawCircle(center, center, radius, white)
            canvas.drawLine(center - edge, center - edge, center + edge, center + edge, white)
        }
    }.apply { background = rounded("#FF3B30", 22) }

    private fun rounded(color: String, radius: Int) = GradientDrawable().apply {
        cornerRadius = dp(radius).toFloat()
        setColor(Color.parseColor(color))
    }

    private fun button(labelKey: String, isPrimary: Boolean, onClick: () -> Unit) = text(intent.getStringExtra(labelKey), 20f, bold = true).apply {
        if (isPrimary) setTextColor(Color.WHITE)
        val shape = rounded(if (isPrimary) "#007AFF" else "#E5E5EA", 16)
        background = RippleDrawable(ColorStateList.valueOf(Color.parseColor("#33000000")), shape, null)
        minHeight = dp(60)
        accessibilityDelegate = object : android.view.View.AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(
                host: android.view.View,
                info: android.view.accessibility.AccessibilityNodeInfo,
            ) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = android.widget.Button::class.java.name
            }
        }
        setOnClickListener { onClick() }
    }

    private fun margins(top: Int = 0, bottom: Int = 0) =
        LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { setMargins(0, dp(top), 0, dp(bottom)) }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private fun openNewTab(browser: String) {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com"))
            .setPackage(browser)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra(Browser.EXTRA_CREATE_NEW_TAB, true)
            .putExtra(Browser.EXTRA_APPLICATION_ID, packageName)
        BlockerService.allowBriefly(browser)
        try {
            startActivity(intent)
            finish()
        } catch (_: android.content.ActivityNotFoundException) {
            goHome()
        }
    }

    private fun goHome() {
        startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }

    /** Going back would only return to what is blocked. */
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = goHome()
}
