"""App Store Connect kurulumu (Codemagic içinde çalışır; anahtarı Codemagic'in
Apple bağlantısı verir, depoda anahtar yoktur). Tekrar çalıştırılabilir.

  python3 tool/store/asc.py inspect   yalnızca okur
  python3 tool/store/asc.py bundle    paket kimliğini oluşturur
  python3 tool/store/asc.py profile   dağıtım profilini oluşturur
  python3 tool/store/asc.py setup     abonelik, fiyat, ülkeler, metinler, görseller
  python3 tool/store/asc.py attach    son derlemeyi 1.0 sürümüne bağlar
  python3 tool/store/asc.py listing   yalnızca sürüm no, metin ve görseller (Apple onayladıktan sonra)
"""
import hashlib, os, pathlib, re, sys, time
import jwt, requests
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from meta import LOCALES, SITE, build

BUNDLE, PRODUCT = 'com.saldovero.app', 'com.saldovero.app.monthly'
REFERENCE_BUNDLE = 'com.famira.app'  # yalnızca iletişim bilgisi kopyalanır
SHOTS = pathlib.Path(__file__).parent / 'shots'
PRICE = '5.99'
VERSION = re.search(r'^version: ([\d.]+)', (pathlib.Path(__file__).parents[2] / 'pubspec.yaml').read_text(), re.M)[1]
# Alım gücüne göre ayrı fiyat (o ülkenin parasıyla). smd onaylamadan eklenmez.
LOCAL = {'TUR': '99.99', 'GBR': '4.99', 'AUS': '8.99', 'CHE': '6', 'SAU': '19.99', 'ARE': '19.99', 'BRA': '19.90', 'MEX': '79'}
# İlk satış ülkeleri (26 Aralık 2026, smd onayı)
SALE = 'USA GBR CAN AUS TUR CHE SAU ARE BRA MEX'.split()
EU = 'AUT BEL BGR HRV CYP CZE DNK EST FIN FRA DEU GRC HUN IRL ITA LVA LTU LUX MLT NLD POL PRT ROU SVK SVN ESP SWE'.split()
# Ek belge/lisans isteyen ya da sonraya bırakılan yerler
LATER = ['CHN', 'RUS', 'BLR', 'ISL', 'NOR']
API = 'https://api.appstoreconnect.apple.com'
problems = []

def load_key():
    """Codemagic anahtarı metin, @file:yol ya da @env:AD olarak verebilir. Anahtar asla yazdırılmaz."""
    k = os.environ['APP_STORE_CONNECT_PRIVATE_KEY'].strip()
    if k.startswith('@env:'): k = os.environ[k[5:]].strip()
    if k.startswith('@file:'): k = pathlib.Path(k[6:]).expanduser().read_text()
    elif len(k) < 1000 and k.startswith(('/', '~')): k = pathlib.Path(k).expanduser().read_text()
    k = k.replace('\\n', '\n').strip().strip('"')
    body = ''.join(k.replace('-----BEGIN PRIVATE KEY-----', '').replace('-----END PRIVATE KEY-----', '').split())
    return '-----BEGIN PRIVATE KEY-----\n' + '\n'.join(body[i:i + 64] for i in range(0, len(body), 64)) + '\n-----END PRIVATE KEY-----\n'

