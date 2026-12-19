package com.godotx.revenuecat

import com.revenuecat.purchases.Offerings
import com.revenuecat.purchases.models.StoreProduct

object RevenueCatRuntimeCache {
    private const val TTL_MS = 300_000L

    @Volatile
    var offerings: Offerings? = null
        private set

    @Volatile
    private var offeringsFetchedAt: Long = 0

    private val products = HashMap<String, StoreProduct>()

    @Volatile
    private var productsFetchedAt: Long = 0

    @Synchronized
    fun storeOfferings(value: Offerings) {
        offerings = value
        offeringsFetchedAt = System.currentTimeMillis()
        for (offering in value.all.values) {
            for (pkg in offering.availablePackages) {
                products[pkg.product.id] = pkg.product
            }
        }
        productsFetchedAt = offeringsFetchedAt
    }

    @Synchronized
    fun storeProducts(values: List<StoreProduct>) {
        for (product in values) {
            products[product.id] = product
        }
        productsFetchedAt = System.currentTimeMillis()
    }

    @Synchronized
    fun freshOfferings(): Offerings? {
        val cached = offerings ?: return null
        return if (System.currentTimeMillis() - offeringsFetchedAt < TTL_MS) cached else null
    }

    @Synchronized
    fun freshProduct(productId: String): StoreProduct? {
        if (System.currentTimeMillis() - productsFetchedAt >= TTL_MS) {
            return null
        }
        return products[productId]
    }
}
