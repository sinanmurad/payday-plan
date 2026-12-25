import json,os
P='c/project/'
INK='#0d3640'
I={ # 24'lük çizgi simgeler
'home':'<path d="M3 11 12 3.5 21 11v8a2 2 0 0 1-2 2h-4v-6H9v6H5a2 2 0 0 1-2-2z"/>',
'cal':'<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4"/>',
'layers':'<path d="M4 20V13M10 20V6M16 20v-9M22 20H2"/>',
'path':'<path d="M5 20c0-4 14-3 14-7S5 11 5 7c0-2 2-3 5-3"/><circle cx="5" cy="20.5" r="1.6"/><path d="M10 4h9l-2.5 2.5L19 9h-9z" />',
'plus':'<path d="M12 5v14M5 12h14"/>','bolt':'<path d="M13 2.5 5 13.5h6l-1 8 8-11h-6z"/>',
'flame':'<path d="M12 21.5c4 0 6.5-2.7 6.5-6.3 0-4.7-4.3-6.2-4.6-11.7-3.3 1.5-4.6 4.6-4.4 7.2-1.2-.4-1.8-1.5-1.9-2.6C6 9.700 5.500 12.500 5.500 15.200c0 3.600 2.500 6.300 6.500 6.300z"/>',
'card':'<rect x="2.500" y="5" width="19" height="14" rx="3"/><path d="M2.500 10h19M6 15h4"/>','phone':'<rect x="6.500" y="2.500" width="11" height="19" rx="3"/><path d="M11 18.500h2"/>',
'cart':'<path d="M2.500 4h3l2.300 11h10.700l2-8H6.500"/><circle cx="9" cy="19.500" r="1.500"/><circle cx="17" cy="19.500" r="1.500"/>',
'food':'<path d="M7 3v7a2.500 2.500 0 0 1-5 0V3M4.500 12.500V21M17 21v-7h-3c0-6 1.500-10 4-11v18z" transform="translate(1.500 0)"/>',
'bus':'<rect x="4" y="3.500" width="16" height="14" rx="3"/><path d="M4 11.500h16M7.500 17.500V20M16.500 17.500V20"/>',
'house':'<path d="M4 20.500V10l8-6 8 6v10.500zM10 20.500v-6h4v6"/>','dots':'<circle cx="5.500" cy="12" r="1.300"/><circle cx="12" cy="12" r="1.300"/><circle cx="18.500" cy="12" r="1.300"/>',
'shield':'<path d="M12 3 4.500 6v5.500c0 4.500 3.200 8 7.500 9.500 4.300-1.500 7.500-5 7.500-9.500V6z"/><path d="m8.700 12 2.300 2.300 4.300-4.500"/>','right':'<path d="m9 5 7 7-7 7"/>','left':'<path d="m15 5-7 7 7 7"/>',
'gear':'<path d="M3 7h10M19 7h2M3 17h2M11 17h10"/><circle cx="16" cy="7" r="3"/><circle cx="8" cy="17" r="3"/>','mic':'<rect x="9" y="2.500" width="6" height="12" rx="3"/><path d="M5 11.500a7 7 0 0 0 14 0M12 18.500V22"/>',
'check':'<path d="m5 12.500 4.500 4.500L19 7.500"/>','bag':'<path d="M5 8h14l1 12.500H4zM8.500 8V7a3.500 3.500 0 0 1 7 0v1"/>','coin':'<circle cx="12" cy="12" r="8.500"/><path d="M12 7.500v9M9 10.500l6-2M9 13.500l6-2"/>'}
def ic(n,s=22,c='currentColor',w=2):return f'<svg width="{s}" height="{s}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" style="flex:none;display:block">{I[n]}</svg>'
C={'bolt':('#ffe9a8','#8a5a00'),'flame':('#ffd9cf','#b23a1e'),'card':('#d5e6f7','#1d5188'),'phone':('#e4dcf8','#5b3fa0'),'cart':('#cdeee0','#0d6b4c'),'food':('#ffd9cf','#b23a1e'),'bus':('#d5e6f7','#1d5188'),'house':('#e4dcf8','#5b3fa0'),'dots':('#e3eaec','#41606a'),'shield':('#cdeee0','#0d6b4c'),'coin':('#ffe9a8','#8a5a00'),'bag':('#ffdbe6','#a32358')}
def tile(n,s=44):b,f=C[n];return f'<div style="width:{s}px;height:{s}px;border-radius:{round(s*.32)}px;background:{b};color:{f};display:flex;align-items:center;justify-content:center;flex:none">{ic(n,round(s*.52))}</div>'
SH='box-shadow:0 1px 2px rgba(13,54,64,.06),0 10px 24px -10px rgba(13,54,64,.18)'
def card(x,st=''):return f'<div style="background:#fff;border-radius:24px;{SH};{st}">{x}</div>'
def row(n,a,b,v,first=False,extra=''):return f'<div style="display:flex;align-items:center;gap:13px;padding:12px 16px;{"" if first else "border-top:1px solid #edf2f2"}">{tile(n)}<div style="flex:1;min-width:0"><div style="font-size:17px;font-weight:700">{a}</div><div style="font-size:14.500px;color:#4b6870">{b}</div>{extra}</div><div style="font-size:18px;font-weight:800;white-space:nowrap">{v}</div></div>'
def h(t,r=''):return f'<div style="display:flex;justify-content:space-between;align-items:baseline;margin:26px 4px 12px"><h2 style="margin:0;font-size:21px;font-weight:800;letter-spacing:-.3px">{t}</h2><span style="font-size:15px;font-weight:700;color:#17616e">{r}</span></div>'
def nav(on):
  t=[('home','Bugün'),('cal','Takvim'),None,('layers','Analiz'),('path','Yolum')];o=''
  for k in t:
    if not k:o+=f'<div style="display:flex;justify-content:center"><div style="width:62px;height:62px;margin-top:-24px;border-radius:31px;background:linear-gradient(160deg,#ffe48c,#ffc24d);color:{INK};display:flex;align-items:center;justify-content:center;box-shadow:0 10px 20px -6px rgba(214,140,10,.7),inset 0 1px 0 rgba(255,255,255,.7)">{ic("plus",30,w=2.600)}</div></div>';continue
    a=k[1]==on
    o+=f'<div style="display:flex;flex-direction:column;align-items:center;gap:3px;color:{INK if a else "#5f7a82"};font-size:13px;font-weight:{800 if a else 600}"><div style="width:52px;height:30px;border-radius:15px;display:flex;align-items:center;justify-content:center;background:{"#d6ecec" if a else "none"}">{ic(k[0],23,w=2.300 if a else 2)}</div>{k[1]}</div>'
  return f'<div style="position:absolute;left:0;right:0;bottom:0;height:88px;background:#fff;border-radius:26px 26px 0 0;box-shadow:0 -8px 30px rgba(13,54,64,.14);display:grid;grid-template-columns:repeat(5,minmax(0,1fr));padding:11px 8px 0;box-sizing:border-box;z-index:5">{o}</div>'
