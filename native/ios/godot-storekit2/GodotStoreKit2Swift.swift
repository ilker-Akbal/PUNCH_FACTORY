import Foundation
import UIKit
import StoreKit
@preconcurrency import GoogleMobileAds
@preconcurrency import UserMessagingPlatform

/// Source integration for Xcode 26 / iOS 26 SDK. Requires a real macOS build and sandbox validation.
@MainActor @objc(PunchFactoryProxy) final class PunchFactoryProxy: NSObject, FullScreenContentDelegate {
    private var productID = ""
    @objc var callback: ((String) -> Void)?
    private var product: Product?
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
        Task {
            do {
                let matches = try await Product.products(for: [productID])
                product = matches.first { $0.id == self.productID && $0.type == .nonConsumable && $0.price > 0 }
                if let product {
                    event("store", expectedBundle.isEmpty ? "verification_unavailable" : "ready", ["price": product.displayPrice])
                } else { event("store", "unavailable") }
                for await result in Transaction.unfinished { await accept(result) }
                // Verified history includes revoked transactions; absence alone never revokes.
                for await result in Transaction.all { await accept(result) }
                event("restore", "complete")
            } catch { event("store", "unavailable"); event("restore", "unavailable") }
        }
    }
    @objc func restore() {
        Task {
            do { try await AppStore.sync(); reconcile() }
            catch { event("restore", "unavailable") }
        }
    }
    @objc func purchase() {
        guard let product, !expectedBundle.isEmpty else { event("purchase", "unavailable"); return }
        Task {
            do {
                switch try await product.purchase() {
                case .success(let result): await accept(result)
                case .pending: event("purchase", "pending")
                case .userCancelled: event("purchase", "cancelled")
                @unknown default: event("purchase", "unavailable")
                }
            } catch { event("purchase", "unavailable") }
        }
    }
    private func accept(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { event("purchase", "invalid_purchase"); return }
        guard transaction.productID == productID, transaction.productType == .nonConsumable else { return }
        do {
            guard case .verified(let app) = try await AppTransaction.shared,
                  !expectedBundle.isEmpty, app.bundleID == expectedBundle,
                  Bundle.main.bundleIdentifier == expectedBundle else {
                event("purchase", "invalid_purchase"); return
            }
            let id = String(transaction.id)
            transactions[id] = transaction
            event("receipt", "verified", ["receipt": ["platform": "ios", "id": id,
                "product": productID, "bundle": expectedBundle, "proof": result.jwsRepresentation,
                "revoked": transaction.revocationDate != nil]])
        } catch { event("purchase", "verification_unavailable") }
        // Deliberately unfinished until GDScript has committed the entire profile.
    }
    @objc func finish(_ id: String) {
        guard let transaction = transactions[id] else { return }
        Task { await transaction.finish(); transactions.removeValue(forKey: id); event("finish", "complete") }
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
