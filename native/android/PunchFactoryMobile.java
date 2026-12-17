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

/** Real SDK boundary. GDScript authorizes settlement only after verified durable delivery. */
public final class PunchFactoryMobile extends GodotPlugin implements PurchasesUpdatedListener {
    private String PRODUCT="";
    private BillingClient billing;
    private final Set<String> packs=new LinkedHashSet<>();
    private final Map<String,ProductDetails> offers=new HashMap<>();
    private final Set<String> settling=new HashSet<>();
    private String requested="";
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
            JSONArray ids=c.getJSONArray("pack_ids");
            for(int i=0;i<ids.length();i++) packs.add(ids.getString(i));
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
        if(billing==null || packs.size()!=6 || packs.contains(PRODUCT)) { event("store","unavailable"); return; }
        List<QueryProductDetailsParams.Product> query=new ArrayList<>();
        for(String id:packs) query.add(QueryProductDetailsParams.Product.newBuilder()
            .setProductId(id).setProductType(BillingClient.ProductType.INAPP).build());
        billing.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(query).build(),(result,details)->ui(()-> {
            offers.clear();
            Map<String,String> prices=new HashMap<>();
            if(result.getResponseCode()==BillingClient.BillingResponseCode.OK) {
                for(ProductDetails d:details.getProductDetailsList()) {
                    if(!packs.contains(d.getProductId()) || !BillingClient.ProductType.INAPP.equals(d.getProductType())) continue;
                    List<ProductDetails.OneTimePurchaseOfferDetails> list=d.getOneTimePurchaseOfferDetailsList();
                    if(list==null || list.isEmpty() || list.get(0).getPriceAmountMicros()<=0 || list.get(0).getFormattedPrice().isEmpty()) continue;
                    offers.put(d.getProductId(),d);
                    prices.put(d.getProductId(),list.get(0).getFormattedPrice());
                }
            }
            event("store",offers.isEmpty()?"unavailable":publicKey.isEmpty()?"verification_unavailable":"ready",
                "prices",new JSONObject(prices),"code",result.getResponseCode());
        }));
        billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build(),(r,purchases)->ui(()-> {
            if(r.getResponseCode()!=BillingClient.BillingResponseCode.OK) { event("restore","unavailable","code",r.getResponseCode()); return; }
            JSONArray waiting=new JSONArray();
            for(Purchase owned:purchases) {
                if(owned.getPurchaseState()==Purchase.PurchaseState.PENDING && owned.getProducts().size()==1)
                    waiting.put(owned.getProducts().get(0));
                accept(owned,"");
            }
            event("restore",purchases.isEmpty()?"no_current_purchases":"complete","pending",waiting);
        }));
    }); }
    @UsedByGodot public void restore() { reconcile(); }
    @UsedByGodot public void purchase(String sku) { ui(()-> {
        ProductDetails product=offers.get(sku);
        if(billing==null || !billing.isReady() || product==null || publicKey.isEmpty() || !requested.isEmpty()) {
            event("purchase","unavailable","product",sku); return;
        }
        ProductDetails.OneTimePurchaseOfferDetails offer=product.getOneTimePurchaseOfferDetailsList().get(0);
        BillingFlowParams.ProductDetailsParams p=BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(product).setOfferToken(offer.getOfferToken()).build();
        requested=sku;
        BillingResult r=billing.launchBillingFlow(getActivity(),BillingFlowParams.newBuilder().setProductDetailsParamsList(Collections.singletonList(p)).build());
        if(r.getResponseCode()!=BillingClient.BillingResponseCode.OK) {
            requested="";
            event("purchase","failed","product",sku,"code",r.getResponseCode());
            if(r.getResponseCode()==BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED) reconcile();
        }
    }); }
    @Override public void onPurchasesUpdated(@NonNull BillingResult r,List<Purchase> purchases) {
        ui(()-> {
            String sku=requested; requested="";
            int code=r.getResponseCode();
            if(code==BillingClient.BillingResponseCode.OK && purchases!=null && !purchases.isEmpty()) {
                for(Purchase p:purchases) accept(p,sku);
            } else event("purchase",code==BillingClient.BillingResponseCode.USER_CANCELED?"cancelled":
                code==BillingClient.BillingResponseCode.SERVICE_DISCONNECTED?"interrupted":"failed","product",sku,"code",code);
        });
    }
    private void accept(Purchase p,String expected) {
        String sku=p.getProducts().size()==1?p.getProducts().get(0):"";
        boolean pack=packs.contains(sku);
        if((!pack && !PRODUCT.equals(sku)) || (!expected.isEmpty() && !sku.equals(expected)) ||
            !getActivity().getPackageName().equals(p.getPackageName()) || p.getQuantity()!=1) {
            event("purchase","invalid_purchase","product",expected); return;
        }
        if(p.getPurchaseState()==Purchase.PurchaseState.PENDING) { event("purchase","pending","product",sku); return; }
        if(p.getPurchaseState()!=Purchase.PurchaseState.PURCHASED) { event("purchase","interrupted","product",sku); return; }
        try {
            if(publicKey.isEmpty()) { event("purchase","verification_unavailable","product",sku); return; }
            PublicKey key=KeyFactory.getInstance("RSA").generatePublic(new X509EncodedKeySpec(Base64.decode(publicKey,Base64.DEFAULT)));
            Signature check=Signature.getInstance("SHA1withRSA"); check.initVerify(key);
            check.update(p.getOriginalJson().getBytes(StandardCharsets.UTF_8));
            if(!check.verify(Base64.decode(p.getSignature(),Base64.DEFAULT)) || p.getPurchaseToken().isEmpty()) {
                event("purchase","unverified","product",sku); return;
            }
            verified.put(p.getPurchaseToken(),p);
            JSONObject proof=new JSONObject().put("data",p.getOriginalJson()).put("signature",p.getSignature());
            JSONObject receipt=new JSONObject().put("platform","android").put("id",p.getPurchaseToken()).put("product",sku)
                .put("kind",pack?"consumable":"legacy").put("quantity",1)
                .put("bundle",p.getPackageName()).put("proof",proof.toString()).put("revoked",false);
            event("receipt","verified","receipt",receipt,"requested",expected);
        } catch(Exception e) { event("purchase","unverified","product",sku); }
    }
    private void settled(String id,BillingResult result) {
        ui(()-> {
            settling.remove(id);
            boolean success=result.getResponseCode()==BillingClient.BillingResponseCode.OK;
            if(success) verified.remove(id);
            event("finish",success?"complete":"retry","code",result.getResponseCode());
        });
    }
    @UsedByGodot public void finish(String id) { ui(()-> {
        Purchase p=verified.get(id);
        if(p==null || billing==null || !settling.add(id)) return;
        if(packs.contains(p.getProducts().get(0))) {
            billing.consumeAsync(ConsumeParams.newBuilder().setPurchaseToken(id).build(),(r,token)->settled(id,r));
        } else if(!p.isAcknowledged()) {
            billing.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(id).build(),r->settled(id,r));
        } else {
            verified.remove(id); settling.remove(id); event("finish","complete");
        }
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