def page(f,body,bg='#eef3f3',js=None,ht=844):
  js=js or 'renderVals(){return {};}'
  open(P+f,'w').write(f'''<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><title>{f[:-8]}</title><script src="./support.js"></script></head><body><x-dc><helmet>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Sofia+Sans:wght@400..800&display=swap">
<style>body{{margin:0}}input[type=range]{{opacity:0;cursor:ew-resize}}</style></helmet>
<div style="position:relative;width:390px;height:{ht}px;overflow:hidden;background:{bg};color:{INK};font-family:'Sofia Sans',sans-serif;font-size:16px;line-height:1.3">{body}</div></x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":{ht}}}}}'>
class Component extends DCLogic {{ {js} }}
</script></body></html>''')
# ---- ufuk
days=['Cu','Ct','Pz','Pt','Sa','Ça','Pe','Cu','Ct','Pz','Pt'];num=[25,26,27,28,29,30,31,1,2,3,4]
bal=[31150,29900,28650,26500,25250,22150,8900,7650,6400,5150,3450]
X=[22+i*30.500 for i in range(11)]
def Y(v,top=236,bot=392):return round(bot-(v/32400)*(bot-top),1)
def ridge(b,Yf=Y):
  p=[(-10,Yf(b[0])-4)]+[(X[i],Yf(b[i])) for i in range(11)]+[(400,Yf(b[-1])+3)]
  d=f'M{p[0][0]} {p[0][1]}'
  for a,c in zip(p,p[1:]):
    m=(a[0]+c[0])/2;d+=f' C{m:.1f} {a[1]} {m:.1f} {c[1]} {c[0]} {c[1]}'
  return d
