package com.ilkerakbal.punchfactory.mobile;

import android.app.Activity;
import android.util.Base64;
import androidx.annotation.NonNull;
import com.android.billingclient.api.*;
import com.google.android.gms.ads.*;
import com.google.android.gms.ads.rewarded.*;
import com.google.android.gms.ads.interstitial.*;
import com.google.ads.mediation.admob.AdMobAdapter;
import android.os.Bundle;
import android.view.*;
import android.widget.FrameLayout;
import com.google.firebase.auth.*;
import com.google.firebase.FirebaseApp;
import androidx.credentials.*;
import androidx.credentials.exceptions.GetCredentialException;
import com.google.android.libraries.identity.googleid.*;
import com.google.android.gms.tasks.Task;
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
    private static final String REMOVE="com.ilkerakbal.punchfactory.remove_ads";
    private boolean removeOwned=false, rightsReady=false;
    private int rightsGeneration=0;
    private void ownership(boolean owned, boolean known) {
        if(owned || known) removeOwned=owned;
        rightsReady=known;
        if(!rightsReady || removeOwned) { hide(); transition=null; }
        event("ownership",known?"verified":"unknown","owned",removeOwned,"product",REMOVE);
    }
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
    private boolean accountsEnabled;
    @UsedByGodot public void start(String configuration) { ui(()-> {
        if(started) return;
        try {
            JSONObject c=new JSONObject(configuration);
            if(!c.optBoolean("adult_allowed",false))return;
            started=true;
            accountsEnabled=c.optBoolean("accounts",false) && !c.optBoolean("tracking",true) && c.optString("api").startsWith("https://");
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
        } catch(Exception e) { event("services","unavailable"); }
    }); }

    private JSONObject slots;
    private AdView banner;
    private InterstitialAd transition;
    private FirebaseAuth auth;
    private boolean allowed=false;
    private int revision=0;
    private String account="";
    private AdRequest request(){
        Bundle extras=new Bundle();extras.putString("npa","1");
        return new AdRequest.Builder().addNetworkExtrasBundle(AdMobAdapter.class,extras).build();
    }
    private void hide(){
        if(banner!=null){
            if(banner.getParent() instanceof ViewGroup) ((ViewGroup)banner.getParent()).removeView(banner);
            banner.destroy();banner=null;
        }
    }
    // Additional veto only. A purpose bit can never authorize a request.
    private boolean permitsRequest(){
        if(consent==null || !consent.canRequestAds())return false;
        Activity activity=getActivity();
        if(activity==null)return false;
        android.content.SharedPreferences state=android.preference.PreferenceManager.getDefaultSharedPreferences(activity);
        try{
            int applies=state.getInt("IABTCF_gdprApplies",0);
            return applies==0 || (applies==1 && state.getString("IABTCF_PurposeConsents","").startsWith("1"));
        }catch(ClassCastException invalid){return false;}
    }
    private boolean enabled(){
        return allowed && adsInitialized && permitsRequest();
    }
    private void consentResult(FormError error) {
        allowed=error==null && permitsRequest() && slots!=null;
        String state=allowed?"ready":error==null?"denied":"error_"+error.getErrorCode();
        event("consent",state,"can_request_ads",allowed,
            "privacy_required",consent!=null && consent.getPrivacyOptionsRequirementStatus()==ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED);
        if(!allowed){hide();transition=null;return;}
        if(adsInitialized){event("ads","initialized");return;}
        MobileAds.initialize(getActivity(),status->{
            if(allowed){adsInitialized=true;event("ads","initialized");}
        });
    }
    private void consentStart(JSONObject data)throws Exception{
        Activity a=getActivity();
        String appId=a.getPackageManager().getApplicationInfo(a.getPackageName(),128).metaData.getString("com.google.android.gms.ads.APPLICATION_ID");
        if(!data.getString("app_id").equals(appId)){event("consent","invalid_config");return;}
        if(!a.getPackageName().equals("com.ilkerakbal.punchfactory") && !a.getPackageName().equals("com.ilkerakbal.punchfactory.lab52"))return;
        if(a.getPackageName().endsWith(".lab52") && !appId.equals("ca-app-pub-3940256099942544~3347511713"))return;
        String prefix=appId.split("~")[0]+"/";
        for(String key:Arrays.asList("banner","interstitial","rewarded"))
            if(!data.getString(key).startsWith(prefix))return;
        slots=data;
        int attempt=++revision;
        allowed=false;
        MobileAds.setRequestConfiguration(new RequestConfiguration.Builder()
            .setMaxAdContentRating(RequestConfiguration.MAX_AD_CONTENT_RATING_G)
            .setAgeRestrictedTreatment(AgeRestrictedTreatment.UNSPECIFIED)
            .setPublisherPrivacyPersonalizationState(RequestConfiguration.PublisherPrivacyPersonalizationState.DISABLED)
            .build());
        consent=UserMessagingPlatform.getConsentInformation(a);
        ConsentRequestParameters params=new ConsentRequestParameters.Builder().build();
        event("consent","requested");
        consent.requestConsentInfoUpdate(a,params,()->{
            if(slots!=null && attempt==revision){
                event("overlay","open");
                UserMessagingPlatform.loadAndShowConsentFormIfRequired(a,error->{
                    event("overlay","closed");if(attempt==revision)consentResult(error);
                });
            }
        },error->{if(attempt==revision)consentResult(error);});
    }
    private void placeBanner(JSONObject data){
        hide();
        Activity a=getActivity();
        int seq=data.optInt("generation");
        ViewGroup root=a.findViewById(android.R.id.content);
        int bottom=0,side=0;
        if(root.getRootWindowInsets()!=null){
            bottom=root.getRootWindowInsets().getStableInsetBottom();
            side=Math.max(root.getRootWindowInsets().getStableInsetLeft(),root.getRootWindowInsets().getStableInsetRight());
        }
        int width=(int)((root.getWidth()-2*side)/a.getResources().getDisplayMetrics().density);
        AdSize size=AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(a,width);
        if(width<320 || size.getHeightInPixels(a)+bottom>data.optInt("max_px")){
            event("banner","failed","generation",seq);return;
        }
        final AdView v=new AdView(a);banner=v;
        v.setAdUnitId(slots.optString("banner"));v.setAdSize(size);
        FrameLayout.LayoutParams lp=new FrameLayout.LayoutParams(size.getWidthInPixels(a),size.getHeightInPixels(a),Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL);
        lp.bottomMargin=bottom;
        v.setVisibility(View.INVISIBLE);
        v.setAdListener(new AdListener(){
            @Override public void onAdLoaded(){
                if(v==banner && enabled()){v.setVisibility(View.VISIBLE);event("banner","ready","generation",seq);}
            }
            @Override public void onAdFailedToLoad(LoadAdError e){
                if(v==banner){hide();event("banner","failed","generation",seq,"code",e.getCode());}
            }
        });
        a.addContentView(v,lp);v.loadAd(request());
    }
    private void show(JSONObject data){
        String ticket=data.optString("id"),slot=data.optString("slot");
        if(!enabled() || adShowing || !ticket.matches("[A-Za-z0-9_-]{22,96}")){event("ad","unavailable","id",ticket);return;}
        hide();adShowing=true;
        FullScreenContentCallback cb=new FullScreenContentCallback(){
            @Override public void onAdShowedFullScreenContent(){event("ad","open","id",ticket);}
            @Override public void onAdDismissedFullScreenContent(){adShowing=false;event("ad","closed","id",ticket);}
            @Override public void onAdFailedToShowFullScreenContent(AdError e){adShowing=false;event("ad","unavailable","id",ticket);}
        };
        if(slot.equals("interstitial")){
            if(!rightsReady || removeOwned || transition==null){adShowing=false;event("ad","unavailable","id",ticket);return;}
            InterstitialAd ad=transition;transition=null;
            ad.setFullScreenContentCallback(cb);ad.show(getActivity());return;
        }
        int epoch=revision;
        String unit=slots.optString(slot,slots.optString("rewarded"));
        RewardedAd.load(getActivity(),unit,request(),new RewardedAdLoadCallback(){
            @Override public void onAdLoaded(RewardedAd ad){
                if(!enabled() || revision!=epoch || !getActivity().hasWindowFocus()){
                    adShowing=false; event("ad","unavailable","id",ticket);return;
                }
                ad.setServerSideVerificationOptions(new ServerSideVerificationOptions.Builder().setCustomData(ticket).build());
                ad.setFullScreenContentCallback(cb);
                ad.show(getActivity(),ignored->event("ad","earned","id",ticket));
            }
            @Override public void onAdFailedToLoad(LoadAdError e){adShowing=false;event("ad","unavailable","id",ticket);}
        });
    }

    @UsedByGodot public void action(String text){ui(()->{
        try{
            JSONObject cmd=new JSONObject(text),d=cmd.getJSONObject("data");
            switch(cmd.getString("action")){
                case "auth":if(started && accountsEnabled && "adult".equals(d.optString("audience")))authenticate(d,cmd.getInt("epoch"));break;
                case "logout":account="";if(auth!=null)auth.signOut();break;
                case "owner":account=d.optString("id");break;
                case "consent":if(started)consentStart(d);break;
                case "pause_ads":revision++;allowed=false;transition=null;hide();break;
                case "stop_ads":revision++;allowed=false;transition=null;slots=null;hide();break;
                case "cancel_automatic":transition=null;hide();break;
                case "hide":hide();break;
                case "cancel":revision++;break;
                case "banner":if(enabled() && rightsReady && !removeOwned)placeBanner(d);break;
                case "prepare":
                    if(!enabled())return;
                    int attempt=revision;
                    InterstitialAd.load(getActivity(),slots.getString("interstitial"),request(),new InterstitialAdLoadCallback(){
                        @Override public void onAdLoaded(InterstitialAd ad){if(attempt==revision && enabled() && rightsReady && !removeOwned){transition=ad;event("interstitial","ready");}}
                        @Override public void onAdFailedToLoad(LoadAdError e){event("interstitial","failed","code",e.getCode());}
                    });
                    break;
                case "show":show(d);break;
            }
        }catch(Exception e){event("services","unavailable");}
    }); }
    private void sendAuth(FirebaseUser who,int epoch){
        if(who==null){event("auth","failed","epoch",epoch);return;}
        who.getIdToken(true).addOnCompleteListener(t->{
            if(t.isSuccessful())event("auth","ok","epoch",epoch,"token",t.getResult().getToken());
            else event("auth","failed","epoch",epoch);
        });
    }
    private void authenticate(JSONObject d,int epoch){
        Activity a=getActivity();
        try {
            if(!"com.ilkerakbal.punchfactory".equals(a.getPackageName()))throw new IllegalStateException();
            if(auth==null){
                FirebaseApp fa=FirebaseApp.initializeApp(a);
                if(fa==null || !"punch-factory".equals(fa.getOptions().getProjectId()))throw new IllegalStateException();
                auth=FirebaseAuth.getInstance(fa);
            }
            String op=d.getString("operation");
            FirebaseUser who=auth.getCurrentUser();
            boolean login=op.equals("login"),link=op.equals("link");
            if(!login && who==null)throw new IllegalStateException();
            if("apple".equals(d.optString("provider"))){
                OAuthProvider apple=OAuthProvider.newBuilder("apple.com",auth).build();
                Task<AuthResult> task=login?auth.startActivityForSignInWithProvider(a,apple):
                    link?who.startActivityForLinkWithProvider(a,apple):who.startActivityForReauthenticateWithProvider(a,apple);
                task.addOnCompleteListener(t->sendAuth(t.isSuccessful()?t.getResult().getUser():null,epoch));
            }else{
                int id=a.getResources().getIdentifier("default_web_client_id","string",a.getPackageName());
                GetGoogleIdOption google=new GetGoogleIdOption.Builder().setFilterByAuthorizedAccounts(false)
                    .setServerClientId(a.getString(id)).setAutoSelectEnabled(false).build();
                GetCredentialRequest req=new GetCredentialRequest.Builder().addCredentialOption(google).build();
                CredentialManager.create(a).getCredentialAsync(a,req,null,a::runOnUiThread,
                    new CredentialManagerCallback<GetCredentialResponse,GetCredentialException>(){
                        @Override public void onError(GetCredentialException e){sendAuth(null,epoch);}
                        @Override public void onResult(GetCredentialResponse reply){
                            try{
                                Credential c=reply.getCredential();
                                if(!GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL.equals(c.getType()))throw new IllegalArgumentException();
                                AuthCredential ac=GoogleAuthProvider.getCredential(GoogleIdTokenCredential.createFrom(c.getData()).getIdToken(),null);
                                Task<?> action=login?auth.signInWithCredential(ac):link?who.linkWithCredential(ac):who.reauthenticate(ac);
                                action.addOnCompleteListener(t->sendAuth(t.isSuccessful()?auth.getCurrentUser():null,epoch));
                            }catch(Exception e){sendAuth(null,epoch);}
                        }
                    });
            }
        }catch(Exception e){sendAuth(null,epoch);}
    }
    @UsedByGodot public void privacy_options() { ui(()-> {
        if(consent==null || consent.getPrivacyOptionsRequirementStatus()!=ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED) {
            event("consent","not_required"); return;
        }
        event("overlay","open");
        int attempt=revision;
        UserMessagingPlatform.showPrivacyOptionsForm(getActivity(),error->{ event("overlay","closed"); if(attempt==revision)consentResult(error); });
    }); }
    @UsedByGodot public void reconcile() { ui(()-> {
        if(billing==null || packs.size()!=6 || packs.contains(PRODUCT) || packs.contains(REMOVE)) { event("store","unavailable"); return; }
        List<QueryProductDetailsParams.Product> query=new ArrayList<>();
        Set<String> sale=new LinkedHashSet<>(packs);
        sale.add(REMOVE);
        final int generation=++rightsGeneration;
        for(String id:sale) query.add(QueryProductDetailsParams.Product.newBuilder()
            .setProductId(id).setProductType(BillingClient.ProductType.INAPP).build());
        billing.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(query).build(),(result,details)->ui(()-> {
            offers.clear();
            Map<String,String> prices=new HashMap<>();
            if(result.getResponseCode()==BillingClient.BillingResponseCode.OK) {
                for(ProductDetails d:details.getProductDetailsList()) {
                    if(!sale.contains(d.getProductId()) || !BillingClient.ProductType.INAPP.equals(d.getProductType())) continue;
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
            if(generation!=rightsGeneration)return;
            if(r.getResponseCode()!=BillingClient.BillingResponseCode.OK) { ownership(false,false);event("restore","unavailable","code",r.getResponseCode()); return; }
            boolean hasRemove=false;
            JSONArray waiting=new JSONArray();
            for(Purchase owned:purchases) {
                if(owned.getPurchaseState()==Purchase.PurchaseState.PENDING && owned.getProducts().size()==1)
                    waiting.put(owned.getProducts().get(0));
                if(owned.getProducts().contains(REMOVE))hasRemove=true;
                accept(owned,"");
            }
            if(!hasRemove && generation==rightsGeneration)ownership(false,true);
            event("restore",purchases.isEmpty()?"no_current_purchases":"complete","pending",waiting);
        }));
    }); }
    @UsedByGodot public void restore() { reconcile(); }
    @UsedByGodot public void purchase(String sku) { ui(()-> {
        ProductDetails product=offers.get(sku);
        if(billing==null || !billing.isReady() || product==null || (REMOVE.equals(sku) && (!rightsReady || removeOwned)) || publicKey.isEmpty() || !requested.isEmpty()) {
            event("purchase","unavailable","product",sku); return;
        }
        ProductDetails.OneTimePurchaseOfferDetails offer=product.getOneTimePurchaseOfferDetailsList().get(0);
        BillingFlowParams.ProductDetailsParams p=BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(product).setOfferToken(offer.getOfferToken()).build();
        requested=sku;
        BillingFlowParams.Builder flow=BillingFlowParams.newBuilder().setProductDetailsParamsList(Collections.singletonList(p));
        if(!account.isEmpty())flow.setObfuscatedAccountId(account);
        BillingResult r=billing.launchBillingFlow(getActivity(),flow.build());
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
        if(REMOVE.equals(sku))ownership(false,false);
        if((!pack && !PRODUCT.equals(sku) && !REMOVE.equals(sku)) || (!expected.isEmpty() && !sku.equals(expected)) ||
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
            if(REMOVE.equals(sku)){rightsGeneration++;ownership(true,true);}
            verified.put(p.getPurchaseToken(),p);
            JSONObject proof=new JSONObject().put("data",p.getOriginalJson()).put("signature",p.getSignature());
            JSONObject receipt=new JSONObject().put("platform","android").put("id",p.getPurchaseToken()).put("product",sku)
                .put("kind",pack?"consumable":REMOVE.equals(sku)?"permanent":"legacy").put("quantity",1)
                .put("account",p.getAccountIdentifiers()==null ? "" : p.getAccountIdentifiers().getObfuscatedAccountId())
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
}
