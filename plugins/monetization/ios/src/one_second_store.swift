// StoreKit 2 half of the iOS OneSecondMonetization bridge. one_second_ads.mm calls these C entry points and turns
// each callback into the same Godot signal the Android Play Billing bridge emits (args arrive as a JSON array).
// purchase_token is the transaction's signed JWS; MZG verifies it against Apple's root certificate.
import Foundation
import StoreKit

public typealias OSStoreCallback = @convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>) -> Void

private var callback: OSStoreCallback?
private var products: [String: Product] = [:]
private var updates: Task<Void, Never>?

private func send(_ signal: String, _ args: [Any]) {
	guard let data = try? JSONSerialization.data(withJSONObject: args), let json = String(data: data, encoding: .utf8) else { return }
	DispatchQueue.main.async {
		signal.withCString { name in json.withCString { payload in callback?(name, payload) } }
	}
}

private func encode(_ value: Any) -> String {
	guard let data = try? JSONSerialization.data(withJSONObject: value) else { return "[]" }
	return String(data: data, encoding: .utf8) ?? "[]"
}

private func row(_ result: VerificationResult<Transaction>) -> [String: Any]? {
	guard case .verified(let transaction) = result, transaction.revocationDate == nil else { return nil }
	return ["transaction_id": String(transaction.id), "product_id": transaction.productID, "purchase_token": result.jwsRepresentation]
}

/// Unfinished consumables plus current non-consumable entitlements: everything the server may still need to grant.
private func owned() async -> [[String: Any]] {
	var rows: [String: [String: Any]] = [:]
	for await result in Transaction.unfinished {
		if let item = row(result) { rows[item["transaction_id"] as! String] = item }
	}
	for await result in Transaction.currentEntitlements {
		if let item = row(result) { rows[item["transaction_id"] as! String] = item }
	}
	return Array(rows.values)
}

@_cdecl("os_store_set_callback")
public func osStoreSetCallback(_ value: OSStoreCallback) {
	callback = value
}

@_cdecl("os_store_start")
public func osStoreStart() {
	if updates == nil {
		// Ask to Buy approvals, renewals and purchases made on another device arrive here.
		updates = Task.detached {
			for await result in Transaction.updates {
				if let item = row(result) { send("restore_completed", [encode([item])]) }
			}
		}
	}
	send("billing_connected", [])
}

@_cdecl("os_store_query")
public func osStoreQuery(_ csv: UnsafePointer<CChar>) {
	let ids = String(cString: csv).split(separator: ",").map(String.init)
	Task {
		do {
			let loaded = try await Product.products(for: ids)
			let rows: [[String: Any]] = loaded.map { product in
				products[product.id] = product
				return [
					"product_id": product.id,
					"status": "AVAILABLE",
					"localized_price": product.displayPrice,
					"currency_code": product.priceFormatStyle.currencyCode,
					"price_amount_micros": NSDecimalNumber(decimal: product.price * 1_000_000).int64Value,
				]
			}
			send("products_loaded", [encode(rows)])
		} catch {
			send("product_query_failed", ["PRODUCT_QUERY_FAILED"])
		}
	}
}

@_cdecl("os_store_purchase")
public func osStorePurchase(_ productId: UnsafePointer<CChar>, _ requestId: UnsafePointer<CChar>) {
	let pid = String(cString: productId)
	let rid = String(cString: requestId)
	guard let product = products[pid] else {
		send("purchase_failed", [rid, pid, "ITEM_UNAVAILABLE", ""])
		return
	}
	send("purchase_started", [rid, pid])
	Task {
		do {
			switch try await product.purchase() {
			case .success(let result):
				if var item = row(result) {
					item["request_id"] = rid
					send("purchase_received", [encode(item)])
				} else {
					send("purchase_failed", [rid, pid, "UNVERIFIED", "StoreKit could not verify the transaction."])
				}
			case .userCancelled:
				send("purchase_cancelled", [rid, pid, "USER_CANCELED"])
			case .pending:
				send("purchase_pending", [encode(["request_id": rid, "product_id": pid, "pending": true])])
			@unknown default:
				send("purchase_failed", [rid, pid, "UNKNOWN", ""])
			}
		} catch {
			send("purchase_failed", [rid, pid, "PURCHASE_ERROR", error.localizedDescription])
		}
	}
}

@_cdecl("os_store_owned")
public func osStoreOwned() {
	Task { send("restore_completed", [encode(await owned())]) }
}

@_cdecl("os_store_restore")
public func osStoreRestore() {
	Task {
		try? await AppStore.sync()
		send("restore_completed", [encode(await owned())])
	}
}

/// Called only after the server granted the purchase; a consumable stays unfinished (and is re-verified) until then.
@_cdecl("os_store_finish")
public func osStoreFinish(_ transactionId: UnsafePointer<CChar>) {
	let id = String(cString: transactionId)
	Task {
		for await result in Transaction.unfinished {
			if case .verified(let transaction) = result, String(transaction.id) == id {
				await transaction.finish()
			}
		}
	}
}
