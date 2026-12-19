"""Trusted store worker. No public webhook or database. Inject secure proof storage."""
from ledger import BUNDLE, PACKS, check, digest

def apply(book, uid, provider, fact, now):
    check(provider == fact.provider and book.environment == fact.environment, 'wrong_scope')
    check(fact.sku in PACKS and type(fact.revoked) is bool, 'product')
    # On a refund, never allow a proof for a different user or product to
    # debit a purchase even if the external provider reuses an identifier.
    if fact.revoked:
        stored=book.one("SELECT owner,ref FROM entries WHERE key=?",
                        'iap:'+provider+':'+digest(fact.tx))
        check(stored and tuple(stored)==(uid,fact.sku),'unmatched_reversal')
        return book.refund(provider,fact.tx,now)
    return book.verified_purchase(uid,provider,fact.tx,fact.sku,BUNDLE,fact.environment,now)

def notification(book, uid, provider, envelope, stores, now):
    # Caller has already authenticated the push channel. Always re-query the
    # underlying transaction. Play's body is not a grant or a price source.
    account=book.owner(uid)
    if provider=="ios":
        fact=stores[provider].notification(envelope,account)
    else:
        check(provider=="android" and envelope['packageName']==BUNDLE,'wrong_play_app')
        item=envelope.get("oneTimeProductNotification") or envelope["voidedPurchaseNotification"]
        fact=stores[provider].transaction(item["purchaseToken"],account)
    return apply(book,uid,provider,fact,now)

def refresh(book, items, stores, now):
    """Caller enumerates protected purchase references on a recurring job.
    Only digests and counts are retained on failure. Never log provider bodies.
    """
    success=failed=0
    for uid,provider,get_proof,ref in items:
        key="check:"+digest(uid+":"+provider+":"+ref)
        account=book.owner(uid)
        try:
            fact=stores[provider].transaction(get_proof(),account)
            check(fact.tx==ref,'other_transaction')
            apply(book,uid,provider,fact,now)
        except Exception:
            with book.tx():
                book.owner(uid)
                book.db.execute("""INSERT INTO queue(key,owner,kind,since,attempts)
                                VALUES(?,?,'store',?,1)
                                ON CONFLICT(key) DO UPDATE SET attempts=attempts+1""",(key,uid,now))
            failed+=1
        else:
            book.db.execute('DELETE FROM queue WHERE key=?',(key,))
            success+=1
    return success,failed
