import 'day.dart';
import 'ledger.dart';
import 'money.dart';

/// Yazılan cümleden ne istendiği anlaşılır. Hiçbir şey kendiliğinden
/// yapılmaz: ekranda öneri olarak çıkar, dokununca olur.
enum CommandKind {
  remove, paid, change, open, addBill, salary, income, balance, limit, //
  addLiving, spend, addGoal, saveToGoal, addDebt,
  todayCost, // günlük gider yalnızca bugün farklı tuttu
}

enum ItemKind { bill, card, income, debt, living, goal, spend }

/// Yazıda adı geçebilecek kayıt.
class Item {
  const Item(this.kind, this.id, this.name);
  final ItemKind kind;
  final String id;
  final String name;
}

class Command {
  const Command(this.kind,
      {this.item, this.amount, this.day, this.name, this.daily = false, this.every, this.pay});
  final CommandKind kind;
  final Item? item;
  final int? amount;

  /// Ayın kaçı.
  final int? day;

  /// Yeni ödemenin adı.
  final String? name;

  /// "Her gün 300 yemek": fatura değil, günlük gider.
  final bool daily;

  /// Günlük giderin birimi.
  final Every? every;

  /// Neyle ödendiği söylendiyse: [Living.cash] ya da kartın kimliği.
  final String? pay;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        if (item case final Item i) 'item': [i.kind.name, i.id, i.name],
        'amount': ?amount,
        'day': ?day,
        'name': ?name,
        if (daily) 'daily': true,
        if (every != null) 'every': every!.name,
        'pay': ?pay,
      };

  static Command? parse(Object? j) {
    if (j is! Map) return null;
    final kind = CommandKind.values.asNameMap()[j['kind']];
    if (kind == null) return null;
    Item? item;
    if (j['item'] case [final String k, final String id, final String name]) {
      final type = ItemKind.values.asNameMap()[k];
      if (type != null) item = Item(type, id, name);
    }
    final amount = j['amount'];
    final day = j['day'];
    final name = j['name'];
    return Command(
      kind,
      item: item,
      amount: amount is int &&
              (amount > 0 || amount == 0 && kind == CommandKind.todayCost)
          ? amount
          : null,
      day: day is int && day >= 1 && day <= 31 ? day : null,
      name: name is String ? name : null,
      daily: j['daily'] == true,
      every: Every.values.asNameMap()[j['every']],
      pay: j['pay'] is String ? j['pay'] as String : null,
    );
  }
}

