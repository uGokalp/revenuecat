package com.godotx.revenuecat

import android.app.Activity
import android.util.Log
import com.revenuecat.purchases.CacheFetchPolicy
import com.revenuecat.purchases.CustomerInfo
import com.revenuecat.purchases.EntitlementInfo
import com.revenuecat.purchases.LogLevel
import com.revenuecat.purchases.Offering
import com.revenuecat.purchases.Offerings
import com.revenuecat.purchases.Package
import com.revenuecat.purchases.PurchaseParams
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.PurchasesError
import com.revenuecat.purchases.PurchasesErrorCode
import com.revenuecat.purchases.getProductsWith
import com.revenuecat.purchases.interfaces.GetStoreProductsCallback
import com.revenuecat.purchases.interfaces.LogInCallback
import com.revenuecat.purchases.interfaces.ManageSubscriptionsCallback
import com.revenuecat.purchases.interfaces.PurchaseCallback
import com.revenuecat.purchases.interfaces.ReceiveCustomerInfoCallback
import com.revenuecat.purchases.interfaces.ReceiveOfferingsCallback
import com.revenuecat.purchases.interfaces.UpdatedCustomerInfoListener
import com.revenuecat.purchases.models.StoreProduct
import com.revenuecat.purchases.models.StoreTransaction
import com.revenuecat.purchases.restorePurchasesWith
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.GodotPluginRegistry
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.util.Date

class RevenueCatPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private val TAG = RevenueCatPlugin::class.java.simpleName
    }

    private var currentCustomerInfo: CustomerInfo? = null
    private var cachedCustomerInfoDict: Dictionary? = null
    private var cachedCustomerInfoDictSource: CustomerInfo? = null

    override fun getPluginName(): String {
        return "GodotxRevenueCat"
    }

    override fun getPluginSignals(): Set<SignalInfo> {
        return setOf(
            SignalInfo("customer_info_changed", Dictionary::class.java),
            SignalInfo("customer_info", Dictionary::class.java),
            SignalInfo("purchase_result", Dictionary::class.java),
            SignalInfo("offerings", Dictionary::class.java),
            SignalInfo("products", Dictionary::class.java),
            SignalInfo("login_finished", Dictionary::class.java),
            SignalInfo("logout_finished", Dictionary::class.java),
            SignalInfo("subscriber", Boolean::class.javaObjectType),
            SignalInfo("entitlement", String::class.java, Boolean::class.javaObjectType),
            SignalInfo("paywall_result", Dictionary::class.java),
            SignalInfo("restore_finished", Dictionary::class.java),
            SignalInfo("manage_subscriptions_finished", Dictionary::class.java)
        )
    }

    private fun act(): Activity? {
        val a = activity
        if (a == null) {
            Log.e(TAG, "Activity is null")
        }
        return a
    }

    private fun unix(date: Date?): Long {
        return date?.time?.div(1000) ?: 0L
    }

    private fun stringArray(values: Collection<String>?): Array<String> {
        return values?.toTypedArray() ?: emptyArray()
    }

    private fun entitlementDict(info: EntitlementInfo): Dictionary {
        val d = Dictionary()
        d["identifier"] = info.identifier
        d["is_active"] = info.isActive
        d["will_renew"] = info.willRenew
        d["period_type"] = info.periodType.name
        d["latest_purchase_date"] = unix(info.latestPurchaseDate)
        d["original_purchase_date"] = unix(info.originalPurchaseDate)
        d["expiration_date"] = unix(info.expirationDate)
        d["store"] = info.store.name
        d["product_identifier"] = info.productIdentifier
        d["product_plan_identifier"] = info.productPlanIdentifier ?: ""
        d["is_sandbox"] = info.isSandbox
        d["unsubscribe_detected_at"] = unix(info.unsubscribeDetectedAt)
        d["billing_issue_detected_at"] = unix(info.billingIssueDetectedAt)
        d["ownership_type"] = info.ownershipType.name
        return d
    }

    private fun customerInfoDict(info: CustomerInfo?): Dictionary {
        if (info != null && info === cachedCustomerInfoDictSource && cachedCustomerInfoDict != null) {
            return cachedCustomerInfoDict!!
        }
        val d = buildCustomerInfoDict(info)
        if (info != null) {
            cachedCustomerInfoDict = d
            cachedCustomerInfoDictSource = info
        }
        return d
    }

    private fun buildCustomerInfoDict(info: CustomerInfo?): Dictionary {
        val d = Dictionary()
        d["active_entitlements"] = info?.entitlements?.active?.size ?: 0
        // Must stay String[]: Godot's JNI bridge converts it to PackedStringArray, a List would reach GDScript as an opaque JavaObject.
        d["active_ids"] = stringArray(info?.entitlements?.active?.keys)
        val entitlements = Dictionary()
        info?.entitlements?.all?.forEach { (id, entitlement) ->
            entitlements[id] = entitlementDict(entitlement)
        }
        d["entitlements"] = entitlements
        d["active_subscriptions"] = stringArray(info?.activeSubscriptions)
        d["all_purchased_product_identifiers"] = stringArray(info?.allPurchasedProductIds)
        d["latest_expiration_date"] = unix(info?.latestExpirationDate)
        d["first_seen"] = unix(info?.firstSeen)
        d["original_app_user_id"] = info?.originalAppUserId ?: ""
        d["management_url"] = info?.managementURL?.toString() ?: ""
        d["original_purchase_date"] = unix(info?.originalPurchaseDate)
        d["original_application_version"] = ""

        val transactions = info?.nonSubscriptionTransactions ?: emptyList()
        d["transactions"] = Array<Any>(transactions.size) { index ->
            val tx = transactions[index]
            Dictionary().apply {
                this["product_id"] = tx.productIdentifier
                this["transaction_id"] = tx.storeTransactionId?.takeIf { it.isNotEmpty() } ?: tx.transactionIdentifier
                this["purchase_date"] = unix(tx.purchaseDate)
                this["is_sandbox"] = tx.isSandbox
            }
        }
        d["request_date"] = unix(info?.requestDate)
        d["storefront"] = if (Purchases.isConfigured) {
            Purchases.sharedInstance.storefrontCountryCode ?: ""
        } else {
            ""
        }
        d["error"] = ""
        d["error_code"] = ""
        return d
    }

    private fun errorDict(error: PurchasesError?, fallback: String = "", fallbackCode: String = ""): Pair<String, String> {
        if (error != null) {
            return error.message to error.code.name
        }
        if (fallback.isNotEmpty()) {
            return fallback to fallbackCode.ifEmpty { fallback }
        }
        return "" to ""
    }

    private fun putError(d: Dictionary, error: PurchasesError?, fallback: String = "", fallbackCode: String = "") {
        val (message, code) = errorDict(error, fallback, fallbackCode)
        d["error"] = message
        d["error_code"] = code
    }

    private fun purchaseResultDict(
        cancelled: Boolean,
        info: CustomerInfo?,
        error: PurchasesError?,
        productId: String,
        transactionId: String,
        fallback: String = "",
        fallbackCode: String = ""
    ): Dictionary {
        val isCancelled = cancelled || error?.code == PurchasesErrorCode.PurchaseCancelledError
        val d = Dictionary()
        d["cancelled"] = isCancelled
        d["active_entitlements"] = info?.entitlements?.active?.size ?: 0
        d["active_ids"] = stringArray(info?.entitlements?.active?.keys)
        if (isCancelled) {
            d["error"] = ""
            d["error_code"] = PurchasesErrorCode.PurchaseCancelledError.name
        } else {
            putError(d, error, fallback, fallbackCode)
        }
        d["product_id"] = productId
        d["transaction_id"] = transactionId
        d["customer_info"] = customerInfoDict(info)
        return d
    }

    private fun restoreReturnedPurchases(info: CustomerInfo): Boolean {
        return info.entitlements.active.isNotEmpty()
            || info.nonSubscriptionTransactions.isNotEmpty()
            || info.activeSubscriptions.isNotEmpty()
            || info.allPurchasedProductIds.isNotEmpty()
    }

    private fun emitOnMain(name: String, vararg args: Any?) {
        val a = activity
        if (a == null) {
            emitSignal(name, *args)
            return
        }

        a.runOnUiThread {
            emitSignal(name, *args)
        }
    }

    private fun paywallResult(status: String, reason: String, entitlements: Int): Dictionary {
        val d = Dictionary()
        d["status"] = status
        d["reason"] = reason
        d["entitlements"] = entitlements
        return d
    }

    @UsedByGodot
    fun initialize(api_key: String, user_id: String, debug: Boolean) {
        val a = activity
        if (a == null) {
            Log.e(TAG, "Activity is null")
            val d = Dictionary()
            d["error"] = "activity_null"
            d["error_code"] = "activity_null"
            emitSignal("customer_info", d)
            return
        }

        Purchases.logLevel = if (debug) LogLevel.DEBUG else LogLevel.ERROR

        val builder = PurchasesConfiguration.Builder(a, api_key)
        if (user_id.isNotEmpty()) {
            builder.appUserID(user_id)
        }

        Purchases.configure(builder.build())

        Purchases.sharedInstance.updatedCustomerInfoListener =
            UpdatedCustomerInfoListener { customerInfo ->
                currentCustomerInfo = customerInfo
                emitOnMain("customer_info_changed", customerInfoDict(customerInfo))
            }

        get_customer_info()
    }

    @UsedByGodot
    fun set_attributes(attributes: Dictionary) {
        val map = HashMap<String, String>()
        for ((key, value) in attributes) {
            if (key is String && value is String) {
                map[key] = value
            }
        }
        Purchases.sharedInstance.setAttributes(map)
    }

    @UsedByGodot
    fun get_customer_info() {
        Purchases.sharedInstance.getCustomerInfo(
            CacheFetchPolicy.CACHED_OR_FETCHED,
            object : ReceiveCustomerInfoCallback {
                override fun onError(error: PurchasesError) {
                    val d = Dictionary()
                    d.putAll(customerInfoDict(currentCustomerInfo))
                    putError(d, error)
                    emitOnMain("customer_info", d)
                }

                override fun onReceived(customerInfo: CustomerInfo) {
                    currentCustomerInfo = customerInfo
                    emitOnMain("customer_info", customerInfoDict(customerInfo))
                }
            }
        )
    }

    @UsedByGodot
    fun purchase(pid: String) {
        val a = act()
        if (a == null) {
            emitOnMain(
                "purchase_result",
                purchaseResultDict(false, currentCustomerInfo, null, pid, "", "activity_null", "activity_null")
            )
            return
        }

        val cached = RevenueCatRuntimeCache.freshProduct(pid)
        if (cached != null) {
            startPurchase(a, pid, cached)
            return
        }

        Purchases.sharedInstance.getProducts(listOf(pid), object : GetStoreProductsCallback {
            override fun onError(error: PurchasesError) {
                emitOnMain(
                    "purchase_result",
                    purchaseResultDict(false, currentCustomerInfo, error, pid, "")
                )
            }

            override fun onReceived(storeProducts: List<StoreProduct>) {
                if (storeProducts.isEmpty()) {
                    emitOnMain(
                        "purchase_result",
                        purchaseResultDict(false, currentCustomerInfo, null, pid, "", "not_found", "not_found")
                    )
                    return
                }

                RevenueCatRuntimeCache.storeProducts(storeProducts)
                startPurchase(a, pid, storeProducts.first())
            }
        })
    }

    private fun startPurchase(activity: Activity, pid: String, product: StoreProduct) {
        val params = PurchaseParams.Builder(activity, product).build()
        Purchases.sharedInstance.purchase(params, object : PurchaseCallback {
            override fun onError(error: PurchasesError, userCancelled: Boolean) {
                emitOnMain(
                    "purchase_result",
                    purchaseResultDict(userCancelled, currentCustomerInfo, error, pid, "")
                )
            }

            override fun onCompleted(
                storeTransaction: StoreTransaction,
                customerInfo: CustomerInfo
            ) {
                currentCustomerInfo = customerInfo
                emitOnMain(
                    "purchase_result",
                    purchaseResultDict(
                        false,
                        customerInfo,
                        null,
                        pid,
                        storeTransaction.orderId ?: ""
                    )
                )
            }
        })
    }

    @UsedByGodot
    fun purchase_package(offering_id: String, package_id: String) {
        val a = act()
        if (a == null) {
            emitOnMain(
                "purchase_result",
                purchaseResultDict(false, currentCustomerInfo, null, "", "", "activity_null", "activity_null")
            )
            return
        }

        val cached = RevenueCatRuntimeCache.freshOfferings()
        if (cached != null) {
            purchaseCachedPackage(a, cached, offering_id, package_id)
            return
        }

        Purchases.sharedInstance.getOfferings(object : ReceiveOfferingsCallback {
            override fun onError(error: PurchasesError) {
                emitOnMain(
                    "purchase_result",
                    purchaseResultDict(false, currentCustomerInfo, error, "", "")
                )
            }

            override fun onReceived(offerings: Offerings) {
                RevenueCatRuntimeCache.storeOfferings(offerings)
                purchaseCachedPackage(a, offerings, offering_id, package_id)
            }
        })
    }

    private fun purchaseCachedPackage(
        activity: Activity,
        offerings: Offerings,
        offering_id: String,
        package_id: String
    ) {
        val offering =
            if (offering_id.isNotEmpty()) offerings.all[offering_id] else offerings.current

        if (offering == null) {
            emitOnMain(
                "purchase_result",
                purchaseResultDict(false, currentCustomerInfo, null, "", "", "offering_not_found", "offering_not_found")
            )
            return
        }

        val pkg = offering.availablePackages.firstOrNull { it.identifier == package_id }

        if (pkg == null) {
            emitOnMain(
                "purchase_result",
                purchaseResultDict(false, currentCustomerInfo, null, "", "", "package_not_found", "package_not_found")
            )
            return
        }

        val params = PurchaseParams.Builder(activity, pkg).build()

        Purchases.sharedInstance.purchase(params, object : PurchaseCallback {
            override fun onError(error: PurchasesError, userCancelled: Boolean) {
                emitOnMain(
                    "purchase_result",
                    purchaseResultDict(userCancelled, currentCustomerInfo, error, pkg.product.id, "")
                )
            }

            override fun onCompleted(
                storeTransaction: StoreTransaction,
                customerInfo: CustomerInfo
            ) {
                currentCustomerInfo = customerInfo
                emitOnMain(
                    "purchase_result",
                    purchaseResultDict(
                        false,
                        customerInfo,
                        null,
                        pkg.product.id,
                        storeTransaction.orderId ?: ""
                    )
                )
            }
        })
    }

    private fun emitRestoreFinished(success: Boolean, info: CustomerInfo?, error: PurchasesError?) {
        val d = Dictionary()
        d["success"] = success
        d["restored"] = success && info != null && restoreReturnedPurchases(info)
        d["active_entitlements"] = info?.entitlements?.active?.size ?: 0
        putError(d, error)
        d["customer_info"] = customerInfoDict(info)
        emitOnMain("restore_finished", d)
    }

    @UsedByGodot
    fun restore_purchases() {
        Purchases.sharedInstance.restorePurchasesWith(
            onError = { error ->
                emitRestoreFinished(false, currentCustomerInfo, error)
            },
            onSuccess = { customerInfo ->
                currentCustomerInfo = customerInfo
                emitRestoreFinished(true, customerInfo, null)
            }
        )
    }

    private fun productDict(product: StoreProduct): Dictionary {
        return Dictionary().apply {
            this["id"] = product.id
            this["title"] = product.title
            this["description"] = product.description
            this["price"] = product.price.formatted
            this["amount"] = product.price.amountMicros / 1_000_000.0
            this["currency"] = product.price.currencyCode
        }
    }

    private fun packageDict(pkg: Package): Dictionary {
        return Dictionary().apply {
            this["identifier"] = pkg.identifier
            this["package_type"] = pkg.packageType.name
            this["product"] = productDict(pkg.product)
        }
    }

    // Object[], never ArrayList and never Array<Dictionary>: Godot's JNI
    // (jni_utils.cpp _jobject_to_variant) matches exactly "[Ljava.lang.Object;" to build a
    // Godot Array, recursing into each element. Anything else reaches GDScript as an opaque
    // JavaObject. Same constraint fetch_products is written against.
    private fun packagesArray(packages: List<Package>): Array<Any> {
        return Array<Any>(packages.size) { index -> packageDict(packages[index]) }
    }

    private fun offeringsArray(offerings: List<Offering>): Array<Any> {
        return Array<Any>(offerings.size) { index ->
            Dictionary().apply {
                this["identifier"] = offerings[index].identifier
                this["packages"] = packagesArray(offerings[index].availablePackages)
            }
        }
    }

    @UsedByGodot
    fun fetch_offerings() {
        Purchases.sharedInstance.getOfferings(
            object : ReceiveOfferingsCallback {
                override fun onError(error: PurchasesError) {
                    val result = Dictionary()
                    putError(result, error)
                    result["identifier"] = ""
                    result["packages"] = emptyArray<Any>()
                    result["offerings"] = emptyArray<Any>()
                    emitOnMain("offerings", result)
                }

                override fun onReceived(offerings: Offerings) {
                    RevenueCatRuntimeCache.storeOfferings(offerings)
                    val current = offerings.current

                    val result = Dictionary()
                    result["error"] = ""
                    result["error_code"] = ""
                    result["identifier"] = current?.identifier ?: ""
                    result["packages"] = packagesArray(current?.availablePackages ?: emptyList())
                    result["offerings"] = offeringsArray(offerings.all.values.toList())
                    emitOnMain("offerings", result)
                }
            }
        )
    }

    @UsedByGodot
    fun fetch_products(ids: Array<String>) {
        Purchases.sharedInstance.getProductsWith(
            productIds = ids.toList(),

            onError = { error ->
                val result = Dictionary()
                result["products"] = emptyArray<Any>()
                putError(result, error)
                emitOnMain("products", result)
            },

            onGetStoreProducts = { products ->
                if (products.isNotEmpty()) {
                    RevenueCatRuntimeCache.storeProducts(products)
                }
                val arr = Array<Any>(products.size) { index -> productDict(products[index]) }

                val result = Dictionary()
                result["products"] = arr
                if (products.isEmpty() && ids.isNotEmpty()) {
                    result["error"] = "not_found"
                    result["error_code"] = "not_found"
                } else {
                    result["error"] = ""
                    result["error_code"] = ""
                }
                emitOnMain("products", result)
            }
        )
    }

    @UsedByGodot
    fun login(user_id: String) {
        Purchases.sharedInstance.logIn(
            user_id,
            object : LogInCallback {

                override fun onError(error: PurchasesError) {
                    val d = Dictionary()
                    d["success"] = false
                    putError(d, error)
                    emitOnMain("login_finished", d)
                }

                override fun onReceived(customerInfo: CustomerInfo, created: Boolean) {
                    currentCustomerInfo = customerInfo
                    val d = Dictionary()
                    d["success"] = true
                    d["created"] = created
                    d["error"] = ""
                    d["error_code"] = ""
                    d["active_entitlements"] = customerInfo.entitlements.active.size
                    d["customer_info"] = customerInfoDict(customerInfo)
                    emitOnMain("login_finished", d)
                }
            }
        )
    }

    @UsedByGodot
    fun logout() {
        Purchases.sharedInstance.logOut(
            object : ReceiveCustomerInfoCallback {
                override fun onError(error: PurchasesError) {
                    val d = Dictionary()
                    d["success"] = false
                    putError(d, error)
                    emitOnMain("logout_finished", d)
                }

                override fun onReceived(customerInfo: CustomerInfo) {
                    currentCustomerInfo = customerInfo
                    val d = Dictionary()
                    d["success"] = true
                    d["error"] = ""
                    d["error_code"] = ""
                    d["active_entitlements"] = customerInfo.entitlements.active.size
                    d["customer_info"] = customerInfoDict(customerInfo)
                    emitOnMain("logout_finished", d)
                }
            }
        )
    }

    @UsedByGodot
    fun is_subscriber() {
        Purchases.sharedInstance.getCustomerInfo(
            CacheFetchPolicy.CACHED_OR_FETCHED,
            object : ReceiveCustomerInfoCallback {
                override fun onError(error: PurchasesError) {
                    emitOnMain("subscriber", false)
                }

                override fun onReceived(customerInfo: CustomerInfo) {
                    currentCustomerInfo = customerInfo
                    val isSubscriber: Boolean = customerInfo.entitlements.active.isNotEmpty()
                    emitOnMain("subscriber", isSubscriber)
                }
            }
        )
    }

    @UsedByGodot
    fun check_entitlement(entitlement_id: String) {
        Purchases.sharedInstance.getCustomerInfo(
            CacheFetchPolicy.CACHED_OR_FETCHED,
            object : ReceiveCustomerInfoCallback {
                override fun onError(error: PurchasesError) {
                    emitOnMain("entitlement", entitlement_id, false)
                }

                override fun onReceived(customerInfo: CustomerInfo) {
                    currentCustomerInfo = customerInfo
                    val ent = customerInfo.entitlements[entitlement_id]
                    emitOnMain("entitlement", entitlement_id, ent?.isActive == true)
                }
            }
        )
    }

    @UsedByGodot
    fun has_entitlement(entitlement_id: String): Boolean {
        val info = currentCustomerInfo
        if (info == null) {
            // Official path is getCustomerInfo then isActive. Do not block the Godot thread.
            // CACHE_ONLY fills the plugin cache when the SDK already has CustomerInfo; the
            // fetched answer is also delivered on the entitlement signal.
            Purchases.sharedInstance.getCustomerInfo(
                CacheFetchPolicy.CACHE_ONLY,
                object : ReceiveCustomerInfoCallback {
                    override fun onError(error: PurchasesError) {
                        check_entitlement(entitlement_id)
                    }

                    override fun onReceived(customerInfo: CustomerInfo) {
                        currentCustomerInfo = customerInfo
                        val ent = customerInfo.entitlements[entitlement_id]
                        emitOnMain("entitlement", entitlement_id, ent?.isActive == true)
                    }
                }
            )
            return false
        }
        val ent = info.entitlements[entitlement_id]
        return ent?.isActive == true
    }

    @UsedByGodot
    fun show_manage_subscriptions() {
        val a = activity
        if (a == null) {
            val d = Dictionary()
            d["success"] = false
            d["error"] = "activity_null"
            d["error_code"] = "activity_null"
            emitOnMain("manage_subscriptions_finished", d)
            return
        }

        Purchases.sharedInstance.showManageSubscriptions(
            a,
            object : ManageSubscriptionsCallback {
                override fun onSuccess() {
                    val d = Dictionary()
                    d["success"] = true
                    d["error"] = ""
                    d["error_code"] = ""
                    emitOnMain("manage_subscriptions_finished", d)
                }

                override fun onError(error: PurchasesError) {
                    val d = Dictionary()
                    d["success"] = false
                    putError(d, error)
                    emitOnMain("manage_subscriptions_finished", d)
                }
            }
        )
    }

    fun emitPaywallResult(data: Dictionary) {
        emitOnMain("paywall_result", data)
    }

    @UsedByGodot
    fun present_paywall(offering_id: String) {
        val uiPlugin = try {
            GodotPluginRegistry.getPluginRegistry().getPlugin("GodotxRevenueCatUI")
        } catch (error: Throwable) {
            null
        }

        if (uiPlugin == null) {
            emitOnMain("paywall_result", paywallResult("error", "ui_plugin_absent", 0))
            return
        }

        try {
            uiPlugin.javaClass.getMethod("present_paywall", String::class.java).invoke(uiPlugin, offering_id)
        } catch (error: Throwable) {
            emitOnMain("paywall_result", paywallResult("error", "ui_plugin_absent", 0))
        }
    }
}
