# Saldovero 1.0 (dolu sürüm): neyi, neden yapıyoruz

Kaynak: App Store ABD, 11 rakibin son 2.206 yorumu (25 Aralık 2026). 1.151'i 1–3 yıldız.
Anahtar kelime sayımı; bir yorum birden çok konuya girebilir:
fiyat/abonelik 339, iptal/iade 210, destek 164, banka bağlantısı 145, karmaşık 103,
çökme 96, yanlış rakam 59, borç 58, elle iş 57, kayıp veri 26, ileriyi görme 26, maaş dönemi 21.

| Acı | Bizim cevap |
|---|---|
| Her harcamayı yazmak bıktırıyor | Bakiye kontrolü: tek rakam, aradaki harcamayı uygulama bulur |
| Banka bağlantısı kopuyor, rakam oynuyor | Banka yok; her rakamın hesabı ekranda |
| Uygulama ay sonunu gösteriyor, maaşı değil | Her şey maaştan maaşa |
| "Bana ne yapacağımı söylemiyor" | Tek "sıradaki adım" ve yol haritası |
| Sadece geçmişi anlatıyor | 60 günlük hesap çizgisi, en düşük nokta |
| Almadan önce bilemiyorum | "Alabilir miyim?" peşin ve taksitli |
| Karmaşık, yüz ekran | Kurulum tek sayfa; borç ve hedef sonradan |
| Geçmiş kilitleniyor, veri kayboluyor | Geçmiş hep açık; telefon yedeğine dahil |
| Yapay zekâ yanlış sınıflıyor, bankama karışmasın | Akıl telefonda çalışan kurallarla; veri çıkmaz, her öneri rakamlı |

## Kurallar (lib/engine)
1–6 planner.dart başında.
7. Günlük giderler (sigara, yol, market) gün gün düşülür.
8. Borç taksiti faturadır; borç bitince durur. Faiz gün gün işler.
9. Birikim en sondadır: fatura açığı yaratmaz, açık varsa küçülür.
10. Aynı hesapta duran birikim harcanabilir sayılmaz.
11. Bakiye kontrolünde fark, önce günlük gidere, kalanı "kontroller arasında"ya yazılır.
12. Öneriler önem sırasındadır, her biri tutar ve tarih taşır, suçlamaz.

## Kart ve ekonomist kuralları
Kart: cards.dart başında. Analiz: economist.dart başında.
Uygulama bilmediğini uydurmaz: neyle ödendiği ve kesilen ekstrenin tutarı sorulur.
Kısma önerisi: alışkanlıkta en çok yarısı, esnek giderde en çok %15; çocuk ve sağlık önerilmez.
