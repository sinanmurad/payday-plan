"""Yayın paketini saldırgan gözüyle inceler: sır, adres, izin, dışa açık bileşen."""
import re, subprocess, sys, zipfile, glob, os
apk = sys.argv[1]; bad = []
aapt = sorted(glob.glob(os.environ['ANDROID_HOME'] + '/build-tools/*/aapt2'))[-1]
run = lambda *a: subprocess.run([aapt, *a, apk], capture_output=True, text=True).stdout
badging = run('dump', 'badging')
perms = sorted(set(re.findall(r"uses-permission: name='([^']+)'", badging)))
print('IZINLER'); [print('  ', p) for p in perms]
allowed = {'android.permission.INTERNET','android.permission.POST_NOTIFICATIONS','android.permission.RECEIVE_BOOT_COMPLETED','com.android.vending.BILLING','android.permission.ACCESS_NETWORK_STATE','android.permission.VIBRATE','android.permission.WAKE_LOCK'}
for p in perms:
    if p not in allowed and not p.endswith('DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'): bad.append('beklenmeyen izin ' + p)
if 'application-debuggable' in badging: bad.append('debuggable')
tree = subprocess.run([aapt, 'dump', 'xmltree', '--file', 'AndroidManifest.xml', apk], capture_output=True, text=True).stdout
print('DISA ACIK BILESENLER')
cur = None
for line in tree.splitlines():
    m = re.search(r'E: (activity|service|receiver|provider|activity-alias)\b', line)
    if m: cur = [m[1], '?', '']
    if cur:
        n = re.search(r':name\(.*?\)="([^"]+)"', line)
        if n and cur[1] == '?': cur[1] = n[1]
        q = re.search(r':permission\(.*?\)="([^"]+)"', line)
        if q: cur[2] = q[1]
        if ':exported' in line and 'true' in line: print('  ', cur[0], cur[1])
for key in ('allowBackup', 'usesCleartextTraffic', 'debuggable'):
    m = re.search(key + r'\(.*?\)=(\S+)', line_src := tree); print(key, m[1] if m else '-')
    if m and m[1] == 'true': bad.append(key)
z = zipfile.ZipFile(apk); names = z.namelist()
icon = subprocess.run([aapt, 'dump', 'resources', apk], capture_output=True, text=True).stdout
if 'drawable/ic_notification' not in icon: bad.append('bildirim simgesi atilmis')
secret = re.compile(rb'(sk_[A-Za-z0-9]{16,}|appl_[A-Za-z]{20,}|goog_[A-Za-z]{20,}|AIza[0-9A-Za-z_-]{35}|eyJ[A-Za-z0-9_-]{20,}\.|-----BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]{30,}|supabase|/home/runner)')
urls, found = {}, {}
for n in names:
    d = z.read(n)
    for u in re.findall(rb'https?://[A-Za-z0-9.\-]+', d): urls.setdefault(u.decode(), set()).add(n)
    for s in secret.findall(d): found.setdefault(s[:24].decode('latin1'), set()).add(n)
    if n.endswith('.env') or n.endswith('.map'): bad.append('dosya ' + n)
print('ADRESLER'); [print('  ', u, sorted(f)[:2]) for u, f in sorted(urls.items())]
print('SIR ADAYLARI', found or 'yok')
print('BOYUT MB', round(os.path.getsize(apk) / 1e6, 1))
print('SONUC', bad or 'temiz')
