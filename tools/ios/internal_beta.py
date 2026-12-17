"""Post-VALID operations only. Never create a group, tester, product or review."""
import json
import re
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from connect import API, PREVIOUS, TARGET

NOTES = {
    'tr': (
        "Güncelledikten sonra eski kaydınızın, açık bulmacanızın, fabrika geliştirmelerinizin ve bakiyelerinizin korunduğunu kontrol edin.\n"
        "300 bölümlük kampanyada beş farklı bölümü ilk kez tamamlayın. Otomatik sevkiyatın sırayla Prova ve Kurtar verdiğini kontrol edin.\n"
        "Yenilenen Fabrika’da bant fiyatlarını karşılaştırın. Prova ile tahtayı değiştirmeden bir kesimi deneyin. Çıkmazda Kurtar ile geri dönün.\n"
        "Yeni duraklatma simgesini, Koleksiyon’daki sergi yuvalarını ve Özelleştir panelini deneyin. Jeton ve Elmas harcamalarının yalnız bir kez düşüldüğünü, yeniden açınca bakiyelerin korunduğunu kontrol edin."
    ),
    'en-US': (
        "After updating, check that your previous save, current puzzle, factory upgrades and balances are intact.\n"
        "In the 300-level campaign, complete five different levels for the first time. Each set of five triggers an automatic shipment, alternating between Tryout and Rescue.\n"
        "Compare belt prices in the redesigned Factory. Preview a cut with Tryout without changing the board. Use Rescue to recover from a dead end.\n"
        "Try the new pause icon, the display slots in Collection and the Customize panel. Check that spending Coins and Diamonds deducts the right amount just once and that balances survive a relaunch."
    ),
}


def resource(value):
    if not isinstance(value, str) or not re.fullmatch(r'[A-Za-z0-9._-]{1,160}', value) or value in ('.', '..'):
        raise ValueError('Invalid Apple resource')
    return value


def write(client, method, route, data):
    # Single attempt even on transport failures. Never log HTTP bodies or credentials.
    request = Request(API + route, method=method, data=json.dumps({'data': data}).encode(),
                      headers={'Authorization': 'Bearer ' + client.token(), 'Content-Type': 'application/json'})
    try:
        with urlopen(request, timeout=35) as response:
            if response.status not in (200, 201, 204):
                raise RuntimeError('Unexpected beta metadata status')
    except HTTPError as exc:
        raise RuntimeError(f'Apple beta metadata HTTP {exc.code}') from None


def localizations(client, build_id):
    rows = client.list(f'builds/{resource(build_id)}/betaBuildLocalizations', {})
    return {r['attributes']['locale']: r for r in rows}


def what_to_test(client, build_id, save):
    previous = localizations(client, build_id)
    for locale, text in NOTES.items():
        saved = previous.get(locale)
        if saved and saved['attributes'].get('whatsNew') == text:
            continue
        payload = {'type': 'betaBuildLocalizations', 'attributes': {'whatsNew': text}}
        if saved:
            payload['id'] = resource(saved['id'])
            write(client, 'PATCH', 'betaBuildLocalizations/' + payload['id'], payload)
        else:
            payload['attributes']['locale'] = locale
            payload['relationships'] = {'build': {'data': {'type': 'builds', 'id': build_id}}}
            write(client, 'POST', 'betaBuildLocalizations', payload)
    for _ in range(6):
        rows = localizations(client, build_id)
        if all(rows.get(lang, {}).get('attributes', {}).get('whatsNew') == text for lang, text in NOTES.items()):
            save(what_to_test=list(NOTES))
            return
        time.sleep(5)
    raise RuntimeError('Apple did not confirm both What to Test localizations')


