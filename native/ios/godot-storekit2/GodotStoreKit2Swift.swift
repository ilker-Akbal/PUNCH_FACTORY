import Foundation
import UIKit
import StoreKit
@preconcurrency import GoogleMobileAds
@preconcurrency import UserMessagingPlatform

/// Source integration for Xcode 26 / iOS 26 SDK. Requires a real macOS build and sandbox validation.
@MainActor @objc(PunchFactoryProxy) final class PunchFactoryProxy: NSObject, FullScreenContentDelegate {
    private var productID = ""
    @objc var callback: ((String) -> Void)?
    private var packIDs: Set<String> = []
    private var products: [String: Product] = [:]
    private var querying = false
    private var transactions: [String: Transaction] = [:]
    private var updates: Task<Void, Never>?
    private var expectedBundle = ""
    private var adUnit = ""
    private var rewarded: RewardedAd?
    private var adsInitialized = false
    private var loading = false
    private var showing = false
    private var operation = ""
    private var started = false

    private func event(_ kind: String, _ status: String, _ values: [String: Any] = [:]) {
        var body = values; body["kind"] = kind; body["status"] = status
        guard let data = try? JSONSerialization.data(withJSONObject: body), let text = String(data: data, encoding: .utf8) else { return }
        callback?(text)
    }
    private var presenter: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var view = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
        while let next = view?.presentedViewController { view = next }
        return view
    }
    @objc func start(_ configuration: String) {
        guard !started else { return }; started = true
        let data = configuration.data(using: .utf8) ?? Data()
        let config = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        productID = config["product_id"] as? String ?? ""
        packIDs = Set(config["pack_ids"] as? [String] ?? [])
        expectedBundle = config["ios_bundle"] as? String ?? ""
        adUnit = config["ios_rewarded_unit"] as? String ?? ""
        updates = Task { [weak self] in
            for await result in Transaction.updates { await self?.accept(result) }
        }
        reconcile()
        guard !adUnit.isEmpty else { return }
        let parameters = RequestParameters()
        parameters.isTaggedForUnderAgeOfConsent = (config["under_age"] as? Int) == 1
        MobileAds.shared.requestConfiguration.maxAdContentRating = .general
        // No ATT request, no IDFA permission requirement, no tracking-for-reward gate.
        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if error == nil {
                    self.event("overlay", "open")
                    do { try await ConsentForm.loadAndPresentIfRequired(from: self.presenter) }
                    catch { self.event("consent", "error") }
                    self.event("overlay", "closed")
                }
                self.consentResult(error != nil)
            }
        }
    }
    private func consentResult(_ failed: Bool) {
        let allowed = ConsentInformation.shared.canRequestAds
        event("consent", failed ? "error" : "ready", ["can_request_ads": allowed,
            "privacy_required": ConsentInformation.shared.privacyOptionsRequirementStatus == .required])
        if allowed && !adsInitialized {
            adsInitialized = true
            MobileAds.shared.start { [weak self] _ in
                Task { @MainActor [weak self] in self?.event("ads", "initialized") }
            }
        }
    }
    @objc func privacyOptions() {
        guard ConsentInformation.shared.privacyOptionsRequirementStatus == .required else { return }
        Task {
            event("overlay", "open")
            do { try await ConsentForm.presentPrivacyOptionsForm(from: presenter); consentResult(false) }
            catch { consentResult(true) }
            event("overlay", "closed")
        }
    }
    @objc func reconcile() {
        // Inventory reconciliation must work even when the price service is down.
        Task {
            for await result in Transaction.unfinished { await accept(result) }
            // Only the legacy non-consumable may be restored from finished history.
            for await result in Transaction.all {
                if case .verified(let transaction) = result,
                   transaction.productID == productID, transaction.productType == .nonConsumable {
                    await accept(result)
                }
            }
            event("restore", "complete")
        }
        guard !querying else { return }
        querying = true
        Task {
            defer { querying = false }
            products.removeAll()
            guard !expectedBundle.isEmpty, Bundle.main.bundleIdentifier == expectedBundle,
                  packIDs.count == 6, !packIDs.contains(productID) else {
                event("store", "verification_unavailable"); return
            }
            do {
                for item in try await Product.products(for: Array(packIDs)) {
                    if packIDs.contains(item.id), item.type == .consumable, item.price > 0,
                       !item.displayPrice.isEmpty { products[item.id] = item }
                }
                event("store", products.isEmpty ? "unavailable" : "ready",
                      ["prices": products.mapValues { $0.displayPrice }, "query": "returned"])
            } catch { event("store", "unavailable", ["query": "failed"]) }
        }
    }
    @objc func restore() {
        Task {
            do { try await AppStore.sync(); reconcile() }
            catch { event("restore", "unavailable") }
        }
    }
    @objc func purchase(_ sku: String) {
        let context = ["product": sku]
        guard let product = products[sku], product.id == sku, packIDs.contains(sku) else {
            event("purchase", "unavailable", context); return
        }
        Task {
            do {
                switch try await product.purchase() {
                case .success(let result): await accept(result, requested: sku)
                case .pending: event("purchase", "pending", context)
                case .userCancelled: event("purchase", "cancelled", context)
                @unknown default: event("purchase", "interrupted", context)
                }
            } catch is CancellationError { event("purchase", "interrupted", context) }
              catch { event("purchase", "failed", context) }
        }
    }
    private func accept(_ result: VerificationResult<Transaction>, requested: String = "") async {
        let context = ["product": requested]
        guard case .verified(let transaction) = result else { event("purchase", "unverified", context); return }
        let sku = transaction.productID
        let pack = packIDs.contains(sku) && transaction.productType == .consumable
        let legacy = sku == productID && transaction.productType == .nonConsumable
        guard (pack || legacy), requested.isEmpty || (pack && requested == sku),
              transaction.appBundleID == expectedBundle, transaction.purchasedQuantity == 1,
              !pack || transaction.revocationDate == nil else {
            event("purchase", "invalid_purchase", context); return
        }
        do {
            guard case .verified(let app) = try await AppTransaction.shared,
                  !expectedBundle.isEmpty, app.bundleID == expectedBundle,
                  Bundle.main.bundleIdentifier == expectedBundle else {
                event("purchase", "invalid_purchase", context); return
            }
            let id = String(transaction.id)
            transactions[id] = transaction
            let receipt: [String: Any] = ["platform": "ios", "id": id, "product": sku,
                "bundle": expectedBundle, "proof": result.jwsRepresentation,
                "kind": pack ? "consumable" : "legacy", "quantity": transaction.purchasedQuantity,
                "revoked": transaction.revocationDate != nil]
            event("receipt", "verified", ["receipt": receipt, "requested": requested])
        } catch { event("purchase", "verification_unavailable", context) }
    }
    @objc func finish(_ id: String) {
        guard let transaction = transactions.removeValue(forKey: id) else { return }
        Task { await transaction.finish(); event("finish", "complete") }
    }
    @objc func loadRewarded() {
        guard !loading, !showing, rewarded == nil else { return }
        guard adsInitialized, ConsentInformation.shared.canRequestAds else { event("ad", "unavailable"); return }
        loading = true
        Task {
            defer { loading = false }
            do {
                rewarded = try await RewardedAd.load(with: adUnit, request: Request())
                rewarded?.fullScreenContentDelegate = self
                event("ad", "ready")
            } catch { event("ad", "unavailable") }
        }
    }
    @objc func showRewarded(_ id: String) {
        guard !showing, let ad = rewarded, ConsentInformation.shared.canRequestAds else { event("ad", "unavailable"); return }
        operation = id; showing = true; rewarded = nil
        ad.present(from: presenter) { [weak self] in
            Task { @MainActor [weak self] in self?.event("ad", "earned", ["id": id]) }
        }
    }
    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) { event("ad", "open", ["id": operation]) }
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { showing = false; event("ad", "closed", ["id": operation]) }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { showing = false; event("ad", "unavailable", ["id": operation]) }
    @objc func shutdown() { updates?.cancel(); updates = nil; callback = nil }
}
