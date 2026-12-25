"""App Store Connect anahtarını dener ve ekip kimliğini yazar. Değer sızdırmaz."""
import base64, json, os, sys, time, urllib.request, urllib.error
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, utils
def fail(t): print('HATA:', t); sys.exit(1)
b = lambda x: base64.urlsafe_b64encode(x).rstrip(b'=')
kid, iss, pem = (os.environ[k].strip() for k in ('KEY_ID', 'ISSUER', 'KEY'))
if len(kid) != 10: fail('ASC_KEY_ID 10 karakter olmali')
if len(iss) != 36: fail('ASC_ISSUER_ID 36 karakter olmali')
try: key = serialization.load_pem_private_key(pem.encode(), None)
except Exception: fail('ASC_KEY_P8 okunamadi; dosyanin tamami BEGIN ve END satirlariyla yapistirilmali')
now = int(time.time())
m = b(json.dumps({'alg': 'ES256', 'kid': kid, 'typ': 'JWT'}).encode()) + b'.' + b(json.dumps(
    {'iss': iss, 'iat': now, 'exp': now + 600, 'aud': 'appstoreconnect-v1'}).encode())
r, s = utils.decode_dss_signature(key.sign(m, ec.ECDSA(hashes.SHA256())))
jwt = (m + b'.' + b(r.to_bytes(32, 'big') + s.to_bytes(32, 'big'))).decode()
def get(path):
    q = urllib.request.Request('https://api.appstoreconnect.apple.com/v1/' + path,
                               headers={'Authorization': 'Bearer ' + jwt})
    try: return json.load(urllib.request.urlopen(q))
    except urllib.error.HTTPError as e:
        fail(f'{path.split("?")[0]}: Apple {e.code} dondu (401: anahtar bilgisi yanlis, 403: rol yetersiz)')
ids = get('bundleIds?filter[identifier]=com.saldovero.app&limit=10')['data']
hit = [x for x in ids if x['attributes']['identifier'] == 'com.saldovero.app']
if not hit: fail('com.saldovero.app bulunamadi')
get('certificates?limit=1')
print('ANAHTAR TAMAM')
with open(os.environ['GITHUB_OUTPUT'], 'a') as f: f.write('team=' + hit[0]['attributes']['seedId'] + '\n')