def tr(v):return '₺'+f'{v:,}'.replace(',','.')
def scene(b,storm=False,H=452):
  s=('#10242f','#2f4a5a','#6e8794','#aebcc2') if storm else ('#173f5a','#7b6f93','#f58f7c','#ffd48e')
  r=ridge(b);marks=''
  for i,n in ((3,'bolt'),(5,'flame'),(6,'card'),(10,'phone')):
    y=Y(b[i]);marks+=f'<g transform="translate({X[i]} {y-24})"><circle r="13" fill="{C[n][0]}"/><g transform="translate(-7.500 -7.500) scale(.625)" fill="none" stroke="{C[n][1]}" stroke-width="2.600" stroke-linecap="round" stroke-linejoin="round">{I[n]}</g></g>'
  sun='' if storm else '<circle cx="352" cy="322" r="150" fill="url(#glow)"/><circle cx="352" cy="322" r="34" fill="url(#sun)"/>'
  rain=''.join(f'<path d="M{(i*53)%400} {60+(i*37)%230}l-6 20" stroke="#dbe7ec" stroke-opacity=".28" stroke-width="2" stroke-linecap="round"/>' for i in range(34)) if storm else ''.join(f'<circle cx="{(i*97+20)%390}" cy="{(i*41)%110+6}" r="{1+(i%3)*.4}" fill="#fff" fill-opacity="{.25+(i%4)*.12}"/>' for i in range(16))
  clouds='<path d="M-20 116c30-26 70-22 92-6 26-22 74-18 96 6 30-10 60-2 74 14H-20z" fill="#3e5a69" fill-opacity=".8"/><path d="M170 96c26-24 66-20 88-4 28-20 76-14 98 8 24-6 44 2 54 14H170z" fill="#4f6c7b" fill-opacity=".7"/>' if storm else '<path d="M210 268c22-9 50-9 72 0 18-6 44-6 64 0z" fill="#ffe3c0" fill-opacity=".45"/><path d="M-10 244c26-9 54-9 78 0 20-6 40-4 54 0z" fill="#ffd9cf" fill-opacity=".35"/>'
  f1,f2,f3=('#8a9da7','#647d8a','#4b6675') if storm else ('#e58f86','#b06f82','#6d5f7c')
  g1,g2=('#29505f','#0b2a34') if storm else ('#1f7480','#0b2f3a')
  return f'''<svg width="390" height="{H}" viewBox="0 0 390 {H}" style="position:absolute;left:0;top:0" aria-hidden="true"><defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{s[0]}"/><stop offset=".36" stop-color="{s[1]}"/><stop offset=".62" stop-color="{s[2]}"/><stop offset=".82" stop-color="{s[3]}"/></linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="#fff0b8" stop-opacity=".95"/><stop offset="1" stop-color="#ffd48e" stop-opacity="0"/></radialGradient><linearGradient id="sun" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fffbe6"/><stop offset="1" stop-color="#ffd65c"/></linearGradient>
<linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{g1}"/><stop offset="1" stop-color="{g2}"/></linearGradient></defs>
<rect width="390" height="{H}" fill="url(#sky)"/>{rain}{clouds}{sun}
<path d="M-5 312 40 280 78 300 130 262 178 298 226 274 270 304 318 282 395 318V{H}H-5z" fill="{f1}" fill-opacity=".55"/>
<path d="M-5 330C40 300 74 322 118 306s76 24 124 12 92 10 153 14V{H}H-5z" fill="{f2}" fill-opacity=".6"/><path d="M-5 350c60-18 120 4 190-4s130-6 210 6V{H}H-5z" fill="{f3}" fill-opacity=".6"/>
<path d="{r} V{H}H-10z" fill="url(#g)"/><path d="{r}" fill="none" stroke="{'#ff8fa3' if storm else '#fff3cf'}" stroke-width="3"/>{marks}</svg>'''
def daystrip(warn=()):return '<div style="position:absolute;left:0;top:402px;width:390px;height:44px">'+''.join(f'<div style="position:absolute;left:{X[i]-15}px;width:30px;text-align:center;color:{"#ffb3c0" if i in warn else "#d9eef0"};font-size:13px;line-height:1.200;font-weight:600">{days[i]}<br><b style="font-size:14px;color:#fff">{num[i]}</b></div>' for i in range(11))+f'<div style="position:absolute;left:350px;width:38px;text-align:center;color:#ffe08a;font-size:13px;line-height:1.200;font-weight:700">Maaş<br><b style="font-size:14px">5</b></div></div>'
def top(t,sub):return f'<div style="position:absolute;left:22px;right:18px;top:54px;display:flex;justify-content:space-between;align-items:center;color:#fff"><div style="font-size:16px;font-weight:600">{t}</div><div style="width:40px;height:40px;border-radius:20px;background:rgba(255,255,255,.16);display:flex;align-items:center;justify-content:center">{ic("gear",21)}</div></div>{sub}'
def cc(name,no,used,lim,due,g):
  p=round(used/lim*100)
  return f'<div style="flex:none;width:252px;height:152px;box-sizing:border-box;border-radius:20px;padding:16px 18px;color:#fff;background:{g};position:relative;overflow:hidden;box-shadow:0 14px 24px -12px rgba(13,54,64,.55),inset 0 1px 0 rgba(255,255,255,.25)"><svg width="252" height="152" style="position:absolute;left:0;top:0" aria-hidden="true"><path d="M110 152C150 90 190 70 260 60V152z" fill="#fff" fill-opacity=".09"/><path d="M170 152c20-40 50-56 90-60v60z" fill="#fff" fill-opacity=".1"/></svg><div style="position:relative;display:flex;justify-content:space-between;font-size:16px;font-weight:700"><span>{name}</span><span style="font-weight:600;opacity:.9">{no}</span></div><div style="position:relative;margin-top:14px;font-size:27px;font-weight:800;letter-spacing:-.5px">{tr(used)}</div><div style="position:relative;font-size:14px">{tr(lim-used)} limit kaldı</div><div style="position:relative;height:6px;border-radius:3px;background:rgba(255,255,255,.28);margin-top:10px"><div style="width:{p}%;height:6px;border-radius:3px;background:#ffe08a"></div></div><div style="position:relative;font-size:13.500px;margin-top:6px">{due}</div></div>'
