"""Provider validation. Objects are configured by the operator, never the request."""
from dataclasses import dataclass
import base64
import json
import re
import time
from urllib.parse import parse_qsl
from urllib.request import urlopen
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from ledger import check, PACKS, BUNDLE

PROJECT="punch-factory"
KEYS='https://www.gstatic.com/admob/reward/verifier-keys.json'

class GoogleSSV:
    def __init__(self,fetch=None):
        self.fetch=fetch or self.keys
        self.cached={}
        self.refreshed=-1e10

    @staticmethod
    def keys():
        with urlopen(KEYS,timeout=8) as response:
            check(response.url==KEYS,"unexpected_key_origin")
            return {str(k["keyId"]):k["pem"].encode("ascii") for k in json.load(response)["keys"]}

    def verify(self,raw):
        # The signed bytes are the original substring before &signature=.
        check(isinstance(raw,bytes) and 0<len(raw)<8192,"size")
        body,sep,end=raw.partition(b"&signature=")
        parts=re.fullmatch(rb"([A-Za-z0-9_-]+={0,2})&key_id=(\d+)",end)
        check(sep and parts,"missing_signature")
        kid=parts[2].decode("ascii")
        age=time.monotonic()-self.refreshed
        if age>21600 or (kid not in self.cached and age>30):
            self.cached=self.fetch()
            self.refreshed=time.monotonic()
        check(kid in self.cached,"unknown_signer")
        public=serialization.load_pem_public_key(self.cached[kid])
        check(isinstance(public,ec.EllipticCurvePublicKey),"wrong_signer_type")
        public.verify(base64.urlsafe_b64decode(parts[1]+b'==='),body,ec.ECDSA(hashes.SHA256()))
        pairs=parse_qsl(body.decode("ascii"),keep_blank_values=True,strict_parsing=True,errors="strict")
        args=dict(pairs)
        check(len(args)==len(pairs) and not {"signature","key_id"} & args.keys(),"ambiguous_fields")
        for field in ("ad_unit","reward_amount","timestamp"):
            check(re.fullmatch("[0-9]{1,18}",args[field]),"number")
        check(re.fullmatch("[A-Za-z0-9_-]{32,96}",args['custom_data']),"ticket")
        return (args['custom_data'],args['transaction_id'],args['ad_unit'],args['reward_item'],
                int(args['reward_amount']),int(args['timestamp'])//1000)

class AppleRevocation:
    """Requires an explicitly provisioned server signer. No implicit credential discovery."""
    ORIGIN="https://appleid.apple.com"
    def __init__(self,issue_secret,post=None,verify_token=None):
        self.issue_secret=issue_secret
        self.post=post or self._post
        self.verify_token=verify_token or self._verify

    def _post(self,path,args):
        import httpx
        with httpx.Client(timeout=8,trust_env=False,follow_redirects=False) as client:
            result=client.post(self.ORIGIN+path,data=args)
            check(result.status_code==200,"grant_denied")
            return result.json() if path=="/auth/token" else {}

    def _verify(self,token):
        import jwt
        jwks=jwt.PyJWKClient(self.ORIGIN+"/auth/keys",timeout=8)
        return jwt.decode(token,jwks.get_signing_key_from_jwt(token).key,algorithms=["RS256"],
                          audience=BUNDLE,issuer=self.ORIGIN,options={"require":["sub","exp","iat","iss","aud"]})

    def __call__(self,provider_subject,code):
        import secrets
        check(isinstance(code,str) and 0<len(code)<8192 and provider_subject,"grant")
        args=dict(client_id=BUNDLE,client_secret=self.issue_secret(BUNDLE))
        tokens=self.post("/auth/token",dict(args,code=code,grant_type="authorization_code"))
        claims=self.verify_token(tokens["id_token"])
        check(secrets.compare_digest(claims["sub"],provider_subject),"different_apple_account")
        check(tokens.get("refresh_token"),"missing_token")
        self.post("/auth/revoke",dict(args,token=tokens["refresh_token"],token_type_hint="refresh_token"))


class FirebaseIdentity:
    def __init__(self,app,apple_revoke=None):
        from firebase_admin import auth
        check(app.project_id==PROJECT,"wrong_project")
        self.auth=auth
        self.app=app
        self.revoke_apple=apple_revoke

    def verify(self,token):
        claims=self.auth.verify_id_token(token,app=self.app,check_revoked=True)
        check(claims["aud"]==PROJECT and claims["iss"]=="https://securetoken.google.com/"+PROJECT,"scope")
        check(isinstance(claims.get("uid"),str) and 0 < len(claims["uid"]) <= 128 and
              claims["uid"] == claims.get("sub"), "token_subject")
        check(claims["firebase"]["sign_in_provider"] in ("apple.com","google.com"),"provider")
        return claims
    def require_erasable(self,uid,code):
        # Reject an unavailable Apple path before disabling a usable account.
        user=self.auth.get_user(uid,app=self.app)
        if any(p.provider_id=="apple.com" for p in user.provider_data):
            check(self.revoke_apple is not None and code,"apple_revocation_unavailable")

    def erase(self,uid,code):
        try:user=self.auth.get_user(uid,app=self.app)
        except self.auth.UserNotFoundError:return
        apple=[p for p in user.provider_data if p.provider_id=="apple.com"]
        if apple:
            check(code and len(apple)==1 and self.revoke_apple,"apple_revocation_required")
            self.revoke_apple(apple[0].uid,code)
        self.auth.revoke_refresh_tokens(uid,app=self.app)
        self.auth.delete_user(uid,app=self.app)

@dataclass(frozen=True)
class Proof:
    tx:str
    sku:str
    provider:str
    environment:str
    revoked:bool=False

class Apple:
    def __init__(self,keys,signing_key,key_id,issuer_id,sandbox):
        from appstoreserverlibrary.api_client import AppStoreServerAPIClient
        from appstoreserverlibrary.signed_data_verifier import SignedDataVerifier
        from appstoreserverlibrary.models.Environment import Environment
        env=Environment.SANDBOX if sandbox else Environment.PRODUCTION
        self.environment="Sandbox" if sandbox else "Production"
        self.verify=SignedDataVerifier(keys,True,env,BUNDLE,None if sandbox else 6846812876)
        self.client=AppStoreServerAPIClient(signing_key,key_id,issuer_id,BUNDLE,env)

    def transaction(self,jws,owner):
        check(isinstance(jws,str) and 0<len(jws)<65536 and owner, "apple_proof")
        signed=self.verify.verify_and_decode_signed_transaction(jws)
        check(signed.transactionId and signed.bundleId==BUNDLE and
              str(signed.appAccountToken).lower()==owner and signed.productId in PACKS, "original_transaction")
        fresh=self.client.get_transaction_info(signed.transactionId)
        item=self.verify.verify_and_decode_signed_transaction(fresh.signedTransactionInfo)
        for row in (signed,item):
            check(row.transactionId==signed.transactionId and row.bundleId==BUNDLE and
                  row.productId==signed.productId and row.productId in PACKS and type(row.quantity) is int and row.quantity==1 and
                  row.environment.value==self.environment and str(row.appAccountToken).lower()==owner and
                  row.type.value=="Consumable" and row.inAppOwnershipType.value=="PURCHASED","apple_scope")
        return Proof(str(item.transactionId),item.productId,"ios",self.environment,item.revocationDate is not None)

    def notification(self,signed,owner):
        data=self.verify.verify_and_decode_notification(signed).data
        return self.transaction(data.signedTransactionInfo,owner)

class Play:
    def __init__(self,credentials):
        from googleapiclient.discovery import build
        self.api=build("androidpublisher","v3",credentials=credentials,cache_discovery=False)
    def transaction(self,token,owner):
        check(isinstance(token,str) and 0<len(token)<=8192 and token.strip()==token and owner,"play_proof")
        row=self.api.purchases().productsv2().getproductpurchasev2(packageName=BUNDLE,token=token).execute()
        lines=row["productLineItem"]
        check(len(lines)==1 and lines[0]["productId"] in PACKS,"play_product")
        # ProductPurchaseV2 nests quantity under productOfferDetails.
        details=lines[0].get("productOfferDetails",{})
        quantity=details.get("quantity",1)
        check(type(quantity) is int and quantity==1 and "quantity" not in lines[0],"play_quantity")
        if "testPurchaseContext" in row:
            check(isinstance(row["testPurchaseContext"],dict),"invalid_play_environment")
        check(row.get("obfuscatedExternalAccountId")==owner and row.get("purchaseCompletionTime"),"owner")
        state=row["purchaseStateContext"]["purchaseState"]
        check(state in ("PURCHASED","CANCELLED"),"pending")
        return Proof(token,lines[0]["productId"],"android","PlayTest" if "testPurchaseContext" in row else "Production",state=="CANCELLED")
