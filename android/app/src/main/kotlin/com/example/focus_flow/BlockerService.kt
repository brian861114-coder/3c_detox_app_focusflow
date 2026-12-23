package com.example.focus_flow

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo

/**
 * Watches which app, and in browsers which address, is on screen, and covers it
 * with [BlockedActivity] when [BlockRules] say so. The system keeps this running
 * without the Flutter app.
 */
class BlockerService : AccessibilityService() {
    companion object {
        private const val TAG = "FocusFlow"
        private const val CHECK_INTERVAL_MS = 1000L
        private const val MIN_CHECK_GAP_MS = 250L
        private const val REPEAT_BLOCK_GAP_MS = 1500L
        private const val MAX_NODES = 600

        /** Coming back within this time is still the same opening. */
        private const val SAME_OPEN_MS = 60_000L

        private var instance: BlockerService? = null
        val isConnected get() = instance != null

        /** Applies newly stored rules at once. */
        fun reload() {
            instance?.loadRules()
        }

        private const val NEW_TAB_GRACE_MS = 3000L

        /** Leaves [browser] alone for a moment, so a new tab can replace the blocked one. */
        fun allowBriefly(browser: String) {
            instance?.apply {
                graceBrowser = browser
                graceUntil = SystemClock.elapsedRealtime() + NEW_TAB_GRACE_MS
            }
        }

        private val ADDRESS_BAR_IDS = mapOf(
            "com.android.chrome" to "url_bar",
            "com.chrome.beta" to "url_bar",
            "com.brave.browser" to "url_bar",
            "com.microsoft.emmx" to "url_bar",
            "com.vivaldi.browser" to "url_bar",
            "com.sec.android.app.sbrowser" to "location_bar_edit_text",
            "com.sec.android.app.sbrowser.beta" to "location_bar_edit_text",
            "org.mozilla.firefox" to "mozac_browser_toolbar_url_view",
            "com.opera.browser" to "url_field",
            "com.duckduckgo.mobile.android" to "omnibarTextInput",
        )
        private val ADDRESS_BAR_HINT = Regex("url|address|location_bar|omnibar", RegexOption.IGNORE_CASE)

        /** Where this app could be switched off or uninstalled. */
        private val SYSTEM_PAGES = setOf(
            "com.android.settings",
            "com.samsung.accessibility",
            "com.google.android.packageinstaller",
            "com.android.packageinstaller",
            "com.samsung.android.packageinstaller",
        )
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var store: BlockStore
    private lateinit var clock: BlockClock
    private var rules: BlockRules? = null
    private var browsers: Set<String> = emptySet()
    private lateinit var lockable: LockableApps

    /** Last address seen per browser: browsers hide the bar while scrolling. */
    private val lastUrls = mutableMapOf<String, String>()
    private var graceBrowser: String? = null
    private var graceUntil = 0L
    private var lastCheck = 0L
    private var lastTick = 0L
    private var lastBlock = 0L
    private var lastBlockedKey: String? = null

    /** When each limited list was last in use, by its id. */
    private val lastUsed = mutableMapOf<String, Long>()

    /** Allowance time not yet written to storage, by list id. */
    private val pendingMillis = mutableMapOf<String, Long>()

    private val tick = object : Runnable {
        override fun run() {
            check()
            if (shouldTick()) handler.postDelayed(this, CHECK_INTERVAL_MS) else flushUsage()
        }
    }

    override fun onServiceConnected() {
        store = BlockStore(this)
        clock = BlockClock(this)
        browsers = packageManager
            .queryIntentActivities(
                Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com")).addCategory(Intent.CATEGORY_BROWSABLE),
                android.content.pm.PackageManager.MATCH_ALL,
            )
            .map { it.activityInfo.packageName }
            .toSet() + ADDRESS_BAR_IDS.keys
        instance = this
        loadRules()
        Reminders.checkHealth(this)
        Reminders.update(this)
    }

    private fun loadRules() {
        // Rebuilt with the rules, as apps or the default dialer may have changed.
        lockable = LockableApps(this)
        rules = try {
            BlockRules.parse(store.rulesJson)
        } catch (e: org.json.JSONException) {
            Log.e(TAG, "Unreadable block rules", e)
            null
        }
        restartTicking()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (rules?.isEmpty != false) return
        // Ticking stops with the screen off; the first event after wakes it.
        if (!handler.hasCallbacks(tick)) restartTicking()
        if (SystemClock.elapsedRealtime() - lastCheck >= MIN_CHECK_GAP_MS) check()
    }

    override fun onInterrupt() = Unit

    override fun onUnbind(intent: Intent?): Boolean {
        handler.removeCallbacks(tick)
        flushUsage()
        instance = null
        // Settings lists the service a moment longer. If this process ends first, the regular check follows up.
        handler.postDelayed({ Reminders.checkHealth(applicationContext) }, 3000)
        return super.onUnbind(intent)
    }

    /** Checking every second catches a schedule starting, or an allowance ending, mid-scroll. */
    private fun shouldTick() =
        rules?.isEmpty == false && getSystemService(PowerManager::class.java).isInteractive

    private fun restartTicking() {
        handler.removeCallbacks(tick)
        lastTick = SystemClock.elapsedRealtime()
        if (shouldTick()) handler.post(tick)
    }

    private fun check() {
        val rules = rules ?: return
        val now = clock.now(rules)
        lastCheck = SystemClock.elapsedRealtime()
        val elapsed = (lastCheck - lastTick).coerceIn(0, 2 * CHECK_INTERVAL_MS)
        lastTick = lastCheck

        val metered = mutableSetOf<String>()
        // Every visible window, so split screen and pop-up view are covered too. Not
        // picture-in-picture: the blocked page cannot cover it and would reopen forever.
        val roots = windows
            .filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION && !it.isPictureInPicture() }
            .mapNotNull { it.root }
        for (root in roots.ifEmpty { listOfNotNull(rootInActiveWindow) }) {
            val packageName = root.packageName?.toString() ?: continue
            if (packageName == this.packageName) continue
            if (packageName == graceBrowser && lastCheck < graceUntil) continue
            if (rules.guard && packageName in SYSTEM_PAGES && rules.isLocked(now.millis, now.zone) && mentionsThisApp(root)) {
                performGlobalAction(GLOBAL_ACTION_HOME)
                return
            }
            val url = if (packageName in browsers) currentUrl(root, packageName) else null
            val used = store.usageOn(now)
            val block = rules.findBlock(packageName, url, now.millis, { it in lockable }, now.zone) { id ->
                val stored = used[id] ?: Usage()
                Usage(
                    seconds = stored.seconds + ((pendingMillis[id] ?: 0) / 1000).toInt(),
                    opens = stored.opens,
                    isOpen = lastUsed[id]?.let { lastCheck - it < SAME_OPEN_MS } ?: false,
                )
            }
            if (block != null) {
                show(block, rules, packageName, url, isActive = root.window?.isActive == true)
                return
            }
            metered += rules.meteredLists(packageName, url)
        }
        // Nothing visible is blocked any more, so a blocked page still showing is out of date.
        BlockedActivity.closeIfOver(now)
        for (id in metered) {
            if (lastUsed[id]?.let { lastCheck - it < SAME_OPEN_MS } != true) store.addUsage(now, id, opens = 1)
            lastUsed[id] = lastCheck
            pendingMillis[id] = (pendingMillis[id] ?: 0) + elapsed
        }
        if (pendingMillis.values.any { it >= 5000 }) flushUsage()
    }