def home(scroll):
  hero=f'''<div style="position:relative;height:452px">{scene(bal)}{top("İyi akşamlar","")}
<div style="position:absolute;left:22px;top:100px;color:#fff"><div style="font-size:17px;font-weight:600">Bugün harcayabilirsin</div><div style="font-size:76px;font-weight:800;letter-spacing:-3px;line-height:1;margin-top:2px;text-shadow:0 2px 14px rgba(16,40,60,.35)"><span style="font-size:42px;vertical-align:20px;letter-spacing:0;margin-right:3px">₺</span>1.250</div></div>
<svg width="390" height="452" style="position:absolute;left:0;top:0;pointer-events:none" aria-hidden="true"><line x1="{{{{x}}}}" x2="{{{{x}}}}" y1="{{{{y}}}}" y2="400" stroke="#fff" stroke-opacity=".7" stroke-width="2" stroke-dasharray="2 6" stroke-linecap="round"/><circle cx="{{{{x}}}}" cy="{{{{y}}}}" r="16" fill="#fff" fill-opacity=".28"/><circle cx="{{{{x}}}}" cy="{{{{y}}}}" r="9" fill="#fff"/></svg>
<div style="position:absolute;right:18px;top:112px;background:rgba(9,38,50,.42);border:1px solid rgba(255,255,255,.22);border-radius:18px;padding:10px 14px;color:#fff;text-align:right;min-width:104px" aria-live="polite"><div style="font-size:14px;font-weight:600">{{{{day}}}}</div><div style="font-size:23px;font-weight:800;letter-spacing:-.5px">{{{{left}}}}</div><div style="font-size:13px">{{{{note}}}}</div></div>
<input id="gun" aria-label="Gün seç" type="range" min="0" max="10" step="1" value="{{{{i}}}}" onInput="{{{{move}}}}" onChange="{{{{move}}}}" style="position:absolute;left:10px;top:230px;width:330px;height:200px;margin:0;z-index:3">{daystrip()}</div>'''
  bars=''.join(f'<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:5px;font-size:13px;color:#4b6870;font-weight:600"><div style="height:58px;display:flex;align-items:flex-end"><div style="width:22px;height:{round(v/2100*58)}px;border-radius:7px;background:{"#ff8f78" if v>1250 else "#2b8a92"}"></div></div>{d}</div>' for d,v in zip(['Ct','Pz','Pt','Sa','Ça','Pe','Cu'],[2100,1480,620,940,1120,760,430]))
  body=f'''<div style="position:relative;margin-top:-16px;background:#eef3f3;border-radius:28px 28px 0 0;padding:18px 16px 110px">
{card(f'<div style="display:flex;padding:15px 0"><div style="flex:1;padding:0 16px"><div style="font-size:14.500px;color:#4b6870">Hesabında</div><div style="font-size:23px;font-weight:800;letter-spacing:-.5px">₺32.400</div></div><div style="flex:1;padding:0 16px;border-left:1px solid #e3ebec"><div style="font-size:14.500px;color:#4b6870">Maaşa 11 gün</div><div style="font-size:23px;font-weight:800;letter-spacing:-.5px;color:#0d6b4c">₺13.750 <span style="font-size:15px;font-weight:600;letter-spacing:0">senin</span></div></div></div>')}
{h('Sıradaki ödemeler','Tümü')}{card(row('bolt','Elektrik','Pazartesi, 3 gün sonra','₺900',True)+row('flame','Doğalgaz','Çarşamba','₺1.850')+row('card','Kart ödemesi','Perşembe, sabit tutar','₺12.000'))}
{h('Kartların','Ödeme gir')}<div style="display:flex;gap:12px;margin:0 -16px;padding:0 16px 14px;overflow:hidden">{cc('Mavi kart','4417',23400,40000,'31 Aralık’ta ₺12.000 ödenecek','linear-gradient(140deg,#1d5f8c,#0f3357)')}{cc('Market kartı','8020',6100,15000,'8 Ocak’ta ₺3.000 ödenecek','linear-gradient(140deg,#c25569,#6d2648)')}</div>
{h('Son 7 gün','₺7.450')}{card(f'<div style="display:flex;padding:16px 12px 12px">{bars}</div><div style="border-top:1px solid #edf2f2;padding:12px 18px;font-size:15.500px">Hafta sonu günlük payını aştın, hafta içi toparladın.</div>')}</div>'''
  js='constructor(p){super(p);this.state={i:3};} renderVals(){const d='+json.dumps([[f'{num[i]} {"Aralık" if num[i]>20 else "Ocak"}',tr(bal[i])+'',{3:'Elektrik çıktı',5:'Doğalgaz çıktı',6:'Kart ödendi',10:'Yarın maaş'}.get(i,'kalır'),X[i],Y(bal[i])] for i in range(11)],ensure_ascii=False)+'[this.state.i];return{i:this.state.i,day:d[0],left:d[1],note:d[2],x:d[3],y:d[4],move:(e)=>this.setState({i:Number(e.target.value)})};}'
  page('Y1.dc.html' if not scroll else 'Y2.dc.html',f'<div style="position:absolute;inset:0;overflow-y:{"hidden" if scroll else "auto"}"><div style="margin-top:-{scroll}px">{hero}{body}</div></div>{nav("Bugün")}',js=js)
