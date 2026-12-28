import 'advisor.dart';
import 'command.dart';
import 'day.dart';
import 'ledger.dart';
import 'money.dart';
import 'planner.dart';

/// EKONOMİSTE GİDEN KAYIT LİSTESİ: ne istendiği bundan anlaşılır. Rakamlı
/// sonuçlar talk.dart'tadır. Kayıtların adı, notlar ve kimlik gitmez: her kayıt [B1], [C2]
/// gibi bir kodla anılır, ad cevap gelince telefonda yerine konur.
class Brief {
  const Brief(this.facts, this.items, this.money);

  final Map<String, Object?> facts;

  /// Kod → kayıt.
  final Map<String, Item> items;
  final Money money;

  static final _code = RegExp(r'\[?\b([BCDGILS]\d{1,2})\b\]?');

  /// Cevaptaki kodların yerine adlar.
  String named(String answer) => answer
      .replaceAllMapped(_code, (m) => items[m[1]]?.name ?? m[0]!)
      .replaceAll(RegExp(r'[*#`]+'), '')
      .trim();

  /// Yapay zekanın önerileri. Uygulamanın yapamayacağı ya da eksik olan
  /// öneri atılır; kalanlar da ancak dokununca olur.
  List<Command> commands(Object? raw, {required bool Function(String) canPay}) {
    final out = <Command>[];
    for (final a in raw is List ? raw : const []) {
      if (a is! Map) continue;
      final kind = CommandKind.values.asNameMap()[a['kind']];
      final code = a['item'];
      final item = code is String ? find(code) : null;
      final n = a['amount'];
      final minor = n is num && n.isFinite && n >= 0
          ? (n * money.unit).round()
          : null;
      final whole =
          minor != null && minor <= Money.maxAmount ? minor : null;
      final amount = whole == 0 ? null : whole;
      final d = a['day'];
      final day = d is int && d >= 1 && d <= 31 ? d : null;
      var name = a['name'] is String ? (a['name'] as String).trim() : '';
      // Planda olmayan bir şeyi "değiştirmek" onu eklemektir.
      final word = code is String && item == null ? code.trim() : '';
      final missing =
          kind == CommandKind.change && word.isNotEmpty && !_code.hasMatch(word);
      if (missing && name.isEmpty) name = word;
      final named = name.isNotEmpty && name.length <= 40;
      final every = Every.values.asNameMap()[a['every']];
      final card = item?.kind == ItemKind.card ? item : null;
      final pay = switch (a['pay']) {
        'cash' => Living.cash,
        final String p when find(p)?.kind == ItemKind.card => find(p)!.id,
        _ => null,
      };
      // Aynı adlı günlük gider varsa ikincisi açılmaz.
      final same = items.values
          .where((x) =>
              x.kind == ItemKind.living && foldText(x.name) == foldText(name))
          .firstOrNull;
      final Command? c = switch (kind) {
        CommandKind.addLiving || CommandKind.addBill
            when named && same != null && amount != null && day == null =>
          Command(CommandKind.change,
              item: same, amount: amount, every: every, pay: pay ?? card?.id),
        CommandKind.addLiving when named =>
          Command(kind!,
              name: name, amount: amount, every: every, item: card, pay: pay),
        CommandKind.change when missing && named && amount != null =>
          every != null
              ? Command(CommandKind.addLiving,
                  name: name, amount: amount, every: every, pay: pay)
              : Command(CommandKind.addBill,
                  name: name, amount: amount, day: day),
        CommandKind.spend when amount != null => Command(kind!,
            name: named ? name : null, amount: amount, item: card, pay: pay),
        CommandKind.addGoal when named && amount != null =>
          Command(kind!, name: name, amount: amount),
        CommandKind.saveToGoal
            when item?.kind == ItemKind.goal && amount != null =>
          Command(kind!, item: item, amount: amount),
        CommandKind.addDebt when named => Command(kind!, name: name),
        CommandKind.remove when item != null => Command(kind!, item: item),
        CommandKind.paid
            when item?.kind == ItemKind.bill && canPay(item!.id) =>
          Command(kind!, item: item, amount: amount),
        CommandKind.change
            when item != null &&
                (item.kind != ItemKind.spend ||
                    amount != null ||
                    pay != null) =>
          item.kind != ItemKind.card &&
                  (amount != null ||
                      pay != null &&
                          const {ItemKind.living, ItemKind.spend}
                              .contains(item.kind))
              ? Command(kind!,
                  item: item,
                  amount: amount,
                  day: item.kind == ItemKind.bill ? day : null,
                  every: item.kind == ItemKind.living ? every : null,
                  pay: const {ItemKind.living, ItemKind.spend}
                          .contains(item.kind)
                      ? pay
                      : null)
              : Command(CommandKind.open, item: item),
        CommandKind.todayCost
            when item?.kind == ItemKind.living && whole != null =>
          Command(kind!, item: item, amount: whole),
        CommandKind.open
            when item != null && item.kind != ItemKind.spend =>
          Command(kind!, item: item),
        CommandKind.addBill when named =>
          Command(kind!, name: name, amount: amount, day: day),
        CommandKind.salary ||
        CommandKind.income ||
        CommandKind.balance
            when amount != null =>
          Command(kind!, amount: amount),
        CommandKind.limit when item?.kind == ItemKind.card && amount != null =>
          Command(kind!, item: item, amount: amount),
        _ => null,
      };
      if (c != null) out.add(c);
    }
    return out.take(4).toList();
  }

