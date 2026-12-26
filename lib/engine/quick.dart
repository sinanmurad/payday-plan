import 'cards.dart';
import 'command.dart';
import 'ledger.dart';
import 'money.dart';

/// "migros 450 göknur" → tutar, tür, kart. Her şey telefonda çalışır; emin
/// olunmayan alan boş kalır, ekranda elle seçilir.
class Quick {
  const Quick({this.amount, this.cat, this.card, this.note, this.word});
  final int? amount;
  final Cat? cat;

  /// Kartın kimliği; nakit denildiyse [Living.cash].
  final String? card;

  /// Tutar dışındaki yazı.
  final String? note;

  /// Türü öğrenilecek kelime.
  final String? word;
}

String _plain(String s) =>
    s.toLowerCase().replaceAll('i̇', 'i').replaceAll('ı', 'i');

/// Tutar mı? "450", "₺450", "450tl", "1.250,50"; "a101" değil.
final _amount = RegExp(
    r'^[^\p{L}\p{N}]*[\p{N}][\p{N}.,٫٬]*(tl|try|lira|usd|eur|euro|kr|kn|лв|円|원)?[^\p{L}\p{N}]*$',
    unicode: true);

/// Boşluksuz yazılan dillerde ("スーパー1200円") sayı kelimenin içindedir.
final _glued = RegExp(r'[\u3040-\u30ff\u4e00-\u9fff\uac00-\ud7af]');
final _digits = RegExp(r'[0-9０-９][0-9０-９.,]*');

const Map<Cat, String> _known = {
  Cat.food: 'market bakkal manav kasap firin migros bim a101 sok carrefour '
      'carrefoursa macrocenter file metro tesco sainsburys asda morrisons '
      'waitrose lidl aldi rewe edeka penny kaufland spar walmart target '
      'costco kroger safeway publix wholefoods trader groceries grocery '
      'supermarket mercadona dia eroski auchan leclerc intermarche monoprix '
      'coop conad esselunga jumbo ica willys hemkop konzum plodine '
      'supermercado oxxo soriana chedraui supermarkt mercado feira spesa '
      'boodschappen matvaror namirnice supermarche courses '
      'σουπερμαρκετ σκλαβενιτης μασουτης супермаркет магазин храна билла '
      'кауфланд スーパー イオン 食料品 コンビニ セブン ローソン 마트 이마트 '
      '편의점 장보기 بقالة سوبرماركت كارفور بنده لولو '
      'food meal meals essen lebensmittel eten hrana nourriture cibo '
      '食費 식비 طعام',
  Cat.transport: 'benzin mazot yakit taksi otobus metrobus dolmus otopark '
      'akbil istanbulkart uber bolt lyft taxi gas fuel petrol parking bus '
      'train tren shell bp opet petrol_ofisi po total esso texaco chevron '
      'aral db sncf renfe gasolina tankstelle bilet gasolinera essence '
      'carburant metro_bileti benzina tren autobus treno benzine trein bensin '
      'gorivo gorivo_ina ina βενζινη ταξι λεωφορειο μετρο бензин такси автобус '
      '電車 バス タクシー ガソリン 버스 지하철 택시 주유 بنزين تاكسي كريم اوبر',
  Cat.eatingOut: 'yemek kahve kahvalti lokanta restoran restaurant doner kebap '
      'pizza burger starbucks mcdonalds kfc subway dominos popeyes yemeksepeti '
      'getir trendyolyemek deliveroo doordash ubereats grubhub coffee cafe '
      'kafe lunch dinner breakfast bar pub costa greggs nero dunkin kaffee '
      'kavarna kava caffe ristorante restaurante koffie kaffe lunch_ut '
      'ristorante pranzo cena almuerzo comida dejeuner mittagessen '
      'καφες εστιατοριο φαγητο кафе кафене ресторант обяд コーヒー カフェ '
      'ランチ 外食 ラーメン 커피 카페 점심 저녁 배달 قهوة مطعم غداء عشاء',
  Cat.smoking: 'sigara tutun tekel cigarettes tobacco vape marlboro parliament '
      'winston zigaretten tabac tabaco sigarette',
  Cat.kids: 'okul kres bez mama harclik oyuncak school nursery diapers nappies '
      'toys kita',
  Cat.health: 'eczane ilac doktor hastane disci pharmacy doctor dentist '
      'apotheke farmacia pharmacie apotek gym spor ljekarna apotheek arzt '
      'φαρμακειο γιατρος аптека лекар 薬局 病院 약국 병원 صيدلية طبيب',
  Cat.home: 'ikea koctas bauhaus mobilya tamir deterjan furniture homedepot '
      'lowes leroy',
  Cat.clothes: 'zara lcw lcwaikiki koton defacto mavi hm primark nike adidas '
      'ayakkabi pantolon gomlek elbise shoes clothes',
  Cat.fun: 'sinema konser oyun tiyatro cinema movie concert game steam '
      'playstation xbox kino',
  Cat.subs: 'netflix spotify youtube disney icloud amazon prime blutv exxen '
      'gain hbo hulu',
};