/// Sıra: sil, ödendi, maaş, geldi, bakiye, limit, her ay/ekle.
const Map<String, List<String>> _words = {
  'en': ['delete remove cancel erase', 'paid', 'salary wage paycheck payday', 'received came got income', 'balance account', 'limit', 'every each monthly month on the add bill due of'],
  'tr': ['sil kaldir cikar iptal', 'odedim odendi odedik yatirdim', 'maas maasim', 'geldi yatti gelir aldim', 'bakiye bakiyem hesabimda hesapta hesap', 'limit limiti', 'her ay ayin aylik ekle fatura faturasi odeme gunu yeni'],
  'de': ['loschen losche entfernen entferne', 'bezahlt', 'gehalt lohn', 'erhalten bekommen einnahme', 'kontostand konto', 'rahmen limit', 'jeden monat monatlich am hinzufugen rechnung'],
  'es': ['borrar borra eliminar elimina quitar quita', 'pagado pague pagada', 'sueldo salario nomina', 'recibi ingreso cobre', 'saldo cuenta', 'limite', 'cada mes mensual el dia anadir recibo factura'],
  'pt': ['apagar apaga excluir remover remova', 'paguei pago paga', 'salario', 'recebi entrou receita', 'saldo conta', 'limite', 'todo mes mensal dia adicionar fatura boleto'],
  'fr': ['supprimer supprime effacer enlever', 'paye payee', 'salaire paie', 'recu revenu', 'solde compte', 'plafond limite', 'chaque mois mensuel le ajouter facture'],
  'it': ['elimina eliminare cancella rimuovi togli', 'pagato pagata', 'stipendio', 'ricevuto entrata', 'saldo conto', 'limite', 'ogni mese mensile il giorno aggiungi bolletta'],
  'nl': ['verwijder verwijderen wissen', 'betaald', 'salaris loon', 'ontvangen inkomsten', 'saldo rekening', 'limiet', 'elke maand maandelijks op de toevoegen'],
  'sv': ['ta_bort radera', 'betalt betald', 'lon', 'fick inkomst', 'saldo konto', 'grans', 'varje manad den lagg till rakning'],
  'hr': ['obrisi izbrisi ukloni', 'platio platila placeno', 'placa', 'primio primila prihod', 'stanje racunu', 'limit', 'svaki mjesec mjesecno dodaj racun'],
  'el': ['διαγραφη διαγραψε σβησε', 'πληρωσα πληρωθηκε', 'μισθος', 'πηρα εισοδημα', 'υπολοιπο', 'οριο', 'καθε μηνα στις προσθηκη λογαριασμος'],
  'bg': ['изтрии изтриване премахни', 'платих платено', 'заплата', 'получих доход', 'салдо наличност', 'лимит', 'всеки месец на добави сметка'],
  'ja': ['削除 消して', '支払った 払った 支払い済み', '給料 給与', '入金 もらった', '残高', '利用枠 枠', '毎月 追加 請求'],
  'ko': ['삭제 지워', '냈어 납부', '월급 급여', '받았 입금 들어왔', '잔액', '한도', '매월 매달 추가 청구서'],
  'ar': ['احذف حذف', 'دفعت', 'راتب راتبي', 'استلمت دخل', 'رصيد رصيدي', 'حد', 'كل شهر يوم اضف فاتورة'],
};

/// "Her gün" demenin yolları; yazı [foldText] ile sadeleşmiş haldedir.
const Map<String, String> _daily = {
  'en': 'every day|daily|a day|per day',
  'tr': 'her gun|hergun|gunluk|gunde',
  'de': 'jeden tag|taglich|pro tag|am tag',
  'es': 'cada dia|diario|diaria|al dia|por dia',
  'pt': 'todo dia|todos os dias|diario|por dia',
  'fr': 'chaque jour|par jour|tous les jours',
  'it': 'ogni giorno|al giorno|giornaliero',
  'nl': 'elke dag|per dag|dagelijks',
  'sv': 'varje dag|dagligen|om dagen',
  'hr': 'svaki dan|dnevno|na dan',
  'el': 'καθε μερα|την ημερα|ημερησιως',
  'bg': 'всеки ден|на ден|дневно',
  'ja': '毎日',
  'ko': '매일|하루에',
  'ar': 'كل يوم|يوميا',
};

const _fold = {
  'ı': 'i', 'ğ': 'g', 'ş': 's', 'ç': 'c', 'ö': 'o', 'ü': 'u', 'â': 'a', //
  'á': 'a', 'à': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'é': 'e', 'è': 'e', 'ê': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ú': 'u',
  'ù': 'u', 'û': 'u', 'ñ': 'n', 'č': 'c', 'ć': 'c', 'ž': 'z', 'š': 's', 'đ': 'd',
  'ά': 'α', 'έ': 'ε', 'ή': 'η', 'ί': 'ι', 'ό': 'ο', 'ύ': 'υ', 'ώ': 'ω',
  'й': 'и', 'أ': 'ا', 'إ': 'ا', //
};

String foldText(String s) {
  final low = s.toLowerCase().replaceAll('i̇', 'i');
  return low.split('').map((c) => _fold[c] ?? c).join();
}