  /// Kod ya da ad.
  Item? find(String s) {
    final code = _code.firstMatch(s)?[1];
    if (code != null) return items[code];
    final name = foldText(s.trim());
    return name.isEmpty
        ? null
        : items.values.where((x) => foldText(x.name) == name).firstOrNull;
  }
}

/// Sohbetten düzeltilebilen harcama: bugünkü, elle yazılmış, taksitsiz.
bool canFix(Spend s, List<Spend> all, Day today) =>
    s.day == today &&
    !s.auto &&
    s.bill == null &&
    !all.any((x) => x.id == s.id + 1 && x.day > today);

/// Kelime başında ve en çok üç harflik ekle: "kiramı" kira, "sunum" su değil.
bool _mentions(String text, String name) {
  if (name.length < 2) return false;
  if (RegExp(r'[\u3040-\u30ff\u4e00-\u9fff\uac00-\ud7af]').hasMatch(name)) {
    return text.contains(name);
  }
  return RegExp(r'(^|\P{L})' + RegExp.escape(name) + r'\p{L}{0,' +
          (name.length < 3 ? '1' : '4') + r'}($|\P{L})', unicode: true)
      .hasMatch(text);
}

/// [livingNames]: gider kimliği → görünen ad.
Brief briefOf(
  Facts f,
  Money money, {
  required String question,
  required Map<String, int> cardsLeft,
  required Map<String, String> livingNames,
  Map<Cat, String> catNames = const {},
}) {
  final plan = f.plan;
  final today = plan.today;
  final unit = money.unit;
  num n(int v) => v % unit == 0 ? v ~/ unit : v / unit;

  final items = <String, Item>{};
  final codes = <String, String>{};
  String code(String letter, int i, ItemKind kind, String id, String name) {
    final c = '$letter${i + 1}';
    items[c] = Item(kind, id, name);
    codes[id] = c;
    return c;
  }

  Day? next(Bill b) => b.due
      .between(today, today.addDays(400))
      .where((d) => b.last == null || d <= b.last!)
      .firstOrNull;

  // Çok uzun listede en büyükler yeter; özet küçük kalır.
  List<T> top<T>(List<T> all, int Function(T) size) =>
      ([...all]..sort((a, b) => size(b).compareTo(size(a)))).take(25).toList();

  final cards = [
    for (final (i, c) in f.cards.take(12).indexed)
      {
        'id': code('C', i, ItemKind.card, c.id, c.name),
        if (c.limit > 0) 'limit': n(c.limit),
        if (cardsLeft[c.id] case final int left) 'available': n(left),
      },
  ];
  String from(String? pay) => pay == Living.anyCard
      ? 'a card'
      : f.onCard(pay)
          ? codes[pay] ?? 'a card'
          : 'account';

  final bills = [
    for (final (i, b) in top(f.bills, (b) => b.perYear).indexed)
      {
        'id': code('B', i, ItemKind.bill, b.id, b.name),
        'amount': n(b.amount),
        'repeats': b.due.repeat.name,
        if (next(b) case final Day d) 'next': '$d',
        'paidFrom': from(b.pay),
      },
  ];
  final living = [
    for (final (i, x) in top(f.living, (x) => x.perYear).indexed)
      {
        'id': code('L', i, ItemKind.living, x.id, livingNames[x.id] ?? x.name),
        'type': x.cat.name,
        'amount': n(x.amount),
        'per': x.every.name,
        'paidFrom': from(x.pay),
      },
  ];
  final debts = [
    for (final (i, d) in f.debts.take(12).indexed)
      {
        'id': code('D', i, ItemKind.debt, d.id, d.name),
        'owed': n(d.owed),
        'payment': n(d.payment),
        if (d.rateBps > 0) 'yearlyRatePercent': d.rateBps / 100,
        if (next(d.bill) case final Day day) 'next': '$day',
      },
  ];
  final goals = [
    for (final (i, g) in f.goals.take(12).indexed)
      if (g.isCushion)
        {'type': 'safety cushion', 'target': n(g.target), 'saved': n(g.saved)}
      else
        {
          'id': code('G', i, ItemKind.goal, g.id, g.name),
          'target': n(g.target),
          'saved': n(g.saved),
          'perPayday': n(g.perPay),
        },
  ];
  final incomes = [
    for (final (i, b) in plan.input.incomes.take(12).indexed)
      {
        'id': code('I', i, ItemKind.income, b.id, b.name),
        'amount': n(b.amount),
        'repeats': b.due.repeat.name,
        if (next(b) case final Day d) 'next': '$d',
      },
  ];

  // Bugün yazılan harcamalar: sohbetten düzeltilip silinebilsin.
  final done = [
    for (final (i, s) in f.spends.reversed
        .where((s) => canFix(s, f.spends, today))
        .take(8)
        .indexed)
      {
        'id': code('S', i, ItemKind.spend, '${s.id}',
            s.note ?? catNames[s.cat] ?? s.cat.name),
        'type': s.cat.name,
        'amount': n(s.amount),
        'paidFrom': from(s.card),
      },
  ];

  // Soruda adı geçen kayıtlar: ad değil kodu gider.
  final folded = foldText(question);
  final about = [
    for (final e in items.entries)
      if (_mentions(folded, foldText(e.value.name))) e.key,
  ];

  return Brief({
    'today': '$today',
    'salaryDate': '${plan.nextPayday}',
    'currency': money.currency,
    if (about.isNotEmpty) 'questionIsAbout': about,
    'bills': bills,
    'cards': cards,
    'living': living,
    'debts': debts,
    'goals': goals,
    'otherIncome': incomes,
    if (done.isNotEmpty) 'todaySpending': done,
  }, items, money);
}