home(0);home(560)
# ---- para yetmeyince
b2=[9800,8600,7400,5300,4100,1050,0,0,0,0,0]
page('Y3.dc.html',f'''<div style="position:relative;height:452px">{scene(b2,True)}{top("Dikkat","")}<div style="position:absolute;left:22px;top:100px;color:#fff"><div style="font-size:17px;font-weight:600">Maaşa kadar eksik</div><div style="font-size:76px;font-weight:800;letter-spacing:-3px;line-height:1;margin-top:2px;color:#ffd0d8"><span style="font-size:42px;vertical-align:20px;letter-spacing:0;margin-right:3px">₺</span>4.200</div><div style="font-size:16px;margin-top:6px">31 Aralık’taki ₺5.250 kart ödemesine para yetmiyor.</div></div>{daystrip(range(6,11))}</div>
<div style="position:relative;margin-top:-16px;background:#eef3f3;border-radius:28px 28px 0 0;padding:4px 16px 110px;height:420px">{h('Açığı böyle kapat')}{card(row('card','Kart ödemesini böl','Bu ay ₺2.250, kalanı gelecek ay','+₺3.000',True)+row('bag','Hafta sonunu kıs','Günde ₺600 ile idare et','+₺1.200'))}<div style="margin-top:14px;height:58px;border-radius:29px;background:{INK};color:#fff;display:flex;align-items:center;justify-content:center;font-size:18px;font-weight:700">İkisini de uygula</div></div>{nav("Bugün")}''')
# ---- takvim
def cal():
  o='';ev={28:'bolt',30:'flame',31:'card',35:'phone'}
  sp={1:3,2:1,3:1,4:2,5:3,6:3,7:1,8:1,9:2,10:1,11:2,12:3,13:3,14:1,15:1,16:2,17:1,18:2,19:3,20:2,21:1,22:1,23:2,24:1,25:1}
  heat=['','#e2efef','#bfdfe0','#ffcdbf']
  for k in range(42):
    n=k; # 1 Ara Salı: ilk hücre 30 Kasım
    m=n if n else 30;out=n==0 or n>36
    lab=30 if n==0 else (n if n<=31 else n-31)
    past=1<=n<=24;today=n==25;pay=n==36
    bg=heat[sp.get(n,0)] if past else (INK if today else ('linear-gradient(160deg,#ffe48c,#ffc24d)' if pay else ('#fff' if not out else 'transparent')))
    col='#fff' if today else ('#8fa4ab' if out else INK)
    x=''
    if n in ev:b,f=C[ev[n]];x=f'<div style="width:24px;height:24px;border-radius:12px;background:{b};color:{f};display:flex;align-items:center;justify-content:center;margin:2px auto 0">{ic(ev[n],15,w=2.500)}</div>'
    if pay:x=f'<div style="margin:3px auto 0;width:22px">{ic("coin",22,"#7a4d00",2.200)}</div>'
    if today:x='<div style="font-size:12px;font-weight:700;margin-top:4px;color:#ffe08a">Bugün</div>'
    sel='outline:3px solid #ff8f78;outline-offset:1px;' if n==31 else ''
    o+=f'<div style="height:54px;border-radius:14px;background:{bg};color:{col};text-align:center;font-size:15px;font-weight:700;padding-top:5px;box-sizing:border-box;{sel}">{lab}{x}</div>'
  return o
