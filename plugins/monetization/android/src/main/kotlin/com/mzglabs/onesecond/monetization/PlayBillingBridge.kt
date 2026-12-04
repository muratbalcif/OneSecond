package com.mzglabs.onesecond.monetization

import android.app.Activity
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Google Play Billing Library 9.x bridge. Acknowledge/consume stay server-owned after MZG grant;
 * this class only connects, queries ProductDetails, launches the flow, and forwards purchase tokens.
 */
class PlayBillingBridge(
    private val activityProvider: () -> Activity?,
    private val emit: (String, Array<Any>) -> Unit,
) : PurchasesUpdatedListener {
    private var client: BillingClient? = null
    private val connected = AtomicBoolean(false)
    private val connecting = AtomicBoolean(false)
    private val productCache = ConcurrentHashMap<String, ProductDetails>()
    private val requestProducts = ConcurrentHashMap<String, String>()

    fun supportsStore(): Boolean = true

    fun isConnected(): Boolean = connected.get()

    fun startConnection() {
        val host = activityProvider() ?: return emitError("NO_ACTIVITY")
        if (connected.get()) {
            emit("billing_connected", emptyArray())
            return
        }
        if (!connecting.compareAndSet(false, true)) return
        val billing = BillingClient.newBuilder(host)
            .setListener(this)
            .enablePendingPurchases(
                PendingPurchasesParams.newBuilder().enableOneTimeProducts().build(),
            )
            .build()
        client = billing
        billing.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                connecting.set(false)
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    connected.set(true)
                    emit("billing_connected", emptyArray())
                } else {
                    connected.set(false)
                    emitError(mapCode(result.responseCode), result.debugMessage)
                }
            }

            override fun onBillingServiceDisconnected() {
                connected.set(false)
                connecting.set(false)
                emit("billing_disconnected", emptyArray())
                // Automatic reconnection attempt.
                host.runOnUiThread { startConnection() }
            }
        })
    }

    fun queryProducts(productIdsCsv: String) {
        val billing = client
        if (billing == null || !connected.get()) {
            emit("product_query_failed", arrayOf("NOT_CONNECTED"))
            return
        }
        val ids = productIdsCsv.split(',').map { it.trim() }.filter { it.isNotEmpty() }.distinct()
        if (ids.isEmpty()) {
            emit("products_loaded", arrayOf("[]"))
            return
        }
        val products = ids.map {
            QueryProductDetailsParams.Product.newBuilder()
                .setProductId(it)
                .setProductType(BillingClient.ProductType.INAPP)
                .build()
        }
        billing.queryProductDetailsAsync(
            QueryProductDetailsParams.newBuilder().setProductList(products).build(),
        ) { result, detailsResult ->
            if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                emit("product_query_failed", arrayOf(mapCode(result.responseCode)))
                return@queryProductDetailsAsync
            }
            val list = detailsResult.productDetailsList
            productCache.clear()
            val payload = JSONArray()
            for (details in list) {
                productCache[details.productId] = details
                payload.put(productJson(details))
            }
            emit("products_loaded", arrayOf(payload.toString()))
        }
    }

    fun purchase(productId: String, requestId: String) {
        val host = activityProvider()
        val billing = client
        val details = productCache[productId]
        if (host == null || billing == null || !connected.get() || details == null) {
            emit("purchase_failed", arrayOf(requestId, productId, "PRODUCT_UNAVAILABLE", ""))
            return
        }
        val offer = details.oneTimePurchaseOfferDetails
            ?: details.oneTimePurchaseOfferDetailsList?.firstOrNull()
        if (offer == null) {
            emit("purchase_failed", arrayOf(requestId, productId, "OFFER_UNAVAILABLE", ""))
            return
        }
        requestProducts[requestId] = productId
        emit("purchase_started", arrayOf(requestId, productId))
        val params = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(details)
            .build()
        val flow = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(params))
            .setObfuscatedAccountId(requestId.take(64))
            .build()
        host.runOnUiThread {
            val result = billing.launchBillingFlow(host, flow)
            if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                emit("purchase_failed", arrayOf(requestId, productId, mapCode(result.responseCode), result.debugMessage))
            }
        }
    }

    fun queryOwnedPurchases() {
        val billing = client
        if (billing == null || !connected.get()) {
            emit("restore_completed", arrayOf("[]"))
            return
        }
        billing.queryPurchasesAsync(
            QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build(),
        ) { result, purchases ->
            if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                emit("restore_completed", arrayOf("[]"))
                return@queryPurchasesAsync
            }
            emit("restore_completed", arrayOf(purchasesJson(purchases).toString()))
        }
    }

    fun restorePurchases() = queryOwnedPurchases()

    /** No-op locally: MZG acknowledges/consumes after grant. Kept for GDScript contract. */
    fun finishVerifiedTransaction(@Suppress("UNUSED_PARAMETER") transactionId: String) = Unit

    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                if (purchases.isNullOrEmpty()) return
                for (purchase in purchases) emitPurchase(purchase)
            }
            BillingClient.BillingResponseCode.USER_CANCELED -> {
                val requestId = requestProducts.keys.firstOrNull().orEmpty()
                val productId = requestProducts.remove(requestId).orEmpty()
                emit("purchase_cancelled", arrayOf(requestId, productId, "USER_CANCELED"))
            }
            else -> {
                val requestId = requestProducts.keys.firstOrNull().orEmpty()
                val productId = requestProducts.remove(requestId).orEmpty()
                emit("purchase_failed", arrayOf(requestId, productId, mapCode(result.responseCode), result.debugMessage))
            }
        }
    }

    fun dispose() {
        connected.set(false)
        connecting.set(false)
        productCache.clear()
        requestProducts.clear()
        client?.endConnection()
        client = null
    }

    private fun emitPurchase(purchase: Purchase) {
        val productId = purchase.products.firstOrNull().orEmpty()
        val requestId = requestProducts.entries.firstOrNull { it.value == productId }?.key
            ?: purchase.accountIdentifiers?.obfuscatedAccountId.orEmpty()
        if (requestId.isNotEmpty()) requestProducts.remove(requestId)
        val pending = purchase.purchaseState == Purchase.PurchaseState.PENDING
        val payload = JSONObject()
            .put("request_id", requestId)
            .put("transaction_id", purchase.orderId ?: purchase.purchaseToken.take(64))
            .put("product_id", productId)
            .put("platform", "android")
            .put("purchase_token", purchase.purchaseToken)
            .put("pending", pending)
            .put("acknowledged", purchase.isAcknowledged)
            .put("quantity", purchase.quantity)
        if (pending) {
            emit("purchase_pending", arrayOf(payload.toString()))
        } else {
            emit("purchase_received", arrayOf(payload.toString()))
        }
    }

    private fun productJson(details: ProductDetails): JSONObject {
        val offer = details.oneTimePurchaseOfferDetails
            ?: details.oneTimePurchaseOfferDetailsList?.firstOrNull()
        return JSONObject()
            .put("product_id", details.productId)
            .put("title", details.title)
            .put("description", details.description)
            .put("localized_price", offer?.formattedPrice ?: "")
            .put("currency_code", offer?.priceCurrencyCode ?: "")
            .put("price_amount_micros", offer?.priceAmountMicros ?: 0L)
            .put("status", if (offer != null) "AVAILABLE" else "UNAVAILABLE")
    }

    private fun purchasesJson(purchases: List<Purchase>): JSONArray {
        val array = JSONArray()
        for (purchase in purchases) {
            array.put(
                JSONObject()
                    .put("request_id", "")
                    .put("transaction_id", purchase.orderId ?: purchase.purchaseToken.take(64))
                    .put("product_id", purchase.products.firstOrNull().orEmpty())
                    .put("platform", "android")
                    .put("purchase_token", purchase.purchaseToken)
                    .put("pending", purchase.purchaseState == Purchase.PurchaseState.PENDING)
                    .put("acknowledged", purchase.isAcknowledged)
                    .put("quantity", purchase.quantity),
            )
        }
        return array
    }

    private fun emitError(code: String, message: String = "") {
        emit("billing_error", arrayOf(code, message))
    }

    private fun mapCode(code: Int): String = when (code) {
        BillingClient.BillingResponseCode.OK -> "OK"
        BillingClient.BillingResponseCode.USER_CANCELED -> "USER_CANCELED"
        BillingClient.BillingResponseCode.SERVICE_UNAVAILABLE -> "SERVICE_UNAVAILABLE"
        BillingClient.BillingResponseCode.BILLING_UNAVAILABLE -> "BILLING_UNAVAILABLE"
        BillingClient.BillingResponseCode.ITEM_UNAVAILABLE -> "ITEM_UNAVAILABLE"
        BillingClient.BillingResponseCode.DEVELOPER_ERROR -> "DEVELOPER_ERROR"
        BillingClient.BillingResponseCode.ERROR -> "ERROR"
        BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> "ITEM_ALREADY_OWNED"
        BillingClient.BillingResponseCode.ITEM_NOT_OWNED -> "ITEM_NOT_OWNED"
        BillingClient.BillingResponseCode.NETWORK_ERROR -> "NETWORK_ERROR"
        else -> "BILLING_$code"
    }
}