final _number = RegExp(r'[0-9٠-٩][0-9٠-٩.,٬٫]*');
final _letter = RegExp(r'\p{L}', unicode: true);
final _currency = RegExp(r"^(tl|try|lira|usd|eur|euro|kr|kn|лв|円|원)", unicode: true);
final _glued = RegExp(r'[\u3040-\u30ff\u4e00-\u9fff\uac00-\ud7af]');

/// Okunan sayılar: (tutar, gün).
(int?, int?) _numbers(String text, Money money) {
  int? amount, day;
  final plain = <(int, int)>[]; // (tutar, düz sayı)
  for (final n in _number.allMatches(text)) {
    final before = n.start == 0 ? '' : text[n.start - 1];
    // "a101" sayı değil; bitişik yazılan dillerde sayılır.
    if (_letter.hasMatch(before) && !_glued.hasMatch(before)) continue;
    final raw = n[0]!.replaceFirst(RegExp(r'[.,]+$'), '');
    final after = text.substring(n.end);
    final value = money.parse(raw);
    if (value == null || value <= 0) continue;
    final small = RegExp(r'^\d{1,2}$').hasMatch(raw) ? int.parse(raw) : 0;
    final could = small >= 1 && small <= 31;
    final suffix = RegExp(r"^['’]?\p{L}+", unicode: true).firstMatch(after)?[0];
    if (could &&
        day == null &&
        (after.startsWith('日') ||
            after.startsWith('일') ||
            suffix != null && !_currency.hasMatch(suffix))) {
      day = small;
      continue;
    }
    plain.add((value, could ? small : 0));
  }
  if (plain.length > 1 && day == null) {
    final i = plain.lastIndexWhere((p) => p.$2 > 0);
    if (i >= 0) day = plain.removeAt(i).$2;
  }
  if (plain.isNotEmpty) amount = plain.first.$1;
  return (amount, day);
}

bool _hit(String token, String word) =>
    token == word ||
    word.length >= 3 &&
        token.startsWith(word) &&
        token.length <= word.length + 4;

/// Yazıda geçen kayıt; en uzun ad eşleşmesi kazanır.
Item? _find(List<String> tokens, String whole, List<Item> items) {
  Item? best;
  var score = 0;
  for (final x in items) {
    final name = foldText(x.name);
    var s = 0;
    if (_glued.hasMatch(name)) {
      if (whole.contains(name)) s = name.length * 2;
    } else {
      for (final w in name.split(RegExp(r'\s+'))) {
        if (w.length < 2 || _dull.contains(w)) continue;
        if (tokens.any((t) => t == w || w.length > 2 && _hit(t, w))) {
          s += w.length;
        }
      }
    }
    if (s > score) {
      score = s;
      best = x;
    }
  }
  return best;
}

/// Kart ve ödeme adlarında ayırt etmeyen kelimeler.
const _dull = {
  'kredi', 'kart', 'karti', 'credit', 'card', 'fatura', 'faturasi', 'bill', //
};

