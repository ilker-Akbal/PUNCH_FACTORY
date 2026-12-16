"""Post-VALID operations only. Never create a group, tester, product or review."""
import json
import re
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from connect import API

NOTES = {
    'tr-TR': (
        "Kalıp bitince sağdaki kalıba geçişi ve dönüş açılarının korunmasını deneyin. "
        "Menüde iki bakiyeyi, oyunda Elmas sayacını kontrol edin.\n"
        "Fabrikada presi geliştirin ve önceki görünümle karşılaştırın. "
        "Mağazada Jeton araçları ile Destekçi stillerine bakın. "
        "Koleksiyondan oyuncağı sergileyin ve salona geçin.\n"
        "Büyük yazıda ana işlemlere kaydırmadan ulaşabiliyor musunuz? "
        "Genişleyen alt kontrolleri ve sade mola menüsünü deneyin. Yeniden başlatma artık molada.\n"
        "200 bölümün yeni sıralı zorluğunu deneyin. İlk iki renkli kalıp 41. bölümde. "
        "Güncellemede ilerlemeniz ve satın aldıklarınız korunmalı. Tarifi değişen yarım tahta yenilenir."
    ),
    'en-US': (
        "Finish a die and check that the next one is selected with its rotation intact. "
        "Check both balances on Home and the Diamond counter during play.\n"
        "Upgrade the press and compare the before and after views. Browse Coin tools and Supporter styles "
        "in the shop. Display a toy from the collection and go to the gallery.\n"
        "Can you reach the main actions without scrolling at large text size? Try the wider controls "
        "and the simpler pause menu. Restart has moved to Pause.\n"
        "Try the revised difficulty across 200 levels. The first two-color die appears in level 41. "
        "Progress and purchases should carry over. An unfinished board resets if its recipe changed."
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


def assign_group(client, build_id, previous_id, save):
    groups = [g for g in client.list(client.app+'/betaGroups', {})
              if g['attributes'].get('isInternalGroup') is True]
    save(internal_groups=len(groups))
    candidates = []
    for group in groups:
        route = 'betaGroups/'+resource(group['id'])+'/relationships/'
        builds = {r['id'] for r in client.list(route+'builds', {})}
        auto = group['attributes'].get('hasAccessToAllBuilds')
        if len(groups)==1 or previous_id in builds or auto is True:
            candidates.append((route, builds, auto))
    if len(candidates) != 1:
        raise RuntimeError('No unique existing internal group for this app and its prior build')
    route, builds, auto = candidates[0]
    save(automatic_distribution=auto, previous_in_group=previous_id in builds)
    if build_id not in builds and auto is False:
        write(client, 'POST', route+'builds', [{'type': 'builds', 'id': resource(build_id)}])
        save(added_to_existing_group=True)
    # Explicit group membership, or the all-builds entitlement plus live
    # IN_BETA_TESTING, and at least one tester. No email, name or tester ID logged.
    for _ in range(12):
        builds = {r['id'] for r in client.list(route+'builds', {})}
        beta = client.get(API+'builds/'+resource(build_id)+'/buildBetaDetail')['data']['attributes']
        assigned = build_id in builds
        enabled = beta['internalBuildState']=='IN_BETA_TESTING'
        if assigned or (auto is True and enabled):
            testers = any(client.list(route+'betaTesters', {}))
            save(group_build_listed=assigned, group_has_testers=testers, internal=beta['internalBuildState'])
            if testers and enabled:
                save(internal_access_verified=True)
                return
            if not testers:
                raise RuntimeError('The existing internal group has no testers')
        time.sleep(10)
    raise RuntimeError('New internal build access not confirmed by Apple')


def configure(client, number, build_id, previous_id, product, save):
    if number<=1 or resource(build_id)==resource(previous_id):
        raise ValueError('Refusing to modify Build 1')
    save(internal_access_verified=False, beta_stage='product')
    check_product(client, product, save)
    # Keep the two independent post-upload operations observable even if
    # Apple denies one permission. Neither path retries a write.
    failed = []
    for name, action in [('localizations', lambda: what_to_test(client, build_id, save)),
                         ('group', lambda: assign_group(client, build_id, previous_id, save))]:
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