wd=''.join(f'<div style="text-align:center;font-size:13.500px;font-weight:600;color:#d3e6e9">{d}</div>' for d in ['Pt','Sa','Ça','Pe','Cu','Ct','Pz'])
page('Y4.dc.html',f'''<div style="position:absolute;left:0;top:0;width:390px;height:250px;background:linear-gradient(170deg,#173f5a,#1f7480)"><svg width="390" height="250" aria-hidden="true"><defs><radialGradient id="cg"><stop offset="0" stop-color="#ffb489" stop-opacity=".75"/><stop offset="1" stop-color="#ffb489" stop-opacity="0"/></radialGradient></defs><circle cx="330" cy="30" r="190" fill="url(#cg)"/><path d="M0 190C80 150 150 200 230 170s110-30 160-10v90H0z" fill="#fff" fill-opacity=".06"/></svg></div>
<div style="position:absolute;left:22px;right:18px;top:52px;color:#fff;display:flex;justify-content:space-between;align-items:center"><div><div style="font-size:27px;font-weight:800;letter-spacing:-.5px">Aralık 2026</div><div style="font-size:15.500px">Maaşa kadar 4 ödeme, ₺15.200</div></div><div style="display:flex;gap:8px">{"".join(f'<div style="width:42px;height:42px;border-radius:21px;background:rgba(255,255,255,.16);display:flex;align-items:center;justify-content:center">{ic(z,20)}</div>' for z in("left","right"))}</div></div>
<div style="position:absolute;left:14px;right:14px;top:126px;display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:5px">{wd}</div>
<div style="position:absolute;left:10px;right:10px;top:150px;background:#eef3f3;border-radius:22px;padding:9px;{SH}"><div style="display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:5px">{cal()}</div></div>
<div style="position:absolute;left:14px;right:14px;top:524px"><div style="display:flex;gap:16px;justify-content:center;font-size:14px;color:#41606a">{''.join(f'<span style="display:flex;align-items:center;gap:6px"><span style="width:14px;height:14px;border-radius:5px;background:{c}"></span>{t}</span>' for c,t in (('#bfdfe0','Payının içinde'),('#ffcdbf','Payını aştın'),('#ffc24d','Maaş')))}</div>{h('31 Aralık, Perşembe','')}{card(row('card','Kart ödemesi','Mavi kart, sabit tutar','₺12.000',True)+'<div style="display:flex;border-top:1px solid #edf2f2;font-size:15.500px"><div style="flex:1;padding:12px 16px">O akşam kalan<br><b style="font-size:20px">₺8.900</b></div><div style="flex:1;padding:12px 16px;border-left:1px solid #edf2f2">Günlük payın<br><b style="font-size:20px">₺1.250</b></div></div>')}</div>{nav("Takvim")}''')
# ---- analiz: birikerek yükselen katmanlar
cats=[('Kira','house','#5b4a86',18000,0),('Market','cart','#1f8a80',11400,-600),('Yeme içme','food','#ff8f78',8200,2300),('Faturalar','bolt','#ffc24d',5600,150),('Ulaşım','bus','#4a90c2',4100,-300),('Diğer','bag','#d9688f',3900,400)]
import random;random.seed(4)
cum=[]
for n,_,_,t,_ in cats:
  if n=='Kira':v=[t if d>=3 else 0 for d in range(1,26)]
  elif n=='Faturalar':v=[(0 if d<9 else 2300 if d<16 else 5600) for d in range(1,26)]
  else:
    w=[.5+random.random()*(2 if d%7 in(5,6) else 1) for d in range(1,26)];s=sum(w);a=0;v=[]
    for z in w:a+=z;v.append(t*a/s)
  cum.append(v)
W=358;AH=190
def ax(d):return round((d-1)/30*W,1)
def ay(v):return round(AH-v/60000*AH,1)
base=[0]*25;ar=''
for (n,_,c,_,_),v in zip(cats,cum):
  up=[a+b for a,b in zip(base,v)]
  ar+='<path d="M'+' L'.join(f'{ax(i+1)} {ay(u)}' for i,u in enumerate(up))+' L'+' L'.join(f'{ax(i+1)} {ay(base[i])}' for i in range(24,-1,-1))+f'z" fill="{c}" stroke="#fff" stroke-width="1.500" stroke-linejoin="round"/>';base=up
