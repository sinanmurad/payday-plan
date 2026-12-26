"""App Store metinleri. Uygulamadaki çevirilerden ve aşağıdaki kısa metinlerden
kurulur. python3 tool/store/meta.py çalıştırınca uzunluk sınırlarını denetler."""
import json, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
SITE = 'https://sinanmurad.github.io/saldovero'
EULA = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/'
# mağaza dili -> uygulama dili (Bulgarca App Store Connect'te yok)
LOCALES = {'en-US':'en','en-GB':'en_GB','es-MX':'es','es-ES':'es','pt-BR':'pt','fr-CA':'fr','fr-FR':'fr','de-DE':'de','it':'it','nl-NL':'nl','sv':'sv','hr':'hr','el':'el','tr':'tr','ja':'ja','ko':'ko','ar-SA':'ar'}
# ad(30), alt başlık(30), anahtar kelimeler(100), giriş, abonelik cümlesi, koşullar, gizlilik, abonelik adı(30), açıklaması(45)
T = {
'en':("Saldovero: Safe to Spend","Bills & budget until payday","paycheck,planner,daily,monthly,tracker,calendar,reminder,organizer,cash,flow,spending,biweekly,debt",
 "Will your money last until payday? Type in your balance, your next payday and your bills. Saldovero shows how much you can safely spend each day, and warns you weeks before a bill comes up short.",
 "Saldovero is a monthly subscription. There is no free trial. It renews every month until you cancel in your App Store settings.","Terms of use","Privacy policy","Saldovero Monthly","Your safe-to-spend plan, renewed monthly"),
'es':("Saldovero: cuánto gastar","Pagos y gastos hasta cobrar","presupuesto,nomina,sueldo,quincena,dinero,ahorro,facturas,control,finanzas,recordatorio,renta",
 "¿Te alcanzará el dinero hasta que cobres? Escribe tu saldo, tu próximo día de cobro y tus pagos. Saldovero te dice cuánto puedes gastar cada día y te avisa semanas antes si un pago no te alcanza.",
 "Saldovero es una suscripción mensual. No hay prueba gratis. Se renueva cada mes hasta que la canceles en los ajustes del App Store.","Términos de uso","Política de privacidad","Saldovero mensual","Tu plan de gasto, renovado cada mes"),
'pt':("Saldovero: quanto gastar","Contas e gastos até o salário","orçamento,dinheiro,finanças,controle,boleto,vencimento,aluguel,lembrete,economia,calendário,renda",
 "Seu dinheiro vai durar até o salário? Digite seu saldo, o próximo pagamento e suas contas. O Saldovero mostra quanto dá para gastar por dia e avisa semanas antes se uma conta não vai fechar.",
 "O Saldovero é uma assinatura mensal. Não há teste grátis. Renova todo mês até você cancelar nos ajustes da App Store.","Termos de uso","Política de privacidade","Saldovero mensal","Seu plano de gastos, renovado todo mês"),
'fr':("Saldovero : budget paie","Factures et dépenses du mois","argent,salaire,solde,compte,loyer,échéance,finances,rappel,calendrier,suivi,épargne,quinzaine,reste",
 "Votre argent tiendra-t-il jusqu'à la paie ? Saisissez votre solde, votre prochaine paie et vos factures. Saldovero montre combien vous pouvez dépenser chaque jour et vous prévient des semaines avant qu'une facture ne passe plus.",
 "Saldovero est un abonnement mensuel. Il n'y a pas d'essai gratuit. Il se renouvelle chaque mois jusqu'à son annulation dans les réglages de l'App Store.","Conditions d'utilisation","Politique de confidentialité","Saldovero mensuel","Votre plan de dépenses, renouvelé par mois"),
'de':("Saldovero: Geld bis Zahltag","Rechnungen und Budget im Blick","gehalt,lohn,konto,ausgaben,haushaltsbuch,miete,finanzen,sparen,fällig,erinnerung,kalender,monat",
 "Reicht dein Geld bis zum Zahltag? Gib Kontostand, nächsten Zahltag und deine Rechnungen ein. Saldovero zeigt, wie viel du pro Tag ausgeben kannst, und warnt dich Wochen vorher, wenn es für eine Rechnung nicht reicht.",
 "Saldovero ist ein Monatsabo. Es gibt keine kostenlose Testphase. Es verlängert sich jeden Monat, bis du in den App-Store-Einstellungen kündigst.","Nutzungsbedingungen","Datenschutz","Saldovero monatlich","Dein Ausgabenplan, monatlich verlängert"),
'it':("Saldovero: quanto spendere","Bollette e budget a fine mese","stipendio,soldi,conto,spese,affitto,scadenze,finanze,risparmio,promemoria,calendario,entrate,paga",
 "I soldi basteranno fino allo stipendio? Scrivi il saldo, il prossimo giorno di paga e le spese fisse. Saldovero mostra quanto puoi spendere ogni giorno e ti avvisa settimane prima se una spesa non è coperta.",
 "Saldovero è un abbonamento mensile. Non c'è una prova gratuita. Si rinnova ogni mese finché non lo annulli nelle impostazioni dell'App Store.","Termini di utilizzo","Informativa sulla privacy","Saldovero mensile","Il tuo piano di spesa, rinnovato ogni mese"),
'nl':("Saldovero: tot je salaris","Rekeningen en budget op orde","geld,uitgaven,huur,loon,betaaldag,sparen,financien,herinnering,kalender,maand,overzicht,begroting",
 "Haal je het einde van de maand? Vul je saldo, je volgende betaaldag en je rekeningen in. Saldovero laat zien wat je per dag veilig kunt uitgeven en waarschuwt weken vooraf als je voor een rekening te kort komt.",
 "Saldovero is een maandabonnement. Er is geen gratis proefperiode. Het wordt elke maand verlengd tot je opzegt in de instellingen van de App Store.","Gebruiksvoorwaarden","Privacybeleid","Saldovero per maand","Je uitgavenplan, elke maand verlengd"),
'sv':("Saldovero: pengar till lön","Räkningar och budget i koll","ekonomi,utgifter,hyra,konto,spara,förfallodag,påminnelse,kalender,månad,lönedag,kvar,planera",
 "Räcker pengarna till lönen? Skriv in saldo, nästa lönedag och dina räkningar. Saldovero visar vad du kan spendera per dag och varnar flera veckor i förväg om en räkning inte går ihop.",
 "Saldovero är en månadsprenumeration. Det finns ingen gratis provperiod. Den förnyas varje månad tills du avslutar den i App Store-inställningarna.","Användarvillkor","Integritetspolicy","Saldovero månad","Din utgiftsplan, förnyas varje månad"),
'hr':("Saldovero: novac do plaće","Računi i budžet do plaće","troškovi,štednja,financije,najam,rok,podsjetnik,kalendar,mjesec,stanje,potrošnja,plan",
 "Hoće li ti novac potrajati do plaće? Upiši stanje računa, sljedeću plaću i račune. Saldovero pokazuje koliko smiješ potrošiti svaki dan i upozorava te tjednima prije ako za neki račun neće biti dovoljno.",
 "Saldovero je mjesečna pretplata. Nema besplatnog probnog razdoblja. Obnavlja se svaki mjesec dok je ne otkažeš u postavkama App Storea.","Uvjeti korištenja","Pravila privatnosti","Saldovero mjesečno","Tvoj plan potrošnje, obnavlja se mjesečno"),
'el':("Saldovero: ως τον μισθό","Λογαριασμοί και έξοδα μήνα","χρήματα,προϋπολογισμός,ενοίκιο,αποταμίευση,λήξη,υπενθύμιση,ημερολόγιο,πληρωμή,υπόλοιπο",
 "Θα φτάσουν τα χρήματα μέχρι τον μισθό; Γράψε το υπόλοιπο, την επόμενη πληρωμή και τους λογαριασμούς σου. Το Saldovero δείχνει πόσα μπορείς να ξοδεύεις την ημέρα και σε ειδοποιεί εβδομάδες πριν αν κάτι δεν βγαίνει.",
 "Το Saldovero είναι μηνιαία συνδρομή. Δεν υπάρχει δωρεάν δοκιμή. Ανανεώνεται κάθε μήνα μέχρι να την ακυρώσεις στις ρυθμίσεις του App Store.","Όροι χρήσης","Πολιτική απορρήτου","Saldovero μηνιαία","Το πλάνο εξόδων σου, με μηνιαία ανανέωση"),
'tr':("Saldovero: maaşa kadar","Fatura ve harcama planı","bütçe,para,gider,kira,borç,ödeme,takip,hatırlatma,takvim,ay sonu,tasarruf,hesap,kredi,gelir",
 "Paran maaş gününe kadar yetecek mi? Bakiyeni, sıradaki maaş gününü ve ödemelerini yaz. Saldovero her gün ne kadar harcayabileceğini gösterir, bir ödeme yetmeyecekse haftalar öncesinden uyarır.",
 "Saldovero aylık aboneliktir. Ücretsiz deneme yoktur. App Store ayarlarından iptal edene kadar her ay yenilenir.","Kullanım koşulları","Gizlilik politikası","Saldovero Aylık","Harcama planın, her ay yenilenir"),
'ja':("Saldovero：給料日まで使えるお金","支払いと予算をかんたん管理","家計簿,貯金,節約,残高,家賃,支出,お金,カレンダー,リマインダー,固定費,月末,給与,ローン,口座",
 "給料日までお金はもちますか？残高、次の給料日、支払いを入力するだけ。Saldoveroが1日に使える金額を示し、支払いが足りなくなる数週間前にお知らせします。",
 "Saldoveroは月額制です。無料トライアルはありません。App Storeの設定で解約するまで毎月自動更新されます。","利用規約","プライバシーポリシー","Saldovero 月額","1日に使える金額がわかるプラン（毎月更新）"),
'ko':("Saldovero: 월급날까지 쓸 돈","고정지출과 예산 관리","가계부,저축,잔액,월세,지출,통장,급여,달력,알림,돈관리,절약,대출,월말,생활비",
 "월급날까지 돈이 버틸까요? 잔액, 다음 월급날, 낼 돈을 입력하세요. Saldovero가 하루에 써도 되는 금액을 보여 주고, 부족해지기 몇 주 전에 알려 드려요.",
 "Saldovero는 월간 구독이에요. 무료 체험은 없어요. App Store 설정에서 해지할 때까지 매월 자동 갱신돼요.","이용 약관","개인정보 처리방침","Saldovero 월간","하루에 써도 되는 돈을 알려 주는 플랜"),
'ar':("Saldovero: حتى الراتب","الفواتير والميزانية والمصروف","راتب,مال,ادخار,إيجار,نفقات,رصيد,تذكير,تقويم,دخل,حساب,مصاريف,شهر,قرض",
 "هل يكفي مالك حتى الراتب؟ أدخل رصيدك وموعد راتبك القادم وفواتيرك. يعرض Saldovero كم يمكنك أن تنفق كل يوم، وينبهك قبل أسابيع إذا كانت فاتورة ستنقص.",
 "Saldovero اشتراك شهري. لا توجد فترة تجريبية مجانية. يتجدد كل شهر حتى تلغيه من إعدادات App Store.","شروط الاستخدام","سياسة الخصوصية","Saldovero شهري","خطة إنفاقك، تتجدد كل شهر"),
}
# İngiltere sayfası: metin aynı, aranan kelimeler İngiltere'de kullanılanlar.
T['en_GB'] = (*T['en'][:2], "wages,salary,planner,daily,monthly,tracker,calendar,reminder,organiser,spending,debt,money,cash", *T['en'][3:])
def build():
    out = {}
    for loc, lang in LOCALES.items():
        a = json.loads((ROOT / f'lib/l10n/app_{lang}.arb').read_text(encoding='utf-8'))
        name, sub, kw, intro, subs, terms, priv, pname, pdesc = T[lang]
        desc = '\n\n'.join([intro, '\n'.join([f"• {a['ecoSetting']}: {a['benefit6Body']} {a['aiLimits']}"] + [f"• {a[f'benefit{i}']}: {a[f'benefit{i}Body']}" for i in (1, 4, 5, 2, 3)]) + f"\n• {a['notifCheckTitle']}: {a['checkHint']}",
            a['privacyLine'] + ' ' + a['privacy1'] + '\n\n' + a['privacy5'], a['notAdvice'], subs,
            f"{terms}: {EULA}\n{priv}: {SITE}/privacy.html"])
        out[loc] = dict(name=name, subtitle=sub, keywords=kw, description=desc, promo=a['paywallTitle'], productName=pname, productDescription=pdesc)
    return out
if __name__ == '__main__':
    bad = 0
    for loc, m in build().items():
        for k, n in (('name',30),('subtitle',30),('keywords',100),('description',4000),('promo',170),('productName',30),('productDescription',45)):
            if len(m[k]) > n: print('UZUN', loc, k, len(m[k]), n, m[k]); bad = 1
        words = m['keywords'].split(','); taken = set((m['name'] + ' ' + m['subtitle']).lower().replace(':', '').split())
        twice = [w for w in words if words.count(w) > 1 or w.lower() in taken]
        if twice: print('TEKRAR', loc, twice)
    print('tamam' if not bad else 'hata'); sys.exit(bad)