def check_product(client, product, save):
    try:
        products = [r['attributes'] for r in client.list(client.app+'/inAppPurchasesV2', {})
                    if r['attributes']['productId'] == product]
        if not products:
            save(supporter_product='MISSING')
        elif len(products) != 1 or products[0]['inAppPurchaseType'] != 'NON_CONSUMABLE':
            save(supporter_product='TYPE_MISMATCH')
        else:
            save(supporter_product=products[0]['state'], supporter_type='NON_CONSUMABLE')
    except (KeyError, RuntimeError, OSError, ValueError):
        # A catalog read permission is independent of beta distribution.
        save(supporter_product='NOT_VERIFIED')


def prior_group(client, previous_id, save):
    beta = client.get(API+'builds/'+resource(previous_id)+'/buildBetaDetail')['data']['attributes']
    if beta['internalBuildState'] != 'IN_BETA_TESTING':
        raise RuntimeError('Previous build is not in internal testing')
    groups = [g for g in client.list(client.app+'/betaGroups', {})
              if g['attributes'].get('isInternalGroup') is True]
    save(internal_groups=len(groups))
    candidates = []
    for group in groups:
        route = 'betaGroups/'+resource(group['id'])+'/relationships/'
        builds = {r['id'] for r in client.list(route+'builds', {})}
        if previous_id in builds:
            candidates.append((route, builds, group['attributes'].get('hasAccessToAllBuilds')))
    if len(candidates) != 1:
        raise RuntimeError('No unique existing internal group for the previous build')
    route, builds, auto = candidates[0]
    if not any(client.list(route+'betaTesters', {})):
        raise RuntimeError('The existing internal group has no testers')
    save(automatic_distribution=auto, previous_in_group=True, previous_internal=beta['internalBuildState'],
         previous_build=PREVIOUS, previous_processing='VALID', previous_group_has_testers=True)
    return route, builds, auto


def assign_group(client, build_id, previous_id, save, expected_group=None):
    route, builds, auto = prior_group(client, previous_id, save)
    if expected_group is not None and route != expected_group:
        raise RuntimeError('Previous build group changed during delivery')
    if build_id not in builds and auto is False:
        write(client, 'POST', route+'builds', [{'type': 'builds', 'id': resource(build_id)}])
        save(added_to_existing_group=True)
    # Require explicit membership of both builds, a live tester and Apple's beta state.
    for _ in range(12):
        builds = {r['id'] for r in client.list(route+'builds', {})}
        beta = client.get(API+'builds/'+resource(build_id)+'/buildBetaDetail')['data']['attributes']
        if previous_id not in builds:
            raise RuntimeError('Previous build no longer listed in this group')
        if build_id in builds and beta['internalBuildState']=='IN_BETA_TESTING':
            testers = any(client.list(route+'betaTesters', {}))
            save(group_build_listed=True, group_has_testers=testers, internal=beta['internalBuildState'])
            if not testers:
                raise RuntimeError('The existing internal group has no testers')
            save(internal_access_verified=True)
            return
        time.sleep(10)
    raise RuntimeError('New internal build access not confirmed by Apple')


def configure(client, number, build_id, previous_id, product, save, expected_group=None):
    if number != TARGET or resource(build_id)==resource(previous_id):
        raise ValueError('Only the new Build 4 may be configured')
    save(internal_access_verified=False, beta_stage='product')
    if client.release(TARGET) != build_id or client.prior_release() != previous_id:
        raise RuntimeError('Unexpected Apple build identities')
    check_product(client, product, save)
    # Keep the two independent post-upload operations observable even if
    # Apple denies one permission. Neither path retries a write.
    failed = []
    for name, action in [('localizations', lambda: what_to_test(client, build_id, save)),
                         ('group', lambda: assign_group(client, build_id, previous_id, save, expected_group))]:
        save(beta_stage=name)
        try:
            action()
        except (RuntimeError, ValueError, OSError, KeyError) as exc:
            failed.append(name)
            reason = str(exc) if type(exc) is RuntimeError else type(exc).__name__
            save(**{name+'_error': reason})
    if failed:
        raise RuntimeError('Apple VALID, incomplete beta setup: '+', '.join(failed))
    save(beta_stage='verified')
