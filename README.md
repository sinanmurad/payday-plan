# Payday Plan (geçici ad)

Maaş gününe kadar güvenle ne harcanabileceğini gösteren, aylık abonelikli mobil uygulama.

- **Hesap kuralları:** `lib/engine/planner.dart` başında yazılı. Bütün rakamlar oradan çıkar.
- **Veri:** yalnızca telefonda. Hesap, sunucu, reklam ve takip yok.
- **Metinler:** `tool/l10n/<dil>.txt` düzenlenir, sonra `python3 tool/l10n/build.py`.
- **Simge:** `tool/icon/make_icon.py`.
- **Kontrol:** her push'ta GitHub Actions (ücretsiz). Sonuç ve ekran görüntüleri `ci-report` dalında.
- **TestFlight:** Codemagic, yalnızca elle ve onayla.

Geliştirirken aboneliği açık görmek: `flutter run --dart-define=UNLOCKED=true` (mağaza sürümünde etkisiz).