    private fun flushUsage() {
        for ((id, millis) in pendingMillis.toMap()) {
            val seconds = (millis / 1000).toInt()
            if (seconds == 0) continue
            store.addUsage(clock.now(rules), id, seconds = seconds)
            pendingMillis[id] = millis % 1000
        }
    }

    private fun currentUrl(root: AccessibilityNodeInfo, packageName: String): String? {
        val bar = ADDRESS_BAR_IDS[packageName]
            ?.let { root.findAccessibilityNodeInfosByViewId("$packageName:id/$it").firstOrNull() }
            ?: findNode(root) { ADDRESS_BAR_HINT.containsMatchIn(it.viewIdResourceName ?: "") && addressOf(it) != null }
            // Scrolling hides the bar but still shows the page; the tab switcher shows neither.
            ?: return if (showsPage(root)) lastUrls[packageName] else null
        // Someone typing an address has not opened it yet.
        if (bar.isFocused) return null
        val url = addressOf(bar)
        if (url == null) lastUrls.remove(packageName) else lastUrls[packageName] = url
        return url
    }

    private fun showsPage(root: AccessibilityNodeInfo) =
        findNode(root) { it.className?.contains("WebView") == true } != null

    private fun AccessibilityWindowInfo.isPictureInPicture() =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isInPictureInPictureMode

    private fun addressOf(node: AccessibilityNodeInfo) =
        BlockRules.addressIn(node.text?.toString()) ?: BlockRules.addressIn(node.contentDescription?.toString())

    private fun mentionsThisApp(root: AccessibilityNodeInfo): Boolean {
        val label = applicationInfo.loadLabel(packageManager).toString()
        return findNode(root) { it.text?.contains(label) == true } != null
    }

    /** Breadth-first search, bounded so huge pages stay cheap. */
    private fun findNode(root: AccessibilityNodeInfo, matches: (AccessibilityNodeInfo) -> Boolean): AccessibilityNodeInfo? {
        val queue = ArrayDeque(listOf(root))
        var visited = 0
        while (queue.isNotEmpty() && visited++ < MAX_NODES) {
            val node = queue.removeFirst()
            if (matches(node)) return node
            for (i in 0 until node.childCount) node.getChild(i)?.let(queue::add)
        }
        return null
    }

    private fun show(block: Block, rules: BlockRules, packageName: String, url: String?, isActive: Boolean) {
        val site = url?.let { rulesHost(it) }
        val key = site ?: packageName
        val now = SystemClock.elapsedRealtime()
        if (key == lastBlockedKey && now - lastBlock < REPEAT_BLOCK_GAP_MS) return
        // In split screen or pop-up view it stays visible beside the blocked page.
        // Reopening that page would not help, so only act when it is being used.
        if (key == lastBlockedKey && BlockedActivity.isShowing) {
            if (isActive) performGlobalAction(GLOBAL_ACTION_HOME)
            return
        }
        lastBlockedKey = key
        lastBlock = now
        flushUsage()
        startActivity(BlockedActivity.intent(this, rules, block, packageName, site))
    }

    private fun rulesHost(url: String) = url.substringAfter("://").substringBefore('/').substringBefore('?')
}