def token():
    key = load_key()
    now = int(time.time())
    return jwt.encode({'iss': os.environ['APP_STORE_CONNECT_ISSUER_ID'], 'iat': now, 'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      key, algorithm='ES256', headers={'kid': os.environ['APP_STORE_CONNECT_KEY_IDENTIFIER']})

def call(method, path, body=None, params=None, soft=None):
    url = path if path.startswith('http') else API + path
    for attempt in range(5):
        r = requests.request(method, url, json=body, params=params, headers={'Authorization': 'Bearer ' + token()}, timeout=60)
        if r.status_code in (429, 500, 502, 503): time.sleep(5 * (attempt + 1)); continue
        break
    if r.ok: return r.json() if r.content else {}
    msg = '; '.join(f"{e.get('code')}: {e.get('detail') or e.get('title')} {e.get('source', '')}" for e in r.json().get('errors', [])) if 'json' in r.headers.get('content-type', '') else r.text[:300]
    text = f'{method} {path} -> {r.status_code} {msg}'
    if soft is None: sys.exit('HATA ' + text)
    print('  !', soft, text); problems.append(f'{soft}: {msg}')
    return None

def pages(path, params=None):
    d = call('GET', path, params=params); yield from d['data']
    while d.get('links', {}).get('next'):
        d = call('GET', d['links']['next']); yield from d['data']

def data(type_, attrs=None, rels=None, id_=None):
    d = {'type': type_}
    if id_: d['id'] = id_
    if attrs is not None: d['attributes'] = attrs
    if rels: d['relationships'] = {k: {'data': ({'type': v[0], 'id': v[1]} if isinstance(v, tuple) else [{'type': t, 'id': i} for t, i in v])} for k, v in rels.items()}
    return {'data': d}

def get_app(bundle=BUNDLE):
    d = call('GET', '/v1/apps', params={'filter[bundleId]': bundle})['data']
    return next((a for a in d if a['attributes']['bundleId'] == bundle), None)

def upsert_locs(kind, existing, parent, values):
    """values: {locale: attributes}"""
    have = {x['attributes']['locale']: x['id'] for x in existing}
    ids = {}
    for loc, attrs in values.items():
        if loc in have:
            call('PATCH', f'/v1/{kind}/{have[loc]}', data(kind, attrs, id_=have[loc]), soft=f'{kind} {loc}'); ids[loc] = have[loc]
        else:
            r = call('POST', f'/v1/{kind}', data(kind, {'locale': loc, **attrs}, parent), soft=f'{kind} {loc}')
            if r: ids[loc] = r['data']['id']
    return ids

def upload(kind, parent, path):
    blob = path.read_bytes()
    r = call('POST', f'/v1/{kind}', data(kind, {'fileName': path.name, 'fileSize': len(blob)}, parent), soft=f'yükleme {path.name}')
    if not r: return
    for op in r['data']['attributes']['uploadOperations']:
        requests.request(op['method'], op['url'], data=blob[op['offset']:op['offset'] + op['length']],
                         headers={h['name']: h['value'] for h in op['requestHeaders']}, timeout=120).raise_for_status()
    call('PATCH', f"/v1/{kind}/{r['data']['id']}", data(kind, {'uploaded': True, 'sourceFileChecksum': hashlib.md5(blob).hexdigest()}, id_=r['data']['id']), soft=f'yükleme onayı {path.name}')

def inspect():
    app = get_app()
    print('uygulama:', app and app['id'], app and app['attributes'])
    b = call('GET', '/v1/bundleIds', params={'filter[identifier]': BUNDLE})['data']
    print('paket kimliği:', [x['attributes']['identifier'] for x in b])
    if not app: return
    for v in call('GET', f"/v1/apps/{app['id']}/appStoreVersions")['data']:
        print('sürüm:', v['attributes']['versionString'], v['attributes'].get('appVersionState'), v['id'])
    for v in call('GET', '/v1/builds', params={'filter[app]': app['id'], 'sort': '-uploadedDate'})['data'][:3]:
        print('derleme:', v['attributes']['version'], v['attributes']['processingState'], v['attributes']['usesNonExemptEncryption'])
    for g in call('GET', f"/v1/apps/{app['id']}/subscriptionGroups")['data']:
        for s in call('GET', f"/v1/subscriptionGroups/{g['id']}/subscriptions")['data']:
            print('abonelik:', s['attributes'])
            print('  fiyat sayısı:', sum(1 for _ in pages(f"/v1/subscriptions/{s['id']}/prices", {'limit': 200})))
            print('  deneme/tanıtım teklifi:', len(call('GET', f"/v1/subscriptions/{s['id']}/introductoryOffers")['data']))

def bundle():
    if call('GET', '/v1/bundleIds', params={'filter[identifier]': BUNDLE})['data']: print('paket kimliği zaten var'); return
    call('POST', '/v1/bundleIds', data('bundleIds', {'identifier': BUNDLE, 'name': 'Saldovero', 'platform': 'IOS'})); print('paket kimliği oluşturuldu')

PROFILE = 'Saldovero App Store'

def profile():
    """Hesaptaki dağıtım sertifikasıyla App Store profili. Yeni sertifika oluşturmaz."""
    have = call('GET', '/v1/profiles', params={'filter[name]': PROFILE})['data']
    if have: print('profil zaten var:', have[0]['attributes']['profileState']); return
    certs = [c for c in call('GET', '/v1/certificates', params={'limit': 200})['data'] if c['attributes']['certificateType'] in ('DISTRIBUTION', 'IOS_DISTRIBUTION')]
    for c in certs: print('sertifika:', c['attributes']['certificateType'], c['attributes']['expirationDate'])
    if not certs: sys.exit('HATA: dağıtım sertifikası yok')
    bid = call('GET', '/v1/bundleIds', params={'filter[identifier]': BUNDLE})['data'][0]['id']
    call('POST', '/v1/profiles', data('profiles', {'name': PROFILE, 'profileType': 'IOS_APP_STORE'}, {'bundleId': ('bundleIds', bid), 'certificates': [('certificates', c['id']) for c in certs]}))
    print('profil oluşturuldu')

def age():
    app = get_app()
    info = next(i for i in call('GET', f"/v1/apps/{app['id']}/appInfos")['data'] if i['attributes'].get('state') not in ('READY_FOR_DISTRIBUTION', 'REPLACED_WITH_NEW_INFO'))
    d = call('GET', f"/v1/appInfos/{info['id']}/ageRatingDeclaration")['data']
    yes_no = ('advertising', 'ageAssurance', 'datingAndRelationships', 'gambling', 'healthOrWellnessTopics', 'lootBox', 'messagingAndChat', 'parentalControls',
              'sharedLocation', 'socialMedia', 'socialMediaAgeRestricted', 'unrestrictedWebAccess', 'userGeneratedContent')
    skip = ('kidsAgeBand', 'developerAgeRatingInfoUrl', 'gamblingAndContests', 'koreaAgeRatingOverride', 'ageRatingOverride', 'gracRatingClassificationNumber')
    answers = {k: 'EIGHTEEN_PLUS' if k == 'ageRatingOverrideV2' else False if k in yes_no else 'NONE' for k in d['attributes'] if k not in skip}
    if call('PATCH', f"/v1/ageRatingDeclarations/{d['id']}", data('ageRatingDeclarations', answers, id_=d['id']), soft='yaş sınırı'): print('yaş sınırı 18+ kaydedildi')

def subshot():
    """Aboneliğin inceleme görseli (yalnızca Apple görür)."""
    aid = get_app()['id']
    gid = call('GET', f'/v1/apps/{aid}/subscriptionGroups')['data'][0]['id']
    sid = next(x['id'] for x in call('GET', f'/v1/subscriptionGroups/{gid}/subscriptions')['data'] if x['attributes']['productId'] == PRODUCT)
    have = call('GET', f'/v1/subscriptions/{sid}/appStoreReviewScreenshot', soft='-')
    if have and have.get('data'): print('abonelik görseli var'); return
    upload('subscriptionAppStoreReviewScreenshots', {'subscription': ('subscriptions', sid)}, SHOTS / 'subscribe.png')
    time.sleep(15)
    have = call('GET', f'/v1/subscriptions/{sid}/appStoreReviewScreenshot', soft='-')
    print('abonelik görseli:', have and have.get('data') and have['data']['attributes'].get('assetDeliveryState'))

def local():
    """LOCAL'deki ülkelerin fiyatını koyar, sonra bütün ülkelerin fiyatını listeler."""
    aid = get_app()['id']
    gid = call('GET', f'/v1/apps/{aid}/subscriptionGroups')['data'][0]['id']
    sub = next(x for x in call('GET', f'/v1/subscriptionGroups/{gid}/subscriptions')['data'] if x['attributes']['productId'] == PRODUCT)
    sid = sub['id']; print('durum:', sub['attributes']['state'])
    def table(only=None):
        q = {'include': 'subscriptionPricePoint,territory', 'limit': 200}
        if only: q['filter[territory]'] = only
        out, path = {}, f'/v1/subscriptions/{sid}/prices'
        while path:
            d = call('GET', path, params=q); q = None
            inc = {(i['type'], i['id']): i['attributes'] for i in d.get('included', [])}
            for p in d['data']:
                r = p['relationships']; t = r['territory']['data']['id']
                out.setdefault(t, []).append((p['attributes'].get('startDate') or '', inc[('subscriptionPricePoints', r['subscriptionPricePoint']['data']['id'])]['customerPrice'], inc[('territories', t)]['currency']))
            path = d.get('links', {}).get('next')
        return out
    for t, want in LOCAL.items():
        now = table(t).get(t, []); print(t, 'şimdi:', now)
        if now and all(float(x[1]) == float(want) for x in now): continue
        pt = next((p for p in pages(f'/v1/subscriptions/{sid}/pricePoints', {'filter[territory]': t, 'limit': 200}) if float(p['attributes']['customerPrice']) == float(want)), None)
        if not pt: problems.append(f'{t}: {want} fiyatı yok'); continue
        call('POST', '/v1/subscriptionPrices', data('subscriptionPrices', {'preserveCurrentPrice': False}, {'subscription': ('subscriptions', sid), 'subscriptionPricePoint': ('subscriptionPricePoints', pt['id'])}), soft=f'fiyat {t}')
        time.sleep(3); print(t, 'yeni:', table(t).get(t))
    for t, p in sorted(table().items()): print('FIYAT', t, *[' '.join(x) for x in p])

def prices():
    """5.99 USD ve Apple'ın eş fiyatları. Apple, satışa kapalı ülkeler için de fiyat ister; satışı ülke listesi belirler."""
    aid = get_app()['id']
    gid = call('GET', f'/v1/apps/{aid}/subscriptionGroups')['data'][0]['id']
    sid = next(x['id'] for x in call('GET', f'/v1/subscriptionGroups/{gid}/subscriptions')['data'] if x['attributes']['productId'] == PRODUCT)
    priced = {p['relationships']['territory']['data']['id'] for p in pages(f'/v1/subscriptions/{sid}/prices', {'include': 'territory', 'limit': 200})}
    base = next(p for p in pages(f'/v1/subscriptions/{sid}/pricePoints', {'filter[territory]': 'USA', 'limit': 200}) if p['attributes']['customerPrice'] == PRICE)
    points = {'USA': base['id']}
    for p in pages(f"/v1/subscriptionPricePoints/{base['id']}/equalizations", {'include': 'territory', 'limit': 200}):
        points[p['relationships']['territory']['data']['id']] = p['id']
    for t in [t['id'] for t in pages('/v1/territories', {'limit': 200})]:
        if t in priced: continue
        if t not in points: problems.append(f'fiyat yok: {t}'); continue
        if call('POST', '/v1/subscriptionPrices', data('subscriptionPrices', {'preserveCurrentPrice': False}, {'subscription': ('subscriptions', sid), 'subscriptionPricePoint': ('subscriptionPricePoints', points[t])}), soft=f'fiyat {t}'): priced.add(t)
    print('fiyatlı ülke:', len(priced), 'ABD var mı:', 'USA' in priced)
    time.sleep(5)
    print('durum:', call('GET', f'/v1/subscriptions/{sid}')['data']['attributes']['state'])

# Bu durumlarda sürüm düzenlenebilir; incelemedeyken hiçbir şeye dokunulmaz.
EDITABLE = ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY')

def listing():
    """Sürüm numarası, mağaza metinleri ve görseller. Fiyata, ülkeye, aboneliğe dokunmaz."""
    aid, meta = get_app()['id'], build()
    for loc in LOCALES:
        for i in range(1, 7):
            if not (SHOTS / f'{LOCALES[loc]}_{i}.jpg').exists(): sys.exit(f'HATA: görsel yok {loc} {i}')
    now = call('GET', f'/v1/apps/{aid}/appStoreVersions', params={'filter[platform]': 'IOS'})['data']
    state = now[0]['attributes'].get('appVersionState') if now else None
    print('sürüm durumu:', state)
    if state and state not in EDITABLE: sys.exit('HATA: sürüm düzenlenemez durumda; önce App Store Connect\'ten geri çekilmeli')
    info = next(i for i in call('GET', f'/v1/apps/{aid}/appInfos')['data'] if i['attributes'].get('state') not in ('READY_FOR_DISTRIBUTION', 'REPLACED_WITH_NEW_INFO'))
    iid = info['id']
    call('PATCH', f'/v1/appInfos/{iid}', data('appInfos', None, {'primaryCategory': ('appCategories', 'FINANCE'), 'secondaryCategory': ('appCategories', 'PRODUCTIVITY')}, id_=iid), soft='kategori')
    upsert_locs('appInfoLocalizations', call('GET', f'/v1/appInfos/{iid}/appInfoLocalizations', params={'limit': 50})['data'], {'appInfo': ('appInfos', iid)},
                {l: {'name': m['name'], 'subtitle': m['subtitle'], 'privacyPolicyUrl': SITE + '/privacy.html'} for l, m in meta.items()})

    # --- sürüm
    versions = [v for v in call('GET', f'/v1/apps/{aid}/appStoreVersions', params={'filter[platform]': 'IOS'})['data']]
    vid = versions[0]['id'] if versions else call('POST', '/v1/appStoreVersions', data('appStoreVersions', {'platform': 'IOS', 'versionString': VERSION}, {'app': ('apps', aid)}))['data']['id']
    call('PATCH', f'/v1/appStoreVersions/{vid}', data('appStoreVersions', {'versionString': VERSION, 'copyright': '2026 Saldovero', 'releaseType': os.environ.get('RELEASE_TYPE', 'MANUAL')}, id_=vid), soft='sürüm')
    locs = upsert_locs('appStoreVersionLocalizations', call('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations', params={'limit': 50})['data'], {'appStoreVersion': ('appStoreVersions', vid)},
                       {l: {'description': m['description'], 'keywords': m['keywords'], 'promotionalText': m['promo'], 'supportUrl': SITE + '/', 'marketingUrl': SITE + '/'} for l, m in meta.items()})
    for loc, lid in locs.items():
        sets = call('GET', f'/v1/appStoreVersionLocalizations/{lid}/appScreenshotSets')['data']
        s = next((x for x in sets if x['attributes']['screenshotDisplayType'] == 'APP_IPHONE_67'), None)
        set_id = s['id'] if s else (call('POST', '/v1/appScreenshotSets', data('appScreenshotSets', {'screenshotDisplayType': 'APP_IPHONE_67'}, {'appStoreVersionLocalization': ('appStoreVersionLocalizations', lid)}), soft=f'görsel seti {loc}') or {'data': {'id': None}})['data']['id']
        if not set_id: continue
        for old in call('GET', f'/v1/appScreenshotSets/{set_id}/appScreenshots')['data']: call('DELETE', f"/v1/appScreenshots/{old['id']}", soft='eski görsel')
        for i in range(1, 7): upload('appScreenshots', {'appScreenshotSet': ('appScreenshotSets', set_id)}, SHOTS / f'{LOCALES[loc]}_{i}.jpg')
        print('görseller', loc)
    return vid

def setup():
    app = get_app() or sys.exit('HATA: App Store Connect kaydı yok')
    aid, meta = app['id'], build()
    call('PATCH', f'/v1/apps/{aid}', data('apps', {'contentRightsDeclaration': 'DOES_NOT_USE_THIRD_PARTY_CONTENT'}, id_=aid), soft='içerik hakları')
    sale = SALE
    print('satış ülkesi sayısı:', len(sale))

    # --- ülkeler
    if call('GET', f'/v1/apps/{aid}/appAvailabilityV2', soft='ülke durumu okunamadı (ilk kurulumda normal)') is None: problems.pop()
    every = [t['id'] for t in pages('/v1/territories', {'limit': 200})]
    body = data('appAvailabilities', {'availableInNewTerritories': False}, {'app': ('apps', aid), 'territoryAvailabilities': [('territoryAvailabilities', '${%s}' % t) for t in every]})
    body['included'] = [{'type': 'territoryAvailabilities', 'id': '${%s}' % t, 'attributes': {'available': t in sale}, 'relationships': {'territory': {'data': {'type': 'territories', 'id': t}}}} for t in every]
    call('POST', '/v2/appAvailabilities', body, soft='ülkeler')

    # --- uygulama ücretsiz (gelir abonelikten)
    free = next(p for p in pages(f'/v1/apps/{aid}/appPricePoints', {'filter[territory]': 'USA', 'limit': 200}) if float(p['attributes']['customerPrice']) == 0)
    body = data('appPriceSchedules', None, {'app': ('apps', aid), 'baseTerritory': ('territories', 'USA'), 'manualPrices': [('appPrices', '${p}')]})
    body['included'] = [{'type': 'appPrices', 'id': '${p}', 'attributes': {'startDate': None}, 'relationships': {'appPricePoint': {'data': {'type': 'appPricePoints', 'id': free['id']}}}}]
    call('POST', '/v1/appPriceSchedules', body, soft='uygulama fiyatı')

    # --- abonelik
    groups = call('GET', f'/v1/apps/{aid}/subscriptionGroups')['data']
    gid = groups[0]['id'] if groups else call('POST', '/v1/subscriptionGroups', data('subscriptionGroups', {'referenceName': 'Saldovero'}, {'app': ('apps', aid)}))['data']['id']
    upsert_locs('subscriptionGroupLocalizations', call('GET', f'/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations', params={'limit': 50})['data'],
                {'subscriptionGroup': ('subscriptionGroups', gid)}, {l: {'name': 'Saldovero'} for l in meta})
    subs = [s for s in call('GET', f'/v1/subscriptionGroups/{gid}/subscriptions')['data'] if s['attributes']['productId'] == PRODUCT]
    note = 'Monthly auto-renewable subscription. No free trial and no introductory offer. It unlocks the daily safe-to-spend number, the paycheck plan, shortage warnings and the optional AI economist (questions have a daily and monthly limit, stated on the subscription screen).'
    sid = subs[0]['id'] if subs else call('POST', '/v1/subscriptions', data('subscriptions', {'name': 'Monthly', 'productId': PRODUCT, 'subscriptionPeriod': 'ONE_MONTH', 'familySharable': False, 'groupLevel': 1, 'reviewNote': note}, {'group': ('subscriptionGroups', gid)}))['data']['id']
    upsert_locs('subscriptionLocalizations', call('GET', f'/v1/subscriptions/{sid}/subscriptionLocalizations', params={'limit': 50})['data'],
                {'subscription': ('subscriptions', sid)}, {l: {'name': m['productName'], 'description': m['productDescription']} for l, m in meta.items()})
    call('POST', '/v1/subscriptionAvailabilities', data('subscriptionAvailabilities', {'availableInNewTerritories': False}, {'subscription': ('subscriptions', sid), 'availableTerritories': [('territories', t) for t in sale]}), soft='abonelik ülkeleri')
    subshot()

    vid = listing()

    # --- inceleme notu; iletişim bilgisi mevcut uygulamadan kopyalanır, yazdırılmaz
    contact = {}
    ref = get_app(REFERENCE_BUNDLE)
    if ref:
        for v in call('GET', f"/v1/apps/{ref['id']}/appStoreVersions")['data']:
            d = call('GET', f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail", soft='-')
            if d and d.get('data') and d['data']['attributes'].get('contactPhone'):
                contact = {k: d['data']['attributes'][k] for k in ('contactFirstName', 'contactLastName', 'contactPhone', 'contactEmail')}; break
    age()
    print('iletişim bilgisi bulundu:', bool(contact))
    notes = ('No account or login is needed. The plan is stored only on the device.\n\nHow to test: enter any balance (e.g. 412), a paycheck (e.g. 1140), pick a next payday within two weeks, add a bill such as Rent 1420, then tap "Check my next paydays". The result screen leads to the subscription screen. '
             'After subscribing (sandbox) the home screen shows the safe-to-spend number.\n\nThe app requires a monthly auto-renewable subscription (com.saldovero.app.monthly) with no free trial. Price, renewal and cancellation terms, Restore, Terms of Use (EULA) and Privacy are on the subscription screen. '
             'AI economist (optional): on the home screen tap "Ask your economist". A consent screen first explains what is sent (the question and the amounts and dates in the plan, without bill or card names), to whom (our server, then Groq) and why. Nothing is sent before the user taps Allow, and it can be turned off in Settings. Try: "How is my month going?" or "coffee 5 a day", then "confirm". A change is made only after the user confirms it and can be undone. AI output is text about the user\'s own plan; the app shows that it can be wrong.\n\n'
             'The app does calculations on numbers the user types in. It does not connect to banks, move money, lend money, sell financial products or give investment advice.')
    attrs = {**contact, 'demoAccountRequired': False, 'notes': notes}
    d = call('GET', f'/v1/appStoreVersions/{vid}/appStoreReviewDetail', soft='-')
    if d and d.get('data'): call('PATCH', f"/v1/appStoreReviewDetails/{d['data']['id']}", data('appStoreReviewDetails', attrs, id_=d['data']['id']), soft='inceleme bilgisi')
    else: call('POST', '/v1/appStoreReviewDetails', data('appStoreReviewDetails', attrs, {'appStoreVersion': ('appStoreVersions', vid)}), soft='inceleme bilgisi')

def countries():
    """Satışı SALE ülkeleriyle sınırlar ve okuyup doğrular."""
    aid = get_app()['id']
    def read():
        out, path, q = {}, f'/v2/appAvailabilities/{aid}/territoryAvailabilities', {'include': 'territory', 'limit': 200}
        while path:
            d = call('GET', path, params=q); q = None
            for x in d['data']: out[x['relationships']['territory']['data']['id']] = (x['id'], x['attributes']['available'])
            path = d.get('links', {}).get('next')
        return out
    for t, (i, on) in read().items():
        if on != (t in SALE):
            call('PATCH', f'/v1/territoryAvailabilities/{i}', data('territoryAvailabilities', {'available': t in SALE}, id_=i), soft=f'ülke {t}')
    print('uygulama satışta:', sorted(t for t, (_, on) in read().items() if on))
    gid = call('GET', f'/v1/apps/{aid}/subscriptionGroups')['data'][0]['id']
    sid = next(x['id'] for x in call('GET', f'/v1/subscriptionGroups/{gid}/subscriptions')['data'] if x['attributes']['productId'] == PRODUCT)
    av = call('GET', f'/v1/subscriptions/{sid}/subscriptionAvailability')['data']['id']
    print('abonelik satışta:', sorted(t['id'] for t in pages(f'/v1/subscriptionAvailabilities/{av}/availableTerritories', {'limit': 200})))
    v = call('GET', f'/v1/apps/{aid}/appStoreVersions', params={'filter[platform]': 'IOS'})['data'][0]
    print('sürüm:', v['attributes']['versionString'], v['attributes'].get('appVersionState'), v['attributes']['releaseType'])
    for l in call('GET', f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations", params={'limit': 50})['data']:
        for x in call('GET', f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")['data']:
            shots = call('GET', f"/v1/appScreenshotSets/{x['id']}/appScreenshots")['data']
            print('görsel', l['attributes']['locale'], x['attributes']['screenshotDisplayType'], len(shots), {q['attributes']['assetDeliveryState']['state'] for q in shots}, len(l['attributes']['description'] or ''))

def attach():
    app = get_app(); aid = app['id']
    for _ in range(60):
        b = call('GET', '/v1/builds', params={'filter[app]': aid, 'sort': '-uploadedDate', 'limit': 1})['data']
        if b and b[0]['attributes']['processingState'] == 'VALID' and int(b[0]['attributes']['version']) >= int(os.environ.get('MIN_BUILD', '0')): break
        print('derleme bekleniyor', b and b[0]['attributes']['processingState']); time.sleep(30)
    else: sys.exit('HATA: derleme hazır değil')
    vid = call('GET', f'/v1/apps/{aid}/appStoreVersions', params={'filter[platform]': 'IOS'})['data'][0]['id']
    call('PATCH', f'/v1/appStoreVersions/{vid}/relationships/build', {'data': {'type': 'builds', 'id': b[0]['id']}}); print('derleme bağlandı', b[0]['attributes']['version'])

if __name__ == '__main__':
    {'inspect': inspect, 'bundle': bundle, 'profile': profile, 'age': age, 'subshot': subshot, 'prices': prices, 'local': local, 'setup': setup, 'listing': listing, 'attach': attach, 'countries': countries}[sys.argv[1]]()
    print('\nSORUNLAR:' if problems else '\nSORUN YOK'); [print(' -', p) for p in problems if not p.startswith('-')]