assert round(base[-1])==51200
lst=''.join(row(i,n,(f'Geçen aydan {tr(abs(x))} '+('fazla' if x>0 else 'az')) if x else 'Geçen ayla aynı',tr(t),k==0,f'<div style="height:7px;border-radius:4px;background:#edf2f2;margin-top:7px"><div style="height:7px;border-radius:4px;width:{round(t/180)}%;background:{c}"></div></div>') for k,(n,i,c,t,x) in enumerate([cats[2],cats[0],cats[1],cats[3]]))
page('Y5.dc.html',f'''<div style="padding:54px 16px 0"><div style="display:flex;justify-content:space-between;align-items:center;padding:0 4px"><h1 style="margin:0;font-size:29px;font-weight:800;letter-spacing:-.6px">Analiz</h1><div style="display:flex;background:#dbe7e8;border-radius:19px;padding:3px;font-size:15px;font-weight:700">{"".join(f'<div style="padding:7px 14px;border-radius:16px;{"background:#fff;box-shadow:0 2px 6px rgba(13,54,64,.15)" if t=="Ay" else "color:#41606a"}">{t}</div>' for t in("Gün","Hafta","Ay"))}</div></div>
<div style="margin-top:16px">{card(f'<div style="padding:16px 18px 0;display:flex;justify-content:space-between"><div><div style="font-size:15px;color:#4b6870">Aralık’ta harcadın</div><div style="font-size:38px;font-weight:800;letter-spacing:-1.200px;line-height:1.100">₺51.200</div></div><div style="text-align:right"><div style="font-size:15px;color:#4b6870">Gelen ₺80.000</div><div style="font-size:19px;font-weight:800;color:#0d6b4c;margin-top:5px">₺28.800 kaldı</div></div></div><svg width="358" height="222" viewBox="0 0 358 222" style="display:block;margin-top:8px;border-radius:0 0 24px 24px" role="img" aria-label="Ay boyunca biriken harcama"><path d="M0 {ay(20000)}H358M0 {ay(40000)}H358" stroke="#e3ebec"/>{ar}<line x1="{ax(25)}" x2="{ax(25)}" y1="{ay(51200)}" y2="190" stroke="{INK}" stroke-width="2"/><circle cx="{ax(25)}" cy="{ay(51200)}" r="6" fill="#fff" stroke="{INK}" stroke-width="3"/><g font-size="13" fill="#4b6870" font-family="Sofia Sans,sans-serif"><text x="{ax(25)+9}" y="{ay(20000)-5}">₺20 bin</text><text x="{ax(25)+9}" y="{ay(40000)-5}">₺40 bin</text><text x="10" y="210">1 Ara</text><text x="{ax(13)}" y="210">13</text><text x="{ax(25)}" y="210" text-anchor="middle" font-weight="700">Bugün</text></g></svg>')}</div>
<div style="margin-top:14px;border-radius:22px;padding:15px 17px;background:linear-gradient(120deg,#ff9c86,#ffc27a);display:flex;gap:13px;align-items:center"><div style="flex:1;font-size:16px;line-height:1.350"><b>Yeme içme bu hızla ay sonunda ₺10.200 olur.</b><br>Kasım’dan şimdiden ₺2.300 fazla.</div>{ic('right',22)}</div>
{h('Nereye gitti','6 tür')}{card(lst)}</div>{nav("Analiz")}''')
# ---- harcama ekle
keys=''.join(f'<div style="height:50px;display:flex;align-items:center;justify-content:center;font-size:25px;font-weight:600;background:#fff;border-radius:15px;box-shadow:0 1px 2px rgba(13,54,64,.12)">{k}</div>' for k in ['1','2','3','4','5','6','7','8','9',',','0','⌫'])
def pill(t,on,i=None):return f'<div style="flex:none;display:flex;align-items:center;gap:7px;height:42px;padding:0 15px;border-radius:21px;font-size:15.500px;font-weight:700;{"background:"+INK+";color:#fff" if on else "background:#fff;color:"+INK}">{ic(i,18) if i else ""}{t}</div>'
page('Y6.dc.html',f'''<div style="position:absolute;inset:0;overflow:hidden">{scene(bal)}<div style="position:absolute;inset:0;background:rgba(8,32,42,.55)"></div></div>
<div style="position:absolute;left:0;right:0;bottom:0;height:716px;background:#eef3f3;border-radius:30px 30px 0 0;padding:12px 16px;box-sizing:border-box"><div style="width:40px;height:5px;border-radius:3px;background:#b9c9cc;margin:0 auto 14px"></div>
<div style="display:flex;align-items:center;gap:10px;height:54px;border-radius:18px;background:#fff;padding:0 16px;font-size:18px;font-weight:600;border:2px solid #17616e;box-sizing:border-box"><span style="flex:1">migros 450 mavi kart</span>{ic('mic',22,'#17616e')}</div>
<div style="text-align:center;margin:16px 0 14px">{f'<div style="display:inline-block">{tile("cart",56)}</div>'}<div style="font-size:60px;font-weight:800;letter-spacing:-2px;line-height:1.050;margin-top:6px"><span style="font-size:34px;vertical-align:14px">₺</span>450</div><div style="font-size:16px;color:#33535c">Market, Mavi kart. Bugün ₺800 payın kalır.</div></div>
<div style="display:flex;gap:8px;overflow:hidden;margin:0 -16px;padding:0 16px">{pill('Market',True,'cart')}{pill('Yeme içme',False,'food')}{pill('Ulaşım',False,'bus')}{pill('Alışveriş',False,'bag')}</div>
<div style="display:flex;gap:8px;overflow:hidden;margin:9px -16px 0;padding:0 16px">{pill('Mavi kart',True,'card')}{pill('Market kartı',False,'card')}{pill('Nakit',False,'coin')}</div>
<div style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:7px;margin-top:15px">{keys}</div>
<div style="margin-top:12px;height:58px;border-radius:29px;background:linear-gradient(160deg,#ffe48c,#ffc24d);display:flex;align-items:center;justify-content:center;gap:9px;font-size:19px;font-weight:800">{ic('check',22,w=2.800)}Kaydet</div></div>''')
# ---- yolum
st=[(92,640,'Faturalar güvende','Tamamlandı',1),(262,556,'İlk güvenlik payı','₺3.450 biriktirdin',1),(120,446,'Market kartını kapat','₺6.100 kaldı, Mart’ta biter',2),(268,344,'Mavi kartı kapat','₺23.400',0),(170,250,'Bir maaş önde yaşa','Son durak',0)]
nd=''
for x,y,a,b,s in st:
  f=('#ffd65c' if s else '#ffffff');k=26 if s==2 else 20
  nd+=(f'<circle cx="{x}" cy="{y}" r="36" fill="#ffd65c" fill-opacity=".3"/>' if s==2 else '')+f'<circle cx="{x}" cy="{y+4}" r="{k}" fill="#0b2f3a" fill-opacity=".25"/><circle cx="{x}" cy="{y}" r="{k}" fill="{f}" fill-opacity="{1 if s else .85}"/>'+(f'<path d="m{x-8} {y} 6 6 11-12" fill="none" stroke="{INK}" stroke-width="3.500" stroke-linecap="round" stroke-linejoin="round"/>' if s==1 else (f'<circle cx="{x}" cy="{y}" r="8" fill="{INK}"/>' if s==2 else ''))
