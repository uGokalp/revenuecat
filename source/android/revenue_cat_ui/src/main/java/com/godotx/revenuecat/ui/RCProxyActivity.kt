package com.godotx.revenuecat.ui

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import com.revenuecat.purchases.Offerings
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesError
import com.revenuecat.purchases.interfaces.ReceiveOfferingsCallback
import com.revenuecat.purchases.ui.revenuecatui.activity.PaywallActivityLauncher
import com.revenuecat.purchases.ui.revenuecatui.activity.PaywallResult
import com.revenuecat.purchases.ui.revenuecatui.activity.PaywallResultHandler

class RCProxyActivity : ComponentActivity(), PaywallResultHandler {

    private lateinit var launcher: PaywallActivityLauncher

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        launcher = PaywallActivityLauncher(
            resultCaller = this,
            resultHandler = this
        )

        val offeringId = intent.getStringExtra("offering_id") ?: ""

        Purchases.sharedInstance.getOfferings(
            object : ReceiveOfferingsCallback {
                override fun onError(error: PurchasesError) {
                    emitBroadcast("error", "fetch_error", 0)
                    finish()
                }

                override fun onReceived(offerings: Offerings) {
                    val offering =
                        if (offeringId.isNotEmpty()) offerings.all[offeringId]
                        else offerings.current

                    if (offering == null) {
                        emitBroadcast("error", "offering_not_found", 0)
                        finish()
                        return
                    }

                    runOnUiThread {
                        launcher.launch(
                            offering,
                            null,
                            true,
                            true
                        )
                    }
                }
            }
        )
    }

    override fun onActivityResult(result: PaywallResult) {
        when (result) {
            is PaywallResult.Purchased -> emitBroadcast(
                "purchased",
                "",
                result.customerInfo.entitlements.active.size
            )
            is PaywallResult.Restored -> emitBroadcast(
                "restored",
                "",
                result.customerInfo.entitlements.active.size
            )
            is PaywallResult.Cancelled -> emitBroadcast("cancelled", "", 0)
            is PaywallResult.Error -> emitBroadcast("error", result.error.message, 0)
        }
        finish()
    }

    private fun emitBroadcast(status: String, reason: String = "", entitlements: Int = 0) {
        val i = Intent("RC_PAYWALL_RESULT")
        i.putExtra("status", status)
        i.putExtra("reason", reason)
        i.putExtra("entitlements", entitlements)
        sendBroadcast(i)
    }

}
