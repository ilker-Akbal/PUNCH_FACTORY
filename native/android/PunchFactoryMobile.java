package com.ilkerakbal.punchfactory.mobile;

import android.app.Activity;
import android.util.Base64;
import androidx.annotation.NonNull;
import com.android.billingclient.api.*;
import com.google.android.gms.ads.*;
import com.google.android.gms.ads.rewarded.*;
import com.google.android.ump.*;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.spec.X509EncodedKeySpec;
import java.util.*;

/** Real SDK boundary. No fake grants, auto-finish, consumables, or ad timers. */
public final class PunchFactoryMobile extends GodotPlugin implements PurchasesUpdatedListener {
    private String PRODUCT="";
    private BillingClient billing;
    private ProductDetails product;
    private final Map<String,Purchase> verified=new HashMap<>();
    private String publicKey="", adUnit="";
    private ConsentInformation consent;
    private RewardedAd rewarded;
    private boolean started=false, adsInitialized=false, adLoading=false, adShowing=false;
    public PunchFactoryMobile(Godot godot) { super(godot); }
    @NonNull @Override public String getPluginName() { return "PunchFactoryMobile"; }
    @NonNull @Override public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("mobile_event",String.class));
    }
    private void event(String kind,String status,Object... pairs) {
        try {
            JSONObject out=new JSONObject().put("kind",kind).put("status",status);
            for(int i=0;i<pairs.length;i+=2) out.put((String)pairs[i],pairs[i+1]);
            emitSignal("mobile_event",out.toString());
        } catch(JSONException e) { throw new IllegalStateException(e); }
    }
    private void ui(Runnable r) { Activity a=getActivity(); if(a!=null) a.runOnUiThread(r); }
    @UsedByGodot public void start(String configuration) { ui(()-> {
        if(started) return; started=true;
        try {
            JSONObject c=new JSONObject(configuration);
            PRODUCT=c.getString("product_id");
            publicKey=c.optString("play_public_key"); adUnit=c.optString("rewarded_unit");
            billing=BillingClient.newBuilder(getActivity()).setListener(this)
                .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                .enableAutoServiceReconnection().build();
            billing.startConnection(new BillingClientStateListener() {
                public void onBillingSetupFinished(@NonNull BillingResult r) {
                    if(r.getResponseCode()==BillingClient.BillingResponseCode.OK) reconcile();
                    else event("store","unavailable","code",r.getResponseCode());
                }
                public void onBillingServiceDisconnected() { event("store","unavailable"); }
            });
            if(!adUnit.isEmpty()) {
                MobileAds.setRequestConfiguration(new RequestConfiguration.Builder()
                    .setMaxAdContentRating(RequestConfiguration.MAX_AD_CONTENT_RATING_G)
                    .setTagForChildDirectedTreatment(c.optInt("child_directed",-1))
                    .setTagForUnderAgeOfConsent(c.optInt("under_age",-1)).build());
                consent=UserMessagingPlatform.getConsentInformation(getActivity());
                ConsentRequestParameters params=new ConsentRequestParameters.Builder()
                    .setTagForUnderAgeOfConsent(c.optInt("under_age",-1)==1).build();
                consent.requestConsentInfoUpdate(getActivity(),params,()-> {
                    event("overlay","open");
                    UserMessagingPlatform.loadAndShowConsentFormIfRequired(getActivity(),error-> {
                        event("overlay","closed"); consentResult(error);
                    });
                },this::consentResult);
            }
        } catch(Exception e) { event("services","unavailable"); }
    }); }
    private void consentResult(FormError error) {
        boolean allowed=consent!=null && consent.canRequestAds();
        event("consent",error==null?"ready":"error","can_request_ads",allowed,
            "privacy_required",consent!=null && consent.getPrivacyOptionsRequirementStatus()==ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED);
        if(allowed && !adsInitialized) {
            adsInitialized=true;
            MobileAds.initialize(getActivity(),status->event("ads","initialized"));
        }
    }
    @UsedByGodot public void privacy_options() { ui(()-> {
        if(consent==null || consent.getPrivacyOptionsRequirementStatus()!=ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED) {
            event("consent","not_required"); return;
        }
        event("overlay","open");
        UserMessagingPlatform.showPrivacyOptionsForm(getActivity(),error->{ event("overlay","closed"); consentResult(error); });
    }); }
    @UsedByGodot public void reconcile() { ui(()-> {
        if(billing==null || !billing.isReady()) { event("store","unavailable"); return; }
        QueryProductDetailsParams.Product p=QueryProductDetailsParams.Product.newBuilder().setProductId(PRODUCT).setProductType(BillingClient.ProductType.INAPP).build();
        billing.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(Collections.singletonList(p)).build(),(result,details)-> {
            product=null;
            if(result.getResponseCode()==BillingClient.BillingResponseCode.OK) {
                for(ProductDetails d:details.getProductDetailsList()) if(PRODUCT.equals(d.getProductId())) product=d;
            }
            if(product==null || product.getOneTimePurchaseOfferDetailsList()==null || product.getOneTimePurchaseOfferDetailsList().isEmpty()) {
                event("store","unavailable","code",result.getResponseCode()); return;
            }
            event("store",publicKey.isEmpty()?"verification_unavailable":"ready",
                "price",product.getOneTimePurchaseOfferDetailsList().get(0).getFormattedPrice());
        });
        billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build(),(r,purchases)-> {
            if(r.getResponseCode()!=BillingClient.BillingResponseCode.OK) { event("restore","unavailable","code",r.getResponseCode()); return; }
            for(Purchase owned:purchases) accept(owned);
            // Empty inventory is not a signed refund or permission to erase cached rights.
            event("restore",purchases.isEmpty()?"no_current_purchases":"complete");
        });
    }); }
    @UsedByGodot public void restore() { reconcile(); }
    @UsedByGodot public void purchase() { ui(()-> {
        if(billing==null || !billing.isReady() || product==null || publicKey.isEmpty()) { event("purchase","unavailable"); return; }
        ProductDetails.OneTimePurchaseOfferDetails offer=product.getOneTimePurchaseOfferDetailsList().get(0);
        BillingFlowParams.ProductDetailsParams p=BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(product).setOfferToken(offer.getOfferToken()).build();
        BillingResult r=billing.launchBillingFlow(getActivity(),BillingFlowParams.newBuilder().setProductDetailsParamsList(Collections.singletonList(p)).build());
        if(r.getResponseCode()!=BillingClient.BillingResponseCode.OK) event("purchase","unavailable","code",r.getResponseCode());
    }); }
    @Override public void onPurchasesUpdated(@NonNull BillingResult r,List<Purchase> purchases) {
        if(r.getResponseCode()==BillingClient.BillingResponseCode.OK && purchases!=null) { for(Purchase p:purchases) accept(p); }
        else event("purchase",r.getResponseCode()==BillingClient.BillingResponseCode.USER_CANCELED?"cancelled":"unavailable","code",r.getResponseCode());
    }
    private void accept(Purchase p) {
        if(!p.getProducts().contains(PRODUCT)) return;
        if(p.getPurchaseState()==Purchase.PurchaseState.PENDING) { event("purchase","pending"); return; }
        if(p.getPurchaseState()!=Purchase.PurchaseState.PURCHASED) return;
        try {
            if(publicKey.isEmpty()) { event("purchase","verification_unavailable"); return; }
            PublicKey key=KeyFactory.getInstance("RSA").generatePublic(new X509EncodedKeySpec(Base64.decode(publicKey,Base64.DEFAULT)));
            Signature check=Signature.getInstance("SHA1withRSA"); check.initVerify(key);
            check.update(p.getOriginalJson().getBytes(StandardCharsets.UTF_8));
            if(!check.verify(Base64.decode(p.getSignature(),Base64.DEFAULT)) || !getActivity().getPackageName().equals(p.getPackageName()) || p.getQuantity()!=1 || p.getProducts().size()!=1 || p.getPurchaseToken().isEmpty()) {
                event("purchase","invalid_purchase"); return;
            }
            verified.put(p.getPurchaseToken(),p);
            JSONObject proof=new JSONObject().put("data",p.getOriginalJson()).put("signature",p.getSignature());
            JSONObject receipt=new JSONObject().put("platform","android").put("id",p.getPurchaseToken()).put("product",PRODUCT)
                .put("bundle",p.getPackageName()).put("proof",proof.toString()).put("revoked",false);
            event("receipt","verified","receipt",receipt);
        } catch(Exception e) { event("purchase","invalid_purchase"); }
    }
    @UsedByGodot public void finish(String id) { ui(()-> {
        Purchase p=verified.get(id); if(p==null || billing==null) return;
        if(p.isAcknowledged()) { event("finish","complete"); return; }
        billing.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(id).build(),r->
            event("finish",r.getResponseCode()==BillingClient.BillingResponseCode.OK?"complete":"retry","code",r.getResponseCode()));
    }); }
    @UsedByGodot public void load_rewarded() { ui(()-> {
        if(adLoading || adShowing || rewarded!=null) return;
        if(!adsInitialized || consent==null || !consent.canRequestAds()) { event("ad","unavailable"); return; }
        adLoading=true;
        RewardedAd.load(getActivity(),adUnit,new AdRequest.Builder().build(),new RewardedAdLoadCallback() {
            @Override public void onAdLoaded(@NonNull RewardedAd ad) { adLoading=false;rewarded=ad;event("ad","ready"); }
            @Override public void onAdFailedToLoad(@NonNull LoadAdError error) { adLoading=false;rewarded=null;event("ad","unavailable","code",error.getCode()); }
        });
    }); }
    @UsedByGodot public void show_rewarded(String operation) { ui(()-> {
        if(adShowing || rewarded==null || consent==null || !consent.canRequestAds()) { event("ad","unavailable"); return; }
        RewardedAd ad=rewarded; rewarded=null;adShowing=true;
        ad.setFullScreenContentCallback(new FullScreenContentCallback() {
            @Override public void onAdShowedFullScreenContent() { event("ad","open","id",operation); }
            @Override public void onAdDismissedFullScreenContent() { adShowing=false;event("ad","closed","id",operation); }
            @Override public void onAdFailedToShowFullScreenContent(@NonNull AdError e) { adShowing=false;event("ad","unavailable","id",operation,"code",e.getCode()); }
        });
        ad.show(getActivity(),reward->event("ad","earned","id",operation));
    }); }
}