List<Command> readCommands(
  String text, {
  required Money money,
  required String lang,
  required List<Item> items,
}) {
  final whole = foldText(text.trim());
  if (whole.isEmpty) return const [];
  final tokens = [
    for (final t in whole.split(RegExp(r'\s+')))
      t.replaceAll(
          RegExp(r"^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$|['’].*$", unicode: true), ''),
  ]..removeWhere((t) => t.isEmpty);
  final lists = [_words['en']!, if (lang != 'en') ?_words[lang]];
  bool has(int i) => lists.any((l) => l[i].split(' ').any((w) =>
      w.contains('_')
          ? whole.contains(w.replaceAll('_', ' '))
          : _glued.hasMatch(w)
              ? whole.contains(w)
              : tokens.any((t) => _hit(t, w))));

  final (amount, day) = _numbers(text, money);
  // Bitişik yazılan dillerde boşluk aranmaz.
  final spaced = ' ${tokens.join(' ')} ';
  final everyDay = {_daily['en']!, ?_daily[lang]}
      .expand((s) => s.split('|'))
      .where((p) =>
          _glued.hasMatch(p) ? whole.contains(p) : spaced.contains(' $p '))
      .firstOrNull;
  final item = _find(tokens, whole, items);

  if (has(0)) {
    return [if (item != null) Command(CommandKind.remove, item: item)];
  }
  if (everyDay != null && amount != null) {
    if (item != null) return [Command(CommandKind.open, item: item)];
    final phrase = everyDay.split(' ').toSet();
    final verbs = {for (final l in lists) ...l[6].split(' ')};
    final name = [
      for (final t in text.trim().split(RegExp(r'\s+')))
        if (!_number.hasMatch(t))
          if (foldText(t).replaceAll(RegExp(r'[^\p{L}]', unicode: true), '')
              case final w when !phrase.contains(w) && !verbs.contains(w))
            t.replaceAll(everyDay, ''),
    ].where((t) => t.isNotEmpty).join(' ');
    // Uzun yazı büyük olasılıkla soru: "günde 700 harcarsam yeter mi".
    if (name.isEmpty || name.split(' ').length > 2) return const [];
    return [
      Command(CommandKind.addBill,
          name: name[0].toUpperCase() + name.substring(1),
          amount: amount,
          daily: true),
    ];
  }
  if (amount != null) {
    if (has(2)) return [Command(CommandKind.salary, amount: amount)];
    if (has(5)) {
      final cards = items.where((x) => x.kind == ItemKind.card).toList();
      final card = item?.kind == ItemKind.card
          ? item
          : cards.length == 1
              ? cards.single
              : null;
      if (card != null) {
        return [Command(CommandKind.limit, item: card, amount: amount)];
      }
    }
    if (item == null && has(4)) {
      return [Command(CommandKind.balance, amount: amount)];
    }
    if (has(3)) return [Command(CommandKind.income, amount: amount)];
  }
  if (item != null) {
    return switch (item.kind) {
      ItemKind.bill => [
          Command(CommandKind.paid, item: item, amount: amount),
          if (amount != null && !has(1))
            Command(CommandKind.change, item: item, amount: amount, day: day),
          if (amount == null && !has(1)) Command(CommandKind.open, item: item),
        ],
      // "axess market 450" harcamadır; yalnız ad yazılınca kayıt açılır.
      _ => [if (amount == null) Command(CommandKind.open, item: item)],
    };
  }
  // Kısa edatlar (on, am, le) tek başına yeni ödeme anlamına gelmez.
  bool regular() => lists.any((l) => l[6]
      .split(' ')
      .where((w) => w.length > 3 || w == 'her' || _glued.hasMatch(w))
      .any((w) => _glued.hasMatch(w)
          ? whole.contains(w)
          : tokens.any((t) => _hit(t, w))));
  if (day != null || amount != null && regular()) {
    final skip = {for (final l in lists) ...l[6].split(' ')};
    var name = [
      for (final t in text.trim().split(RegExp(r'\s+')))
        if (!_number.hasMatch(t) &&
            !skip.contains(foldText(t).replaceAll(
                RegExp(r'[^\p{L}]', unicode: true), '')))
          t,
    ].join(' ');
    if (name.isEmpty && _glued.hasMatch(text)) {
      name = text.replaceAll(RegExp(r'[0-9][0-9.,]*(円|원|日|일)?'), '').trim();
      for (final w in skip.where((w) => w.length > 1)) {
        name = name.replaceAll(w, '');
      }
    }
    if (name.isEmpty) return const [];
    name = name.length > 30 ? name.substring(0, 30) : name;
    return [
      Command(CommandKind.addBill,
          name: name[0].toUpperCase() + name.substring(1),
          amount: amount,
          day: day),
    ];
  }
  return const [];
}

/// Ayın [d]. günü: bugün ya da sonraki ilk.
Day nextDayOf(int d, Day today) {
  final here = Day.clamped(today.year, today.month, d);
  return here >= today ? here : Day.clamped(today.year, today.month + 1, d);
}
