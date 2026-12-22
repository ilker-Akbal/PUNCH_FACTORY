import Foundation
import UIKit
import StoreKit
import AuthenticationServices
import CryptoKit
import Security
import FirebaseCore
import FirebaseAuth
import GoogleSignIn
@preconcurrency import GoogleMobileAds
@preconcurrency import UserMessagingPlatform

/// Source integration for Xcode 26 / iOS 26 SDK. Requires a real macOS build and sandbox validation.
@MainActor @objc(PunchFactoryProxy) final class PunchFactoryProxy: NSObject, FullScreenContentDelegate, BannerViewDelegate, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var account: UUID?
    private var banner: BannerView?
    private var bannerGeneration = 0
    private var cloudSandbox = false
    private var routeVerified = false
    private var accountsEnabled = false
    private var units = [String:String]()
    private var interstitial: InterstitialAd?
    private var allowed = false
    private var revision = 0
    private var nonce: String?
    private var epoch = 0
    private var authMode = ""
    private var authAttempt = UUID()
    private var authStage = "auth_config"
    private var googleRedirectRejected = false
    #if targetEnvironment(simulator)
    private var probe = ["consent":0, "adRequest":0, "adsStart":0, "authStart":0]
    #endif
    private var authController: ASAuthorizationController?
    private var observer: NSObjectProtocol?
    private func adRequest() -> Request {
        #if targetEnvironment(simulator)
        probe["adRequest", default:0] += 1
        #endif
        let req = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        req.register(extras)
        return req
    }
    private var productID = ""
    @objc var callback: ((String) -> Void)?
    private var packIDs: Set<String> = []
    private var products: [String: Product] = [:]
    private var querying = false
    private var transactions: [String: Transaction] = [:]
    private var updates: Task<Void, Never>?
    private var expectedBundle = ""
    private var storeChannel = "catalog"
    private var environmentCheck = 0
    private var readyToBuy = false
    private var authorizedSKU: String?
    private var ordering = false
    private var pendingSKU: String?
    private var adUnit = ""
    private var rewarded: RewardedAd?
    private var adsStarting = false
    private var adsInitialized = false
    private var testUnits = false
    private var bannerLimit = 0
    #if !PF_IOS_PRODUCTION
    private let officialUnits = [
        "app_id":"ca-app-pub-3940256099942544~1458002511",
        "banner":"ca-app-pub-3940256099942544/2435281174",
        "interstitial":"ca-app-pub-3940256099942544/4411468910",
        "rewarded":"ca-app-pub-3940256099942544/1712485313"
    ]
    #endif
    private let removeID = "com.ilkerakbal.punchfactory.remove_ads"
    private var automaticBlocked = true
    private var automaticGeneration = 0
    private var ownershipGeneration = 0
    private var routeGeneration = 0
    private var pinnedRoute: String?
    private var authListener: NSObjectProtocol?
    private var authScope: String { "PF.Auth." + storeChannel }
    private var ownerKey: String? {
        guard FirebaseApp.app() != nil, let uid=Auth.auth().currentUser?.uid else { return nil }
        let digest = SHA256.hash(data:Data(uid.utf8)).map { String(format:"%02x",$0) }.joined()
        return authScope + ".owner." + digest
    }
    private func resolveStore() {
        #if PF_IOS_PRODUCTION && !PF_IOS_SANDBOX && !targetEnvironment(simulator)
        guard Bundle.main.bundleIdentifier == "com.ilkerakbal.punchfactory", !started else { return }
        routeGeneration += 1
        let stamp = routeGeneration
        Task {
            var cached = true
            var route = UserDefaults.standard.string(forKey:"PF.VerifiedStore")
            do {
                guard case .verified(let app) = try await AppTransaction.shared,
                      app.bundleID == Bundle.main.bundleIdentifier,
                      app.environment == .sandbox || app.environment == .production else {
                    event("route","failed"); return
                }
                route = app.environment == .sandbox ? "sandbox" : "production"
                cached = false
            } catch { /* An offline hint selects a save only. No payment authority. */ }
            guard stamp == routeGeneration, !started else {return}
            guard let channel=route, ["sandbox","production"].contains(channel) else {
                event("route","failed"); return
            }
            pinnedRoute=channel
            routeVerified = !cached
            if !cached {UserDefaults.standard.set(channel,forKey:"PF.VerifiedStore")}
            event("route",cached ? "offline" : "verified",["environment":channel,"bundle":"com.ilkerakbal.punchfactory"])
        }
        #endif
    }
    private func cancelAutomatic(){
        automaticGeneration += 1
        interstitial=nil
        hideBanner()
    }
    private func ownership(_ owned:Bool, verified:Bool) {
        let key="PF.AdFree."+storeChannel
        if verified { UserDefaults.standard.set(owned,forKey:key) }
        let protected=owned || (!verified && UserDefaults.standard.bool(forKey:key))
        automaticBlocked=protected || !verified
        if automaticBlocked {cancelAutomatic()}
        event("ownership",verified ? "verified" : "unknown",["product":removeID,"owned":protected,"environment":storeChannel])
    }
    private func refreshOwnership() async {
        ownershipGeneration += 1
        let ticket=ownershipGeneration
        guard let app=await verifiedApp() else { if ticket==ownershipGeneration {ownership(false,verified:false)};return }
        var current=false
        var uncertain=false
        for await entry in Transaction.currentEntitlements {
            switch entry {
            case .verified(let item):
                if item.productID==removeID && item.productType == .nonConsumable &&
                    item.appBundleID==expectedBundle && item.environment==app.environment &&
                    item.revocationDate==nil && item.revocationReason==nil && item.ownershipType == .purchased {
                    current=true
                }
            case .unverified(let unsafe, _):
                if unsafe.productID == removeID {uncertain=true}
            }
        }
        guard ticket==ownershipGeneration else {return}
        if !current && UserDefaults.standard.bool(forKey:"PF.AdFree."+storeChannel) {
            // A transient empty sequence isn't a signed refund.
            if let latest=await Transaction.latest(for:removeID), case .verified(let tx)=latest,
               tx.productID==removeID,tx.environment==app.environment,tx.appBundleID==expectedBundle,
               tx.productType == .nonConsumable,tx.revocationDate != nil {
                if ticket==ownershipGeneration {ownership(false,verified:true)}
            } else if ticket==ownershipGeneration {ownership(true,verified:false)}
            return
        }
        ownership(current,verified:!uncertain)
    }
    private func detachListener() {
        if let authListener, FirebaseApp.app() != nil {Auth.auth().removeStateDidChangeListener(authListener)}
        authListener=nil
    }
    private func restoreSession(_ stamp:Int) {
        guard accountsEnabled, pinnedRoute==storeChannel,
              let file=Bundle.main.path(forResource:"GoogleService-Info",ofType:"plist"),
              let options=FirebaseOptions(contentsOfFile:file),options.projectID=="punch-factory",
              options.bundleID==Bundle.main.bundleIdentifier else {
            event("resume_auth","offline",["epoch":stamp]);return
        }
        if FirebaseApp.app()==nil {FirebaseApp.configure(options:options)}
        detachListener()
        authAttempt=UUID()
        let attempt=authAttempt
        authListener=Auth.auth().addStateDidChangeListener { [weak self] _, value in
            Task { @MainActor [weak self] in
                guard let self, attempt==self.authAttempt, self.authListener != nil else {return}
                self.detachListener()
                let defaults=UserDefaults.standard
                guard let user=value, user.uid==Auth.auth().currentUser?.uid,
                      !defaults.bool(forKey:self.authScope+".signedOut") else {
                    self.event("resume_auth","none",["epoch":stamp]);return
                }
                // Never exchange a Firebase identity from the other distribution realm.
                let owner=self.ownerKey.flatMap { defaults.string(forKey:$0) } ?? ""
                if owner.isEmpty && !(self.storeChannel=="sandbox" && !defaults.bool(forKey:"PF.FirstUpgrade")) {
                    self.event("resume_auth","none",["epoch":stamp]);return
                }
                var response:[String:Any]=["epoch":stamp,"account":owner]
                guard self.routeVerified else {
                    self.event("resume_auth","offline",response)
                    return
                }
                do {
                    if let apple=user.providerData.first(where:{$0.providerID=="apple.com"}) {
                        let state: ASAuthorizationAppleIDProvider.CredentialState = try await withCheckedThrowingContinuation { next in
                            ASAuthorizationAppleIDProvider().getCredentialState(forUserID:apple.uid){ state,error in
                                if let error {next.resume(throwing:error)} else {next.resume(returning:state)}
                            }
                        }
                        guard attempt==self.authAttempt else {return}
                        if state == .revoked || state == .notFound {
                            self.event("resume_auth","invalid",["epoch":stamp]);return
                        }
                    }
                    let token=try await user.getIDToken(forcingRefresh:true)
                    guard attempt==self.authAttempt,Auth.auth().currentUser?.uid==user.uid,!token.isEmpty else {return}
                    response["token"]=token
                    self.event("resume_auth","ok",response)
                } catch {
                    guard attempt==self.authAttempt else {return}
                    let err=error as NSError
                    let revoked=err.domain=="FIRAuthErrorDomain" && [17005,17011,17017,17021].contains(err.code)
                    self.event("resume_auth",revoked ? "invalid" : "offline",response)
                }
            }
        }
    }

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
        guard !started else { return }
        let data = configuration.data(using: .utf8) ?? Data()
        let config = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard config["adult_allowed"] as? Bool == true else { return }
        started = true
        productID = config["product_id"] as? String ?? ""
        packIDs = Set(config["pack_ids"] as? [String] ?? [])
        expectedBundle = config["ios_bundle"] as? String ?? ""
        adUnit = config["ios_rewarded_unit"] as? String ?? ""
        #if (PF_IOS_SANDBOX || targetEnvironment(simulator)) && !PF_IOS_PRODUCTION
        testUnits = config["environment"] as? String == "official_test_ads"
            && config["live_traffic"] as? Bool == false && config["tracking"] as? Bool == false
            && adUnit == officialUnits["rewarded"]
        #endif
        let endpoint = config["api"] as? String ?? ""
        accountsEnabled = config["accounts"] as? Bool == true && config["apple_oauth"] as? Bool == true
            && config["tracking"] as? Bool == false && endpoint.hasPrefix("https://")
        #if PF_IOS_SANDBOX && !PF_IOS_PRODUCTION && !targetEnvironment(simulator)
        cloudSandbox = accountsEnabled && config["live_traffic"] as? Bool == false
            && config["environment"] as? String == "official_test_ads"
            && endpoint.range(of: "^https://punch-factory-sandbox[.][a-z0-9-]+[.]workers[.]dev/v1/$", options: .regularExpression) != nil
        let offline = config["accounts"] as? Bool == false && config["apple_oauth"] as? Bool == false && endpoint.isEmpty
        if config["ios_store"] as? String == "sandbox", offline || cloudSandbox {
            storeChannel = "sandbox"
        }
        #elseif PF_IOS_PRODUCTION && !PF_IOS_SANDBOX && !targetEnvironment(simulator)
        if let pinnedRoute, config["ios_store"] as? String == pinnedRoute, accountsEnabled,
           config["environment"] as? String == "distribution",
           config["live_traffic"] as? Bool == false,
           endpoint == (pinnedRoute=="sandbox" ? "https://punch-factory-sandbox.ilkerakbal2.workers.dev/v1/" : "https://punch-factory-production.ilkerakbal2.workers.dev/v1/"),
           config["review_api"] as? String == "https://punch-factory-sandbox.ilkerakbal2.workers.dev/v1/" {
            storeChannel = pinnedRoute
            cloudSandbox = pinnedRoute == "sandbox"
            testUnits = cloudSandbox
        }
        #endif
        #if targetEnvironment(simulator)
        automaticBlocked=false
        event("ownership","verified",["product":removeID,"owned":false,"environment":"catalog"])
        #endif
        if storeChannel != "catalog" {
            updates = Task { [weak self] in
                for await result in Transaction.updates { await self?.accept(result) }
            }
        }
        reconcile()
    }

    // Purpose 1 refusal vetoes even limited ads. It is never itself a grant.
    private var permitsRequest: Bool {
        guard ConsentInformation.shared.canRequestAds else { return false }
        let defaults = UserDefaults.standard
        let applies = defaults.integer(forKey: "IABTCF_gdprApplies")
        return applies == 0 || (applies == 1 && defaults.string(forKey: "IABTCF_PurposeConsents")?.first == "1")
    }
    private func updateConsent() {
        guard !adUnit.isEmpty, !units.isEmpty else { return }
        revision += 1
        let attempt = revision
        allowed = false
        let parameters = RequestParameters()

        MobileAds.shared.requestConfiguration.maxAdContentRating = .general
        MobileAds.shared.requestConfiguration.ageRestrictedTreatment = .unspecified
        MobileAds.shared.requestConfiguration.publisherPrivacyPersonalizationState = .disabled
        // No ATT request, no IDFA permission requirement, no tracking-for-reward gate.
        #if targetEnvironment(simulator)
        probe["consent", default:0] += 1
        #endif
        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { [weak self] error in
            Task { @MainActor in
                guard let self, self.revision == attempt else { return }
                if error == nil {
                    self.event("overlay", "open")
                    do { try await ConsentForm.loadAndPresentIfRequired(from: self.presenter) }
                    catch { self.event("overlay","closed"); if self.revision == attempt { self.consentResult(true) }; return }
                    self.event("overlay", "closed")
                }
                if self.revision == attempt { self.consentResult(error != nil) }
            }
        }
    }
    private func consentResult(_ failed: Bool) {
        allowed = !failed && !units.isEmpty && permitsRequest
        event("consent", failed ? "error" : "ready", ["can_request_ads": allowed,
            "privacy_required": ConsentInformation.shared.privacyOptionsRequirementStatus == .required])
        if !allowed { hideBanner(); interstitial = nil; rewarded = nil; return }
        if adsInitialized { event("ads","initialized"); return }
        if allowed && !adsInitialized && !adsStarting {
            adsStarting = true
            #if targetEnvironment(simulator)
            probe["adsStart", default:0] += 1
            #endif
            MobileAds.shared.start { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.adsStarting = false
                    self.adsInitialized = true
                    if self.allowed && self.permitsRequest { self.event("ads","initialized") }
                }
            }
        }
    }
    @objc func privacyOptions() {
        guard ConsentInformation.shared.privacyOptionsRequirementStatus == .required else { return }
        let attempt = revision
        Task {
            event("overlay", "open")
            let failed: Bool
            do { try await ConsentForm.presentPrivacyOptionsForm(from: presenter); failed = false }
            catch { failed = true }
            event("overlay", "closed")
            if revision == attempt { consentResult(failed) }
        }
    }
    // No catalog build (including a simulator with a StoreKit file) may order.
    private func verifiedApp() async -> AppTransaction? {
        guard storeChannel != "catalog", expectedBundle == "com.ilkerakbal.punchfactory",
              Bundle.main.bundleIdentifier == expectedBundle else { return nil }
        do {
            guard case .verified(let app) = try await AppTransaction.shared,
                  app.bundleID == expectedBundle else { return nil }
            // Only Apple's verified app can select the environment. Pin it
            // for this process, including restore and unsolicited updates.
            if let pinnedRoute, pinnedRoute != storeChannel {return nil}
            guard (storeChannel == "sandbox" && app.environment == .sandbox) ||
                  (storeChannel == "production" && app.environment == .production) else { return nil }
            return app
        } catch { return nil }
    }

    private func checkEnvironment() {
        environmentCheck += 1
        let generation = environmentCheck
        readyToBuy = false
        authorizedSKU = nil
        event("store_environment", "checking")
        Task {
            let app = await verifiedApp()
            guard generation == environmentCheck else { return }
            readyToBuy = app != nil
            if readyToBuy {routeVerified=true}
            event("store_environment", readyToBuy ? "verified" : "failed",
                  ["bundle": expectedBundle, "environment": storeChannel, "payments":AppStore.canMakePayments])
            if readyToBuy {await refreshOwnership()} else {ownership(false,verified:false)}
        }
    }

    @objc func reconcile() {
        if storeChannel != "catalog" {
            checkEnvironment()
            // Reconcile existing verified transactions independently of new-order
            // eligibility, consent, the current price service and product display.
            Task {
                for await result in Transaction.unfinished { await accept(result) }
                for await result in Transaction.all {
                    if case .verified(let transaction) = result,
                       transaction.productID == productID, transaction.productType == .nonConsumable {
                        await accept(result)
                    }
                }
                event("restore", "complete")
            }
        } else {
            // A mismatched device binary must fail closed, even on refresh.
            // Catalog clients ignore this event and still receive display prices.
            event("store_environment", "failed")
        }
        guard !querying else { return }
        querying = true
        Task {
            defer { querying = false }
            products.removeAll()
            guard !expectedBundle.isEmpty, Bundle.main.bundleIdentifier == expectedBundle,
                  packIDs.count == 6, !packIDs.contains(productID), !packIDs.contains(removeID), productID != removeID else {
                event("store", "verification_unavailable"); return
            }
            do {
                for item in try await Product.products(for: Array(packIDs) + [removeID]) {
                    if (packIDs.contains(item.id) && item.type == .consumable) || (item.id == removeID && item.type == .nonConsumable), item.price > 0,
                       !item.displayPrice.isEmpty { products[item.id] = item }
                }
                event("store", products.isEmpty ? "unavailable" : "ready",
                      ["prices": products.mapValues { $0.displayPrice }, "query": "returned"])
            } catch { event("store", "unavailable", ["query": "failed"]) }
        }
    }
    @objc func restore() {
        guard storeChannel != "catalog" else { event("restore", "unavailable"); return }
        Task {
            do { try await AppStore.sync(); reconcile() }
            catch { event("restore", "unavailable") }
        }
    }
    @objc func purchase(_ sku: String) {
        let context = ["product": sku]
        let permission = authorizedSKU
        authorizedSKU = nil
        guard permission == sku, readyToBuy, AppStore.canMakePayments, !ordering, pendingSKU == nil, !querying,
              transactions.isEmpty, let product = products[sku], product.id == sku,
              ((packIDs.contains(sku) && product.type == .consumable) ||
                (sku==removeID && !automaticBlocked && product.type == .nonConsumable)), product.price > 0,
              !product.displayPrice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            event("purchase", "unavailable", context); return
        }
        let generation = environmentCheck
        let owner = account
        ordering = true
        Task {
            defer { ordering = false }
            // Never rely on a cached UI decision across an await or a foreground change.
            let app = await verifiedApp()
            if sku==removeID {await refreshOwnership()}
            guard (sku != removeID || !automaticBlocked), AppStore.canMakePayments,
                  generation == environmentCheck, readyToBuy, !querying, UIApplication.shared.applicationState == .active,
                  owner == account, storeChannel != "sandbox" || owner == nil || cloudSandbox,
                  transactions.isEmpty, pendingSKU == nil else {
                event("purchase", "interrupted", context); return
            }
            guard app != nil else {
                readyToBuy = false
                event("store_environment", "failed")
                event("purchase", "verification_unavailable", context); return
            }
            do {
                let options: Set<Product.PurchaseOption> = owner.map { [.appAccountToken($0)] } ?? []
                switch try await product.purchase(options: options) {
                case .success(let result): await accept(result, requested: sku)
                case .pending:
                    pendingSKU = sku
                    event("purchase", "pending", context)
                case .userCancelled: event("purchase", "cancelled", context)
                @unknown default: event("purchase", "interrupted", context)
                }
            } catch is CancellationError { event("purchase", "interrupted", context) }
              catch { event("purchase", "failed", context) }
        }
    }

    private func accept(_ result: VerificationResult<Transaction>, requested: String = "") async {
        // An unrelated update must not dismiss another order's overlay.
        let context = ["product": requested]
        guard case .verified(let transaction) = result else {
            if !requested.isEmpty { event("purchase", "unverified", context) }
            return
        }
        let sku = transaction.productID
        let pack = packIDs.contains(sku) && transaction.productType == .consumable
        let legacy = sku == productID && transaction.productType == .nonConsumable
        let permanent = sku == removeID && transaction.productType == .nonConsumable && transaction.ownershipType == .purchased
        guard (pack || legacy || permanent), requested.isEmpty || ((pack || permanent) && requested == sku),
              transaction.appBundleID == expectedBundle, transaction.purchasedQuantity == 1,
              !pack || (transaction.revocationDate == nil && transaction.revocationReason == nil &&
                        transaction.ownershipType == .purchased),
              let app = await verifiedApp(), transaction.environment == app.environment,
              (transaction.appAccountToken == account || (permanent && requested.isEmpty)), storeChannel != "sandbox" || account == nil || cloudSandbox else {
            if !requested.isEmpty { event("purchase", "invalid_purchase", context) }
            return
        }
        if permanent {
            ownershipGeneration += 1
            if transaction.revocationDate != nil || transaction.revocationReason != nil {
                ownership(false,verified:true)
                await refreshOwnership()
            } else {
                ownership(true,verified:true)
            }
        }
        let id = String(transaction.id)
        if pendingSKU == sku { pendingSKU = nil }
        transactions[id] = transaction
        let receipt: [String: Any] = ["platform": "ios", "id": id, "product": sku,
            "account": transaction.appAccountToken?.uuidString.lowercased() ?? "",
            "bundle": transaction.appBundleID, "app_bundle": app.bundleID,
            "environment": storeChannel, "app_environment": storeChannel,
            "ownership": transaction.ownershipType == .purchased ? "purchased" : "shared",
            "proof": result.jwsRepresentation, "kind": pack ? "consumable" : (permanent ? "permanent" : "legacy"),
            "quantity": transaction.purchasedQuantity, "revoked": transaction.revocationDate != nil]
        event("receipt", "verified", ["receipt": receipt, "requested": requested])
    }
    @objc func finish(_ id: String) {
        guard let transaction = transactions.removeValue(forKey: id) else { return }
        Task { await transaction.finish(); event("finish", "complete") }
    }
    @objc func loadRewarded() {
        guard !loading, !showing, rewarded == nil else { return }
        guard allowed, adsInitialized, ConsentInformation.shared.canRequestAds else { event("ad", "unavailable"); return }
        loading = true
        Task {
            defer { loading = false }
            do {
                rewarded = try await RewardedAd.load(with: adUnit, request: adRequest())
                rewarded?.fullScreenContentDelegate = self
                event("ad", "ready")
            } catch { event("ad", "unavailable") }
        }
    }
    @objc func showRewarded(_ id: String) {
        guard allowed, !showing, let ad = rewarded, permitsRequest else {
            event("ad","unavailable",["id":id])
            return
        }
        operation = id; showing = true; rewarded = nil
        if !testUnits {
            let options = ServerSideVerificationOptions()
            options.customRewardText = id
            ad.serverSideVerificationOptions = options
        }
        ad.present(from: presenter) { [weak self] in
            Task { @MainActor [weak self] in self?.event("ad", "earned", ["id": id]) }
        }
    }
    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) { event("ad", "open", ["id": operation]) }
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { showing = false; event("ad", "closed", ["id": operation]) }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { showing = false; event("ad", "unavailable", ["id": operation]) }
    private func hideBanner() {
        banner?.delegate = nil
        banner?.removeFromSuperview()
        banner = nil
    }
    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        if bannerView === banner {
            hideBanner()
            event("banner","failed",["generation":bannerGeneration])
        }
    }
    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        if bannerView === banner {
            let scale = bannerView.window?.screen.scale ?? bannerView.contentScaleFactor
            let pixels = Int(ceil(bannerView.adSize.size.height * scale))
            guard allowed, permitsRequest, pixels > 0, pixels <= bannerLimit else {
                hideBanner()
                event("banner","failed",["generation":bannerGeneration])
                return
            }
            bannerView.isHidden = false
            event("banner","ready",["generation":bannerGeneration,"height_px":pixels])
        }
    }
    @objc func action(_ input: String) {
        guard let cmd = try? JSONSerialization.jsonObject(with: Data(input.utf8)) as? [String:Any],
              let kind = cmd["action"] as? String, let d = cmd["data"] as? [String:Any] else {return}
        #if targetEnvironment(simulator)
        if kind == "privacy_probe" {
            event("privacy_probe","snapshot",["calls":probe, "step":d["step"] as? String ?? ""])
            return
        }
        #endif
        if kind=="resolve_store" {resolveStore();return}
        guard started else { return }
        switch kind {
        case "resume_auth":
            if d["audience"] as? String=="adult" {restoreSession(cmd["epoch"] as? Int ?? -1)}
        case "cancel_automatic":cancelAutomatic()
        case "authorize_purchase":
            authorizedSKU = nil
            guard readyToBuy, !ordering, pendingSKU == nil,
                  d["audience"] as? String == "adult",
                  let guest = d["guest"] as? Bool, guest == (account == nil),
                  storeChannel != "sandbox" || guest || cloudSandbox,
                  let sku = d["product"] as? String, AppStore.canMakePayments, packIDs.contains(sku) || (sku==removeID && !automaticBlocked) else { return }
            authorizedSKU = sku
        case "auth":
            guard accountsEnabled, pinnedRoute == nil || routeVerified, d["audience"] as? String == "adult", storeChannel != "sandbox" || cloudSandbox else {
                event("auth","failed",["epoch":cmd["epoch"] as? Int ?? -1,"stage":"auth_config"])
                return
            }
            #if targetEnvironment(simulator)
            probe["authStart", default:0] += 1
            #endif
            authAttempt = UUID()
            epoch = cmd["epoch"] as? Int ?? -1
            authStage = "auth_config"
            googleRedirectRejected = false
            let attempt = authAttempt
            DispatchQueue.main.asyncAfter(deadline: .now() + 150) { [weak self] in
                guard let self, self.authAttempt == attempt else { return }
                let previous = self.authController
                self.authController = nil
                self.failAuth("timeout")
                previous?.cancel()
            }
            beginAuth(d)
        case "logout":
            detachListener()
            UserDefaults.standard.set(true,forKey:authScope+".signedOut")
            if let ownerKey { UserDefaults.standard.removeObject(forKey:ownerKey) }
            UserDefaults.standard.set(true,forKey:"PF.FirstUpgrade")
            authorizedSKU = nil
            authAttempt = UUID()
            epoch = -1
            authMode = ""
            revision += 1
            account = nil
            nonce = nil
            let previous = authController
            authController = nil
            previous?.cancel()
            if FirebaseApp.app() != nil { try? Auth.auth().signOut(); GIDSignIn.sharedInstance.signOut() }
        case "owner":
            guard accountsEnabled, pinnedRoute == nil || routeVerified, storeChannel != "sandbox" || cloudSandbox else { return }
            authorizedSKU = nil
            account = UUID(uuidString: d["id"] as? String ?? "")
            if let account,let ownerKey {
                UserDefaults.standard.set(account.uuidString.lowercased(),forKey:ownerKey)
                UserDefaults.standard.set(false,forKey:authScope+".signedOut")
                UserDefaults.standard.set(true,forKey:"PF.FirstUpgrade")
            }
        case "consent":
            guard let items = d as? [String:String], Bundle.main.bundleIdentifier == expectedBundle,
                  let app = Bundle.main.object(forInfoDictionaryKey:"GADApplicationIdentifier") as? String else {return}
            #if PF_IOS_SANDBOX || targetEnvironment(simulator)
            guard testUnits && items == officialUnits && items["app_id"]==app && items["rewarded"]==adUnit else {
                event("consent","error",["can_request_ads":false])
                return
            }
            #else
            if storeChannel=="sandbox" && cloudSandbox && testUnits && readyToBuy {
                guard items.count==3, let b=items["banner"],let i=items["interstitial"],let r=items["rewarded"],
                      SHA256.hash(data:Data((b+"|"+i+"|"+r).utf8)).map({String(format:"%02x",$0)}).joined()=="937494680857f3ab4b704d6d40227583600f6ef449d60966d82ca1c471e16e3b" else {return}
                adUnit=r
            } else {
                guard storeChannel=="production",readyToBuy,!testUnits,items["app_id"]==app,items["rewarded"]==adUnit else {return}
            }
            #endif
            units = items
            updateConsent()
        case "pause_ads":
            allowed=false; revision += 1; hideBanner(); interstitial=nil; rewarded=nil
        case "stop_ads":
            allowed = false; revision += 1; units.removeAll(); hideBanner(); interstitial = nil; rewarded = nil
        case "hide": hideBanner()
        case "cancel": revision += 1
        case "banner":
            hideBanner()
            bannerGeneration = d["generation"] as? Int ?? 0
            bannerLimit = d["max_px"] as? Int ?? 0
            guard !automaticBlocked, allowed, permitsRequest, adsInitialized, let root = presenter, let view = root.view,
                  let window = view.window, let unit = units["banner"] else {
                event("banner","failed",["generation":bannerGeneration])
                return
            }
            view.layoutIfNeeded()
            let frame = view.safeAreaLayoutGuide.layoutFrame
            guard frame.width > 0, frame.height > 0 else {
                event("banner","failed",["generation":bannerGeneration])
                return
            }
            let size = currentOrientationAnchoredAdaptiveBanner(width: floor(frame.width))
            guard size.size.height > 0, size.size.width <= frame.width, size.size.height < frame.height,
                  ceil(size.size.height * window.screen.scale) <= CGFloat(bannerLimit) else {
                event("banner","failed",["generation":bannerGeneration]);return
            }
            let banner = BannerView(adSize:size)
            banner.isHidden = true
            banner.translatesAutoresizingMaskIntoConstraints = false
            banner.adUnitID = unit; banner.rootViewController = root; banner.delegate = self
            view.addSubview(banner)
            NSLayoutConstraint.activate([banner.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.bottomAnchor),banner.centerXAnchor.constraint(equalTo:view.safeAreaLayoutGuide.centerXAnchor)])
            self.banner = banner
            banner.load(adRequest())
        case "prepare":
            let attempt = revision
            let serial=automaticGeneration
            guard !automaticBlocked, allowed, permitsRequest, adsInitialized, let unit = units["interstitial"] else { event("interstitial","failed"); return }
            Task {
                do {
                    let ad = try await InterstitialAd.load(with:unit,request:adRequest())
                    guard revision == attempt, serial==automaticGeneration, !automaticBlocked, allowed, permitsRequest else {return}
                    interstitial = ad
                    event("interstitial","ready")
                } catch { event("interstitial","failed") }
            }
        case "show":
            guard let id = d["id"] as? String, let slot = d["slot"] as? String else {return}
            guard allowed, !showing, permitsRequest, adsInitialized, (d["trial"] as? Bool) == testUnits,
                  !testUnits || (slot == "interstitial" || storeChannel == "sandbox" && readyToBuy) else {
                event("ad","unavailable",["id":id])
                return
            }
            operation = id
            if slot=="interstitial" {
                guard !automaticBlocked, UIApplication.shared.applicationState == .active, let ad=interstitial else { event("ad","unavailable",["id":id]);return }
                interstitial=nil;showing=true;ad.fullScreenContentDelegate=self
                ad.present(from:presenter)
            } else {
                let current=revision
                Task {
                    do {
                        let ad = try await RewardedAd.load(with:units[slot] ?? adUnit,request:adRequest())
                        guard current==revision, allowed, permitsRequest, UIApplication.shared.applicationState == .active else { event("ad","unavailable",["id":id]);return }
                        rewarded=ad;ad.fullScreenContentDelegate=self
                        showRewarded(id)
                    } catch { event("ad","unavailable",["id":id]) }
                }
            }
        default: break
        }
    }

    private func beginAuth(_ d:[String:Any]) {
        guard let provider=d["provider"] as? String, let mode=d["operation"] as? String,
              ["login","link","reauth","delete"].contains(mode),
              let file=Bundle.main.path(forResource:"GoogleService-Info",ofType:"plist"),
              let options=FirebaseOptions(contentsOfFile:file),options.projectID=="punch-factory",
              options.bundleID==Bundle.main.bundleIdentifier,let root=presenter else { failAuth();return }
        if FirebaseApp.app()==nil { FirebaseApp.configure(options:options) }
        authMode=mode
        if provider=="apple" {
            authStage="apple_provider"
            var bytes=[UInt8](repeating:0,count:32)
            guard SecRandomCopyBytes(kSecRandomDefault,32,&bytes)==errSecSuccess else { failAuth();return }
            let random=Data(bytes).base64EncodedString()
            nonce=random
            let req=ASAuthorizationAppleIDProvider().createRequest()
            req.nonce=SHA256.hash(data:Data(random.utf8)).map { String(format:"%02x",$0) }.joined()
            let controller=ASAuthorizationController(authorizationRequests:[req])
            controller.delegate=self;controller.presentationContextProvider=self
            authController=controller
            controller.performRequests()
        } else if let id=options.clientID {
            authStage="google_return"
            let scheme = id.split(separator: ".").reversed().joined(separator: ".")
            guard Bundle.main.object(forInfoDictionaryKey:"PFGoogleRedirectScheme") as? String == scheme,
                  let types = Bundle.main.object(forInfoDictionaryKey:"CFBundleURLTypes") as? [[String:Any]],
                  types.contains(where: { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true })
            else { failAuth(); return }
            authStage="google_provider"
            GIDSignIn.sharedInstance.configuration=GIDConfiguration(clientID:id)
            if observer==nil {
                observer=NotificationCenter.default.addObserver(forName:Notification.Name("PFGoogleCallback"),object:nil,queue:.main) { [weak self] note in
                    guard let url=note.object as? URL else {return}
                    Task { @MainActor [weak self] in
                        guard let self, self.authStage == "google_provider" else { return }
                        self.googleRedirectRejected = !GIDSignIn.sharedInstance.handle(url)
                    }
                }
            }
            let attempt = authAttempt
            Task {
                do {
                    let res=try await GIDSignIn.sharedInstance.signIn(withPresenting:root)
                    guard attempt == authAttempt else { return }
                    authStage="google_return"
                    guard let token=res.user.idToken?.tokenString else {failAuth();return}
                    await finishAuth(GoogleAuthProvider.credential(withIDToken:token,accessToken:res.user.accessToken.tokenString),code:"",attempt:attempt)
                } catch {
                    if attempt == authAttempt {
                        if googleRedirectRejected { authStage="google_return" }
                        failAuth((error as NSError).code == -5 ? "cancelled" : "rejected")
                    }
                }
            }
        } else {failAuth()}
    }
    func presentationAnchor(for controller:ASAuthorizationController)->ASPresentationAnchor {
        presenter?.view.window ?? UIWindow()
    }
    func authorizationController(controller:ASAuthorizationController,didCompleteWithError error:Error){
        guard controller === authController else { return }
        authController=nil
        failAuth((error as? ASAuthorizationError)?.code == .canceled ? "cancelled" : "rejected")
    }
    func authorizationController(controller:ASAuthorizationController,didCompleteWithAuthorization auth:ASAuthorization){
        guard controller === authController else { return }
        authController=nil
        let attempt=authAttempt
        authStage="apple_credential"
        guard let cred=auth.credential as? ASAuthorizationAppleIDCredential,let bytes=cred.identityToken,
              let idToken=String(data:bytes,encoding:.utf8),let secret=nonce else {failAuth();return}
        nonce=nil
        let code=String(data:cred.authorizationCode ?? Data(),encoding:.utf8) ?? ""
        if authMode == "delete" && code.isEmpty { failAuth(); return }
        Task {await finishAuth(OAuthProvider.appleCredential(withIDToken:idToken,rawNonce:secret,fullName:nil),
                               code:authMode == "delete" ? code : "",attempt:attempt)}
    }
    private func failAuth(_ reason:String = "rejected"){
        nonce=nil
        authAttempt=UUID()
        event("auth","failed",["epoch":epoch,"stage":authStage,"reason":reason])
        authStage=""
    }
    private func finishAuth(_ credential:AuthCredential,code:String,attempt:UUID) async {
        guard authAttempt == attempt else { return }
        authStage="firebase_auth"
        let oldUID = Auth.auth().currentUser?.uid
        let currentMode = authMode
        do {
            let result:AuthDataResult
            if authMode=="login" { result=try await Auth.auth().signIn(with:credential) }
            else if let user=Auth.auth().currentUser {
                if authMode=="link" { result=try await user.link(with:credential) }
                else {result=try await user.reauthenticate(with:credential)}
            } else { failAuth();return }
            guard authAttempt == attempt else { return }
            authStage="owner"
            guard currentMode == "login" || result.user.uid == oldUID else {failAuth();return}
            authStage="firebase_refresh"
            let token=try await result.user.getIDToken(forcingRefresh:true)
            guard authAttempt == attempt else { return }
            guard Auth.auth().currentUser?.uid == result.user.uid, !token.isEmpty else {failAuth();return}
            authAttempt=UUID()
            authStage=""
            event("auth","ok",["token":token,"code":code,"epoch":epoch])
        } catch { if authAttempt == attempt {failAuth()} }
    }
    @objc func shutdown() {
        detachListener();hideBanner();updates?.cancel();updates=nil;callback=nil
        if let observer {NotificationCenter.default.removeObserver(observer)}
    }
}
