# Kontrol listesi (v1)

## Bitti ve otomatik testten geçiyor
- [x] Haftalık, 2 haftalık, ayda iki kez ve aylık maaş; ay sonu ve artık yıl
- [x] Güvenle harca, açık uyarısı, önceki maaştan ayırma, geciken maaş, kaçırılan maaş günü
- [x] 3000 rastgele plan: ayrılan para faturalara gerçekten yetiyor
- [x] Kurulumda market ve yakıt sorusu
- [x] 15 dil, telefonun dilinde açılış, Arapça sağdan sola, bölgeye göre para birimi
- [x] Her dilde bütün ekranlar: normal telefon, küçük telefon + büyük yazı
- [x] Satın alma ekranı: fiyat, "ücretsiz deneme yok", yenileme, iptal, geri yükleme, koşullar, gizlilik
- [x] Abonelik yoksa ya da bitince plan ekranları kapalı
- [x] Hatırlatma metinlerinde tutar ve fatura adı yok (kilit ekranı)
- [x] Veri yalnızca telefonda; bozuk kayıt yanlış rakam göstermez; hepsini sil çalışır
- [x] Kapanmayan açık sonraki maaştan düşer, borç kaybolmaz
- [x] Maaş erken yatarsa yeni dönem doğru açılır, faturalar ayrılmış olur
- [x] Ödenmiş fatura silinince ya da değişince para geri gelmez
- [x] Fatura düzenlemek maaş takvimini ve gecikme bilgisini bozmaz
- [x] 200 sanal kullanıcı, 120 gün: banka hesabı uyarısız eksiye düşmüyor
- [x] 6 oturumda 2400 rastgele dokunuş: hata yok
- [x] Android yayın paketi açılıp incelendi: sır yok, fazladan izin yok, yedekleme kapalı
- [x] Abonelik doğrudan Apple'dan, imzası telefonda doğrulanır; aracı firma ve anahtar yok
- [x] Repoda anahtar ya da şifre yok; geliştirici kilidi mağaza sürümünde etkisiz

## Gerçek telefonda denenecek (otomatik testle görülemez)
- [ ] iOS derlemesi (Codemagic, onayla)
- [ ] Gerçek satın alma, iptal ve geri yükleme (App Store sandbox)
- [ ] Bildirimlerin zamanında gelmesi
- [ ] Türkçe metinlerin smd tarafından okunması

## Mağazadan önce
- [ ] Saldovero adının onayı (com.saldovero.app paket kimliği ilk yüklemeden sonra değişmez)
- [ ] App Store Connect'te aylık abonelik, 5,99 USD, deneme yok; 18+ yaş sınırı
- [ ] Gizlilik politikası için herkese açık web sayfası
- [ ] Diğer dillerin ana dili konuşan birine okutulması
- [ ] İlk ülkeler AB dışında (adres konusu çözülene kadar)

## Tam sürüm (25 Aralık 2026, smd'nin geri bildirimi üzerine)
- [x] İnceleme geri çekildi; smd "hatasız" demeden yeniden gönderilmez
- [x] Günlük giderler gün gün düşer, tek fatura gibi sayılmaz
- [x] Kalan para sonraki maaşa taşınır; en düşük nokta grafiği
- [x] Bakiye kontrolü: tek rakamdan harcanan bulunur
- [x] Alabilir miyim: peşin ve taksitli
- [x] Yolum: adımlar, borç bitiş tarihi, birikim, sıradaki tek öneri
- [x] Geçmiş: dönem dönem nereye gitti
- [x] Analiz telefonda çalışır; veri dışarı çıkmaz
- [x] Ücretsiz kontrol 6cf07c4: bütün testler, 15 dil, Android paketi temiz
- [ ] smd'nin telefonda denemesi ve onayı
- [ ] Onaydan sonra: mağaza metni ve yeni görseller, derlemeyi bağla, incelemeye gönder
- [ ] Sonraya: ana ekran widget'ı, yedek/dışa aktarma, eşle paylaşma