lb=''.join(f'<div style="position:absolute;top:{y-22}px;{"left:"+str(x+40)+"px" if x<200 else "right:"+str(390-x+32)+"px;text-align:right"};{"color:#0d3640" if y<300 else "color:#fff;text-shadow:0 1px 6px rgba(11,47,58,.55)"};width:190px"><div style="font-size:17px;font-weight:800">{a}</div><div style="font-size:14.500px;font-weight:600">{b}</div></div>' for x,y,a,b,s in st)
page('Y7.dc.html',f'''<svg width="390" height="844" style="position:absolute;left:0;top:0" aria-hidden="true"><defs><linearGradient id="s7" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#173f5a"/><stop offset=".16" stop-color="#a3708c"/><stop offset=".3" stop-color="#ffb489"/></linearGradient><linearGradient id="m1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8b6585"/><stop offset="1" stop-color="#4b5f7a"/></linearGradient><linearGradient id="m2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3c6f80"/><stop offset="1" stop-color="#1f6572"/></linearGradient><linearGradient id="m3" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1f7480"/><stop offset="1" stop-color="#0b2f3a"/></linearGradient></defs><rect width="390" height="844" fill="url(#s7)"/><circle cx="316" cy="176" r="70" fill="#ffe8a8" fill-opacity=".35"/><circle cx="316" cy="176" r="36" fill="#fff3c4"/>
<path d="M-10 350 60 290 100 312 172 214 236 290 280 268 400 360V844H-10z" fill="url(#m1)"/><path d="M172 214 200 250 180 262 160 246 146 252z" fill="#fff" fill-opacity=".75"/><path d="M-10 430C60 370 130 420 200 384s130-20 200 20V844H-10z" fill="url(#m2)"/><path d="M-10 560c80-50 150 0 220-30s130-20 190 6V844H-10z" fill="url(#m3)"/>
<path d="M40 760C40 690 70 680 92 640S230 610 262 556 110 510 120 446 260 400 268 344 176 300 170 250" fill="none" stroke="#fff" stroke-opacity=".35" stroke-width="9" stroke-linecap="round"/><path d="M40 760C40 690 70 680 92 640S230 610 262 556 110 510 120 446" fill="none" stroke="#ffd65c" stroke-width="9" stroke-linecap="round"/>{nd}</svg>
<div style="position:absolute;left:22px;top:54px;right:22px;color:#fff"><h1 style="margin:0;font-size:29px;font-weight:800;letter-spacing:-.6px">Yolum</h1><div style="font-size:16px;font-weight:600">5 duraktan 2’sini geçtin</div></div>{lb}
<div style="position:absolute;left:16px;right:16px;bottom:104px">{card(f'<div style="display:flex;align-items:center;gap:13px;padding:12px 14px">{tile("card")}<div style="flex:1"><b style="font-size:16.500px">Bu maaşta ₺3.000 öde</b><div style="font-size:14.500px;color:#4b6870">Market kartı 3 ayda biter</div></div>{ic("right",20)}</div>')}</div>{nav("Yolum")}''',bg='#0b2f3a')
c=json.load(open(P+'canvas.json'))
T=['Bugün','Bugün, aşağı kaydırınca','Para yetmeyince','Takvim','Analiz','Harcama ekle','Yolum']
new={f'Y{i+1}.dc.html':{'x':i*470,'y':-1300,'w':390,'h':844,'title':t,**({'is_interactive':True} if i==0 else {})} for i,t in enumerate(T)}
c['boards']={**new,**{k:v for k,v in c['boards'].items() if k[0]!='Y'}};c['order']=list(new)+[k for k in c['order'] if k[0]!='Y']
c['notes']['t0']={'x':0,'y':-1560,'text':'Yeni: dolu ve derinlikli tasarım, alt menü geri geldi','kind':'title1','maxW':3210}
c['notes']['t1']['text']='Eski A: Ufuk';c['notes']['t2']['text']='Eski B: Takvim'
json.dump(c,open(P+'canvas.json','w'),ensure_ascii=False)
