package com.godotx.revenuecat.ui

import android.app.Activity
import android.util.Log
import androidx.core.content.ContextCompat
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.GodotPluginRegistry
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

class RevenueCatUIPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private val TAG = RevenueCatUIPlugin::class.java.simpleName
    }

    private var paywallReceiver: android.content.BroadcastReceiver? = null

    override fun getPluginName(): String {
        return "GodotxRevenueCatUI"
    }

    override fun getPluginSignals(): Set<SignalInfo> {
        return setOf(
            SignalInfo("paywall_result", Dictionary::class.java)
        )
    }

    private fun paywallResult(status: String, reason: String, entitlements: Int): Dictionary {
        val d = Dictionary()
        d["status"] = status
        d["reason"] = reason
        d["entitlements"] = entitlements
        return d
    }

    private fun emitPaywallResult(data: Dictionary) {
        val core = try {
            GodotPluginRegistry.getPluginRegistry().getPlugin("GodotxRevenueCat")
        } catch (error: Throwable) {
            null
        }

        if (core != null) {
            try {
                core.javaClass.getMethod("emitPaywallResult", Dictionary::class.java).invoke(core, data)
                return
            } catch (error: Throwable) {
                Log.e(TAG, "Could not forward paywall_result to GodotxRevenueCat", error)
            }
        }

        val a = activity
        if (a == null) {
            emitSignal("paywall_result", data)
            return
        }
        a.runOnUiThread {
            emitSignal("paywall_result", data)
        }
    }

    private fun ensureReceiver(activity: Activity) {
        if (paywallReceiver != null) {
            return
        }

        paywallReceiver = object : android.content.BroadcastReceiver() {
            override fun onReceive(
                context: android.content.Context?,
                intent: android.content.Intent?
            ) {
                val status = intent?.getStringExtra("status") ?: "unknown"
                val reason = intent?.getStringExtra("reason") ?: ""
                val entitlements = intent?.getIntExtra("entitlements", 0) ?: 0
                emitPaywallResult(paywallResult(status, reason, entitlements))
            }
        }

        val filter = android.content.IntentFilter("RC_PAYWALL_RESULT")
        ContextCompat.registerReceiver(
            activity,
            paywallReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED
        )
    }

    @UsedByGodot
    fun present_paywall(offering_id: String) {
        val a = activity
        if (a == null) {
            emitPaywallResult(paywallResult("error", "activity_null", 0))
            return
        }

        ensureReceiver(a)

        val intent = android.content.Intent(a, RCProxyActivity::class.java)
        intent.putExtra("offering_id", offering_id)
        a.startActivity(intent)
    }

    override fun onMainDestroy() {
        super.onMainDestroy()

        val a = activity
        if (a != null && paywallReceiver != null) {
            a.unregisterReceiver(paywallReceiver)
            paywallReceiver = null
        }
    }
}