## Kredi kartı ve ay analizi (25 Aralık 2026, smd'nin ikinci denemesi)
- [x] "Neyle ödüyorsun?" sorulmadan kurulum bitmez; eski kayıtta Bugün ekranında ilk sırada
- [x] Kartla ödenen gider ve fatura hesaptan ayrıca düşmez, kart ödemesi günü çıkar
- [x] Kesilmiş ekstre kesin, kesilmemiş ekstre temkinli tahmin; kesilince tutarı sorulur
- [x] Bir kısmı ödenen kartta kalan faiziyle devreder, borç büyüyorsa söylenir
- [x] Kartla peşin ve taksitli alışveriş doğru ekstreye girer
- [x] Ay analizi: aylık açık / tarih sorunu / kart borcu / ince / iyi
- [x] Her ay açık varsa ödeme kaydırma önerilmez; hangi gider ne kadar kısılır yazılır
- [x] smd'nin kendi rakamları test olarak kayıtlı (nakit ve kart hali)
- [x] 120 sanal kart kullanıcısı, 200 gün: uyarısız eksiye düşmedi
- [x] Ücretsiz kontrol 9b92454: bütün testler, 15 dil, Android paketi temiz
- [ ] iPhone derlemesi (smd'nin onayıyla) ve telefonda deneme

## Gün / Hafta / Ay analizi ve sadeleşme (25 Aralık 2026, smd'nin üçüncü denemesi)
- [x] Analiz sekmesi: gün, hafta, ay; giden, gelen, kalan; tür tür tutar ve yüzde
- [x] Kart ödemesi içindeki yazılı giderler ikinci kez eklenmez
- [x] Kesin ve tahmini ayrı; yazılan harcama tahminin yerine geçer
- [x] Ödenen her fatura deftere yazılır; sonradan silinse de geçmişte kalır
- [x] Kart rakamı her ekranda aynı (22.205 / 22.630 farkı kalktı)
- [x] Bugün ekranı kısaldı, kafa karıştıran kart uyarısı kalktı
- [x] Kayıt bozulursa önceki sağlam kayıt açılır
- [ ] smd'nin telefonda denemesi

## Durma noktası
Yayından 90 gün sonra 50 ödeyenden azsa bırak.

## Yayın durumu (24 Aralık 2026)
- [x] com.saldovero.app paket kimliği Apple'da kayıtlı
- [x] App Store dağıtım profili, hesaptaki smd_dagitim sertifikasıyla
- [x] iPhone derlemesi: testler, derleme ve imza başarılı (Codemagic, 1.0.0)
- [x] App Store Connect kaydı: 6851854127, "Saldovero: Safe to Spend"
- [x] Destek ve gizlilik sayfası: https://sinanmurad.github.io/saldovero/
- [x] Abonelik 5,99 USD/ay, denemesiz; 143 ülke satışta, AB kapalı
- [x] 16 mağaza dili metin ve görselleri, 18+, "Veri toplanmıyor" etiketi
- [x] Derleme 29969080 TestFlight'ta ve sürüme bağlı
- [x] 25 Aralık 2026 00:01 incelemeye gönderildi, aynı gece geri çekildi
- [ ] Gerçek telefonda satın alma, geri yükleme ve bildirim denemesi (yayın düğmesinden önce)
- [ ] saldovero.com ve sosyal hesaplar (smd)

## Kart limiti ve değişen maaş (25 Aralık 2026, smd'nin üçüncü denemesi)
- [x] Kart ödemesi yazılan ekstredir; karta yazılı gider ve fatura onu büyütmez
- [x] "Ödedim" deyince hangi kart olduğu sorulur; tutar maaştan değil o kartın limitinden düşer, geri alınabilir
- [x] Kart ödenince limit bir kez geri açılır
- [x] Aynı ödeme hem kart hem fatura yazılmışsa uyarı ve tek dokunuşla düzeltme
- [x] Maaş: en düşük tutarla plan; tek maaş ya da zam değiştirilebilir; maaş günü yatan tutar sorulur
- [x] Yazılı kart giderleri ekstreleri aşıyorsa fark açıkça yazılır

## Uluslararası eksikler (25 Aralık 2026, araştırma raporundan)
- [x] Birden çok gelir: eş maaşı, ek iş, yıllık ikramiye; gelmeden harcanabilir sayılmaz, "geldi mi?" sorulur
- [x] 4 haftada bir maaş; hafta sonuna gelen maaş önceki ya da sonraki iş gününe kayar; ayın son iş günü
- [x] Suudi Arabistan ve benzeri ülkelerde hafta sonu cuma-cumartesi
- [x] Yedek dosyası kaydet / geri yükle; bozuk dosya hiçbir şeyi değiştirmez
- [x] Zaten vardı: tamamı ödenen kart, sağdan sola Arapça, kuruşsuz yen ve won, sonuç gösterildikten sonra ödeme ekranı
- [x] Resmî tatiller: ülke tablosu 2026-2035, bölgesel tatiller yok, dinî günler tahminî
- [x] Yıllık abonelik uygulamada hazır; mağazada ürün açılınca kendiliğinden görünür
- [ ] Mağazada: ülkeye göre fiyat, yıllık plan kararı, AB adresi

## Yeni tasarım (25 Aralık 2026, smd A'yı seçti, B'yi takvim olarak ekletti)
- [x] Bugün: ufuk; tek rakam, kaydırınca o günün kalanı; yetmeyince gri gökyüzü
- [x] Takvim: maaş, ödeme, paranın yetmediği günler; güne dokununca ödeme ve maaş değişikliği
- [x] Yazarak ya da klavye mikrofonuyla harcama; tür ve kart anlaşılır, seçim öğrenilir
- [x] Ay: kenardan kenara katmanlar; sekmeler kalktı
- [x] TestFlight build'i GitHub'dan (`testflight` dalı)
- [ ] Üç soruluk kurulum, ana ekran widget'ı, yeni renkte uygulama simgesi
- [ ] Mağaza görselleri yeni tasarımla yenilenecek

## Dolu tasarım (25 Aralık 2026 akşamı, smd onayladı)
- [x] Alt menü geri: Bugün, Takvim, +, Analiz, Yolum
- [x] Bugün: saate göre gökyüzü, fatura simgeleri, para yetmeyince fırtına
- [x] Kartlar gerçek kart gibi, son 7 gün, üç hızlı düğme
- [x] Takvim: ay görünümü, payını aşan günler, seçilen günün ödemeleri
- [x] Analiz: ay boyunca biriken katmanlar; Yolum: dağ patikası
- [x] Harcama: yazı + tuş takımı; ₺ işareti bütün kalınlıklarda
- [ ] smd gerçek ekranı onaylayınca TestFlight (GitHub)
- [ ] Yapay zeka ekonomist: smd kararı bekleniyor (veri izni, Groq anahtarı, sunucu)
- [x] Üç soruluk kurulum
- [ ] Widget, yeni simge, mağaza görselleri

## Kart mantığı (25 Aralık 2026 gece, smd'nin test bulgusu)
- [x] Limiti yetmeyen kartla ödeme ve harcama kaydedilmez
- [x] Yazılan limitin içinde olan geçmiş fatura ikinci kez düşmez; elle de işaretlenir
- [x] Limit tek rakamla düzeltilir; eksiye düşmüş kart Bugün ekranında sorulur
- [x] "Yolum" kalktı, yerine "Kartlar": maaş, karta giden, kalan; kart kart limit

## Tek kapı (26 Aralık 2026, smd'nin tarifi)
- [x] + : bütün giderlerin kapısı (harcama, ödeme, kart, borç, günlük gider, birikim, bakiye)
- [x] Üstte tek "Gelir" düğmesi: bugün geldi, maaşım artık bu, düzenli gelir
- [x] Yazarak ekle, sil, değiştir, ödendi, maaş, bakiye, limit; dokunmadan hiçbir şey yapılmaz, geri alınır
- [x] 15 dilin kelimeleri; market, ulaşım, yemek, eczane sözlükleri genişledi
- [ ] Serbest cümle ve yorum için yapay zeka (Groq), smd kararı bekleniyor

## Ekonomist (26 Aralık 2026 gece)
- [x] Sunucu: Apple imzalı abonelik kanıtı, kişi başı 40 ve toplam 4000 soru/gün, içerik kaydı yok, RLS açık
- [x] Doğrulayıcı 9 senaryo: sahte kök, süresi geçmiş, iade, başka uygulama, değiştirilmiş belge reddedilir
- [x] Açık izin ekranı; izin yoksa hiçbir şey gitmez; Ayarlar'dan kapanır
- [x] Ad ve not gitmez, kayıtlar kodla anılır; rakamı uygulama hesaplar
- [x] Öneriler dokununca yapılır, geri alınır; eksik ya da yapılamayan öneri atılır
- [x] 15 dil, gizlilik metinleri; yeni uygulama simgesi
- [ ] GROQ_API_KEY girilecek (smd), Groq'ta Zero Data Retention açılacak
- [ ] Gerçek telefonda uçtan uca deneme, cevap kalitesi
- [ ] Mağaza: gizlilik sayfası, App Privacy cevapları, görseller ve metinler

## Ekonomist ikinci tur (26 Aralık 2026)
- [x] Bulgular ve alım kararı kodda; model yalnızca anlatır; denetim uydurma rakamı, ters kararı, borç önerisini durdurur
- [x] Asıl model Qwen 3.8 27B (Groq preview), yedek GPT-OSS 120B
- [x] Gerçek modelle 17 uydurma soru, 5 dil; hatalar koda kural olarak girdi
- [x] Klavye, ufuk tarihi: kodda ve testte hazır, build bekliyor (GitHub hakkı 1 Ocak)
- [ ] Yayından önce Groq ücretli plan; kullanıcının telefonunda gerçek deneme

## Ekonomist üçüncü tur (26 Aralık 2026 öğle)
- [x] "Ay sonunda kalacak" yanlışı: maaştan kalan para yazılmamış harcamaların parasıdır, birikim denmez
- [x] Kişisel bulgular: günlük yaşam, maaşa kadar, maaştan sonra, kör nokta, alışkanlık, birikim
- [x] Ana ekranda kart; günde bir kez kişiye özel söz; izin metni yenilendi, izin yeniden istenir
- [x] Alışkanlık analizi telefonda (lib/engine/habits.dart)
- [x] Derlendi, testler geçti (26 Aralık 14:02)

## Ekonomistin zekâsı (26 Aralık 2026, yalnızca sunucu, sürüm 16; build gerekmez)
- [x] Planlayıcı → kodla hesap (calc.ts) → düşünen model → rakam denetimi → mantık denetçisi
- [x] Gerçek modelle birikim, kısma, günlük harcama, zam, 6 ay sonrası, erken kredi, asgari ödeme, kayıt komutları denendi
- [ ] Yayından önce: soru başı ~7.500 token; ücretli Groq planı ve günlük 40 soru sınırı yeniden hesaplanacak

## Sohbetler (26 Aralık 2026, uygulama tarafı 1 Ocak build'inde)
- [x] Eski yukarıda, yeni altta; soru balonu sağda
- [x] Kayıtlı ayrı sohbetler: yeni, aç, ad değiştir, sil; en çok 50 sohbet, yalnızca telefonda
- [x] Sohbet bağlama (en çok 3); bağlam 2 sorudan 8 soruya çıktı; eski kodlar bugünkü kayda çevrilir
- [x] İzin ve gizlilik metni: önceki mesajların da gittiği yazıldı (15 dil)
- [x] 198 test geçti, TestFlight'a yüklendi (26 Aralık 14:05); smd'nin telefonda denemesi bekleniyor
- [ ] SITE/privacy.html: sohbetler ve önceki mesajlar eklenecek

## Telefonda bulunanlar (26 Aralık 2026 14:47)
- [x] Ödeme formunda "Her gün" yok → eklendi, günlük gidere geçer (kurulumda ve düzenlemede de)
- [x] Yapay zekanın yemek/yol/sigara önerisi fatura formu yerine günlük gider açar
- [x] "her gün yemek 300" yazınca günlük gider önerilir (15 dil); "günde 700 ... maaşa" maaş sanılmaz
- [x] Klavye açılınca son mesaj yazı kutusunun üstünde kalır
- [ ] smd'nin telefonda denemesi

## Sohbetten yönetim (26 Aralık 2026 15:22)
- [x] "onaylıyorum / evet / vazgeç / geri al" telefonda işlenir, yapay zekaya gitmez (15 dil)
- [x] Kayıt olmadan "yazıldı" denmez (sunucu denetimi + telefon)
- [x] Sonuç planla aynı anda: yeni rakam ya da kart açıklaması, Geri al
- [x] Sohbetten: günlük gider, harcama, hedef, birikim, borç formu, tutar değiştirme, silme, maaş, bakiye, limit
- [x] Ana ekrandaki söz plan değişince yenilenir (günde en çok 4)
- [x] Kartla ödenen günlük tutar hesaptan düşmüş gibi anlatılmaz
- [x] Yan menü: yeni, arama, gün grupları, ad, sil; mesajı ve sohbeti kopyala / paylaş
- [x] Türkiye 99,99 TL (mağazada 399,99 idi), canlıda günde 10 soru; TestFlight 40
- [ ] Diğer ülkeler: Duet araştırması bekleniyor

## Yayın (26 Aralık 2026 18:12)
- [x] 10 ülke: ABD, İngiltere, Kanada, Avustralya, Türkiye, İsviçre, S. Arabistan, BAE, Brezilya, Meksika; fiyatlar mağazadan okunarak doğrulandı
- [x] Soru hakkı: TR 10/gün 100/ay, BR-MX 20/200, diğer 30/300, herkes toplam 1000/gün; sınır ödeme ekranında yazar
- [x] Gizlilik: uygulama içi (15 dil), web sayfası, App Privacy (finans, sohbet: kimliğe bağlı değil; satın alma: bağlı; takip yok)
- [x] Mağaza: 16 yerelleştirme, 6'şar yeni görsel, inceleme notu; Meksika tutar biçimi "$1,296"
- [x] Saldırı denemesi: kanıtsız, sahte imza, deneme kapısı, büyük gövde, doğrudan tablo: hepsi reddedildi
- [x] Build 29971620 + abonelik incelemeye gönderildi; yayın elle
- [ ] YAYINA BASMADAN: Groq ücretli plan (ücretsizde bütün kullanıcılara günde ~30-40 soru), depo private
- [ ] 31 Mart 2027: ödeyen < 50 ise yeni ülke yok, ödeme ekranı ve fiyat değişir

## 1.0.1 hazırlığı (26 Aralık 2026 21:45, smd onayı: "onay gelince tek seferde")
- [x] ABD kelimeleri: daily, monthly, organizer, debt girdi; money, due, rent, expense, left çıktı (99/100)
- [x] İngiltere sayfası (en-GB): wages, salary, organiser…; 6 poundlu görsel
- [x] Uygulamada İngiliz İngilizcesi: payday/pay, "15 Jan"; GB, IE, AU, NZ, ZA, AE, SA, IN, SG, HK, MY
- [x] Ekonomist poundlu planda "paycheck" demez (yalnızca sunucu)
- [x] `asc.py listing`: yalnızca sürüm no, metin, görsel; incelemedeyken kendini durdurur
- [ ] Apple 1.0.0'ı onaylayınca: smd'nin bulduğu hatalar → main → testflight dalı → smd testi → 1.0.0'ı geri çek → `asc.py listing` + `attach` → incelemeye gönder (en geç 11 Ocak 2027) → 18 Ocak yayın
- [x] 1.0.1 TestFlight'a yüklendi (26 Aralık 22:30). M işlemcili Mac'ler dolu olduğundan Intel Mac kullanılıyor (macos-26-intel, ~15 dk)
- [ ] Nisan 2027'den sonraki sürümler iOS 27 SDK ile derlenmeli (Apple uyarısı)

## Tek seferlik harcama (26 Aralık 2026 22:43, smd buldu)
- [x] "yemek 1000 nakit" günlük gideri değiştirmez, bugünkü harcama olur; "her gün" denirse günlük (sunucu 26, gerçek modelle denendi)
- [x] Nakit / kart söylenince karta ve kayda geçer; + ekranında da "nakit" tanınır (uygulama, 1.0.1 ikinci build)

## Çift kayıt (26 Aralık 2026 23:53, smd'nin ekranında görüldü)
- [x] "geri al nakite çevir" ikinci harcama açıyordu → bugünkü harcamalar S1, S2 koduyla gider; değiştirilir, nakde/karta çevrilir, silinir (sunucu 28)
- [x] "yemek harcamasını sil" günlük gideri değil bugünkü harcamayı siler

## Analiz satırları (27 Aralık 2026 00:40, smd buldu)
- [x] Günlük gider satırı açılınca hangi gider, ne sıklıkta, ne kadar yazar; bakiye kontrolünde bulunan da görünür
- [x] Test: her satırın içi toplam tutarı eksiksiz açıklar

## Tek seferlik harcama (27 Aralık 2026 08:07, smd: "her gün kahve içmiyorum", düzeltmeyi 1 saat aradı)
- [x] "Gider ekle" formunda "Tek sefer" baştan seçili; yanlış yazılan günlük gider tek sefere çevrilir
- [x] Tür addan anlaşılır ("Kahve" → Dışarıda yemek, kahve)
- [x] Ana ekranda "Son harcamaların" ve "Düzenli giderlerin": dokununca değişir, silinir
- [x] Analiz'deki satırlar da dokununca aynı formu açar
- [x] 15 dil; baştan sona test

## Yapay zekanın yanlış hesabı (28 Aralık 2026 01:05, smd: "3 dk'da nefret ettirdi")
- [x] Kök neden: "güvenle harca"nın dökümü yapay zekaya gitmiyordu; eksik kalemle toplam uyduruyordu
- [x] Döküm telefonda hesaplanır (`Plan.freeParts`); 3000 rastgele planda kuruşu kuruşuna tutar (test)
- [x] Sohbette ve ana ekrandaki büyük rakama dokununca aynı hesap satır satır görünür; yapay zeka toplama yapmaz
- [x] Sunucu tutmayan ya da eksik kalemli hesabı kullanıcıya göndermez (sunucu 30)
- [x] "yanlış", "???" denince özür ve tekrar yok: hesap gösterilir, hangi satırın yanlış olduğu sorulur

## Hesap ve yapay zeka yeniden yazıldı (28 Aralık 2026 12:31, smd onayı: "başla")
- [x] 1 Harcama serbest paradan düşer, adı günlük giderle aynı olsa da ("içinden" ancak seçilirse)
- [x] 2 Sonradan eklenen/değişen gider geçmiş günler için düşmez
- [x] 3 Silinen gider iz bırakmaz; her giderin payı ayrı
- [x] 4 Hesaptaki para tek: ana ekran, manzara, bakiye formu, yapay zeka (`Plan.inAccount`)
- [x] 5 Hesap kartında gün sayısı ve tutar aynı döneme ait
- [x] 6 Ana ekrandaki sözün rakamları her çizimde yenilenir; plan değiştiyse eski söz gizlenir
- [x] 7 Ödenen faturanın günü değişince aynı ay ikinci kez gelmez
- [x] 8, 9 Yapay zeka rakam yazamaz; adını yazar, rakamı telefon koyar; anlamı denetlenir (`talk.dart`, `server/saldo`)
- [x] 10 Kusurlu cevap gönderilmez; uygulama kendi hesabını gösterir
- [x] 11 Eski sohbetteki rakamlar gönderilmez
- [x] 12 Tarih para sanılmaz: istek ayrı adımda anlaşılır
- [x] 13 İki haftalık maaşta aylık giderle kıyas yok; sıradaki maaş dönemi plandan
- [x] 14 Tek seferlik ve geciken maaş doğru gider
- [x] Senkron testi: 250 kişi, 12.000 rastgele işlem (`test/sync_test.dart`)
- [ ] Eski `economist` sunucusu 1.0.0 mağazadan kalkana kadar silinmez

## Boş plan (28 Aralık 2026 14:01, smd buldu)
- [x] Kartlar ekranında koyu alan içeriğe göre uzar, "Kredi kartları" başlığı kesilmez
- [x] Güvenlik payının hedefi "0,01" değil; giderler yazıldıkça bir aylık gidere göre kendisi değişir
- [x] Hiç gider yokken "Yolundasın" denmez, gider eklemesi istenir