final Map<String, Cat> _words = {
  for (final e in _known.entries)
    for (final w in e.value.split(' ')) foldText(w): e.key,
};

/// Kart adında ayırt edici olmayan kelimeler.
const _common = {
  'kredi', 'kart', 'karti', 'kartim', 'credit', 'card', 'visa', 'mastercard', //
};

/// Nakit demenin yolları.
const _cash = {
  'nakit', 'nakitle', 'pesin', 'peşin', 'cash', 'efectivo', 'dinheiro', //
  'especes', 'espèces', 'bar', 'bargeld', 'contanti', 'contant', 'kontant',
  'kontanter', 'gotovina', 'gotovinom', 'μετρητα', 'μετρητά', '現金', '현금',
  'نقدا', 'نقدًا', 'كاش',
};

/// [learned]: kullanıcının önceki seçimleri; hazır listeden önce gelir.
/// [names]: türlerin o dildeki adları.
Quick readSpend(
  String text, {
  required Money money,
  List<CreditCard> cards = const [],
  Map<String, String> learned = const {},
  Map<Cat, String> names = const {},
}) {
  int? amount;
  final rest = <String>[];
  for (final t in text.trim().split(RegExp(r'\s+'))) {
    if (t.isEmpty) continue;
    if (amount == null && _amount.hasMatch(t)) {
      final v = money.parse(t);
      if (v != null && v > 0) {
        amount = v;
        continue;
      }
    }
    if (amount == null && _glued.hasMatch(t)) {
      final n = _digits.firstMatch(t);
      final v = n == null ? null : money.parse(n[0]!);
      if (v != null && v > 0) {
        amount = v;
        final left = t.replaceFirst(RegExp('${RegExp.escape(n![0]!)}[円원]?'), '');
        if (left.isNotEmpty) rest.add(left);
        continue;
      }
    }
    rest.add(t);
  }
  if (rest.isEmpty) return Quick(amount: amount);

  final words = [
    for (final w in rest)
      _plain(w).replaceAll(RegExp(r"^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$", unicode: true), ''),
  ]..removeWhere((w) => w.isEmpty);

  String? card;
  final used = <String>{};
  for (final c in cards) {
    for (final n in _plain(c.name).split(RegExp(r'\s+'))) {
      if (n.length < 3 || _common.contains(n)) continue;
      final hit = words.where((w) => w == n || (n.length > 3 && w.startsWith(n)));
      if (hit.isEmpty) continue;
      card ??= c.id;
      used.addAll(hit);
    }
  }
  final generic = words.where(_common.contains).toSet();
  if (card == null && generic.isNotEmpty && cards.length == 1) {
    card = cards.single.id;
  }
  used.addAll(generic);
  // "bar" İngilizce mekân, Almanca nakittir: başka kelime varken nakit sayılır.
  final cash = words
      .where((w) => _cash.contains(w) && (w != 'bar' || words.length > 1))
      .toSet();
  if (card == null && cash.isNotEmpty) card = Living.cash;
  used.addAll(cash);

  Cat? cat;
  String? word;
  for (final w in words) {
    if (used.contains(w)) continue;
    word ??= w;
    final known = learned[w];
    if (known != null) {
      cat = Cat.parse(known);
      word = w;
      break;
    }
  }
  if (cat == null) {
    for (final w in words) {
      if (used.contains(w)) continue;
      final key = foldText(w.replaceAll("'", ''));
      cat = _words[key] ??
          // Bitişik yazılan dillerde kelime cümlenin içindedir.
          (_glued.hasMatch(key)
              ? _words.entries
                  .where((e) => _glued.hasMatch(e.key) && key.contains(e.key))
                  .firstOrNull
                  ?.value
              : null) ??
          names.entries
              .where((e) => _plain(e.value)
                  .split(RegExp(r'[\s,]+'))
                  .any((n) => n.length > 2 && n == w))
              .firstOrNull
              ?.key;
      if (cat != null) break;
    }
  }
  final note = rest.join(' ');
  return Quick(
    amount: amount,
    cat: cat,
    card: card,
    note: note.length > 40 ? note.substring(0, 40) : note,
    word: word != null && word.length > 1 && word.length <= 24 ? word : null,
  );
}
