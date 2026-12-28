import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/brief.dart';
import '../engine/chats.dart';
import '../engine/command.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../engine/talk.dart';
import '../l10n/app_localizations.dart';
import '../screens/ask_screen.dart';
import '../services/economist_service.dart';
import '../services/plan_store.dart';
import '../theme.dart';
import 'common.dart';
import 'labels.dart';

/// Ekonomistin cevabı: [raw] kodlu hali (sonraki soruya bağlam), [text] adlı.
class Told {
  const Told(this.raw, this.text, this.commands, this.refs,
      {this.math = false});

  /// Altına uygulamanın kendi hesabı çizilsin.
  final bool math;
  final String raw;
  final String text;
  final List<Command> commands;

  /// Kod → kayıt kimliği.
  final Map<String, String> refs;
}

/// Tek kapı: özet telefonda çıkarılır, sunucuya kodlu gider, cevap adlanır.
Future<Told> askEconomist({
  required AppScope scope,
  required AppLocalizations l,
  required Money money,
  required String lang,
  required String question,
  List<ChatTurn> past = const [],
  List<Chat> linked = const [],
}) async {
  final store = scope.store;
  final (brief, numbers) = readPlan(store, l, money, lang, question: question);
  final codes = {for (final e in brief.items.entries) e.value.id: e.key};
  List<Said> said(List<ChatTurn> turns, int last, [String? from]) => [
        for (final t in turns.skip(turns.length > last ? turns.length - last : 0))
          ...[
            if (t.question.isNotEmpty) Said(t.question, mine: true, from: from),
            Said(
              t.commands.isEmpty
                  ? _bare(t.recoded(codes))
                  : '${t.recoded(codes)} (WAITING: not saved yet)',
              mine: false,
              from: from,
            ),
          ],
      ];
  Talk? talk;
  final home = question == l.ecoDaily;
  final a = await scope.economist.ask(
    question: question,
    lang: lang.split(RegExp('[-_]')).first,
    records: brief.facts,
    numbers: (calc) => (talk = numbers(calc)).toJson(),
    past: [
      for (final c in linked) ...said(c.turns, 4, '${c.day}'),
      ...said(past, 8),
    ],
    home: home,
  );
  if (a.actions case final List<Object?> all when all.isNotEmpty && !home) {
    final commands = brief.commands(all, canPay: store.canPay);
    // Değişiklik önerisi hangi kayda ait anlaşılmadıysa söz verilmez.
    return commands.isEmpty
        ? Told('NOTHING CHANGED: the record was not understood.', l.ecoMissed,
            const [], const {})
        : Told(
            'PROPOSED: ${[
              for (final c in commands)
                '${c.kind.name} ${c.item == null ? 'a new record' : '[${codes[c.item!.id]}]'}',
            ].join(', ')}',
            l.ecoConfirmAsk,
            commands,
            {for (final e in brief.items.entries) e.key: e.value.id},
          );
  }
  final text = readAnswer(a.text, brief, talk ?? numbers(const []));
  if (text == null) {
    if (home || store.plan!.freeParts.isEmpty) throw AskFailed('empty');
    return Told('ONLY THE CALCULATION WAS SHOWN.', l.ecoMathOnly, const [],
        const {}, math: true);
  }
  return Told(
    a.text!,
    text,
    const [],
    {for (final e in brief.items.entries) e.key: e.value.id},
    math: a.math,
  );
}

/// Kayıt listesi ve rakamlar, hep şu anki plandan.
(Brief, Talk Function(List<Object?>)) readPlan(
    PlanStore store, AppLocalizations l, Money money, String lang,
    {String question = ''}) {
  final data = store.data!;
  final facts = store.facts!;
  final brief = briefOf(
    facts,
    money,
    question: question,
    cardsLeft: store.cardsLeft,
    livingNames: {for (final x in data.living) x.id: livingName(l, x)},
    catNames: {for (final c in Cat.values) c: catLabel(l, c)},
  );
  return (
    brief,
    (calc) => talkOf(facts, money, brief,
        date: Dates(lang).day, cardsLeft: store.cardsLeft, calc: calc),
  );
}

/// Yapay zekanın cümlesi, rakamları ve adları yerinde. Kendi yazdığı bir rakam
/// ya da bilinmeyen bir ad varsa null: ekrana çıkmaz.
String? readAnswer(String? raw, Brief brief, Talk talk) {
  if (raw == null || raw.trim().isEmpty) return null;
  final own = raw
      .replaceAll(Talk.token, '')
      .replaceAll(RegExp(r'\[[BCDGILS]\d{1,2}\]'), '');
  if (own.contains(RegExp(r'\p{N}', unicode: true))) return null;
  final filled = talk.fill(raw);
  if (filled == null) return null;
  final text = brief.named(filled);
  return text.isEmpty ? null : text;
}

/// Eski sürümün cevaplarındaki tutarlar bugün yanlış olabilir; gönderilmez.
String _bare(String raw) =>
    raw.replaceAll(RegExp(r'(?<![\[\w{])\d[\d.,]*'), '…');

/// Ana ekrandaki ekonomist. İzin verildiyse günde bir kez plana bakar ve bu
/// kişiye özel tek şeyi söyler; cevap telefonda durur, ertesi gün yenilenir.
class EconomistCard extends StatefulWidget {
  const EconomistCard({super.key});

  @override
  State<EconomistCard> createState() => _EconomistCardState();
}

class _EconomistCardState extends State<EconomistCard> {
  bool _open = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = AppScope.of(context).store;
    // Üstünde başka ekran açıkken beklenir; dönünce plana bir kez bakılır.
    final here = ModalRoute.of(context)?.isCurrent ?? true;
    if (here && store.wantsInsight(context.lang)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());
    }
  }

  Future<void> _look() async {
    if (!mounted) return;
    final scope = AppScope.read(context);
    final store = scope.store;
    final lang = context.lang;
    if (!store.wantsInsight(lang)) return;
    final l = context.l10n;
    final money = context.planMoney;
    final day = store.today;
    final before = store.insight;
    final stamp = store.stamp;
    store.insightStarted();
    Told? told;
    try {
      told = await askEconomist(
        scope: scope,
        l: l,
        money: money,
        lang: lang,
        question: l.ecoDaily,
        past: [
          if (before != null && before.lang == lang) ...[
            // Dünkü kodlar bugün başka kayda ait olabilir; adlar da gitmez.
            ChatTurn(question: l.ecoDaily, raw: before.raw, text: before.text),
          ],
        ],
      );
    } on AskLimit {
      told = null;
    } on AskFailed {
      told = null;
    }
    await store.insightDone(told == null
        ? null
        : Insight(
            day: day,
            lang: lang,
            raw: told.raw,
            text: told.text,
            stamp: stamp,
            asks: before?.day == day ? before!.asks + 1 : 1,
          ));
  }

  /// Söz, rakamları her çizimde yeniden konarak: harcama yazılınca o da
  /// değişir. Plan değiştiyse eski söz gösterilmez.
  String? _now(BuildContext context, PlanStore store, Insight? said) {
    if (said == null ||
        said.lang != context.lang ||
        said.stamp != store.stamp) {
      return null;
    }
    final (brief, numbers) =
        readPlan(store, context.l10n, context.planMoney, context.lang);
    return readAnswer(said.raw, brief, numbers(const []));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    if (store.economistOn == false) return const SizedBox.shrink();
    final said = store.insight;
    final text = store.economistOn != true
        ? l.ecoIntro
        : _now(context, store, said) ??
            (store.insightBusy
                ? l.ecoThinking
                : l.ecoIntro);
    void open() => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AskScreen()));
    final long = text.runes.length > 70;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      elevation: 6,
      shadowColor: const Color(0x330D3640),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F6F7C), Color(0xFF0B2F3A)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: open,
              child: Padding(
                padding:
                    const EdgeInsetsDirectional.fromSTEB(16, 13, 12, 8),
                child: Row(
                  spacing: 10,
                  children: [
                    const Icon(Icons.forum_rounded,
                        size: 22, color: AppColors.sun),
                    Expanded(
                      child: Text(
                        l.ecoTitle,
                        style: const TextStyle(
                            fontSize: 17,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: AppColors.sun),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_rounded,
                        size: 22, color: AppColors.sun),
                  ],
                ),
              ),
            ),
            // Söz iki satırdır; dokununca tamamı açılır.
            InkWell(
              onTap: long ? () => setState(() => _open = !_open) : open,
              child: Padding(
                padding:
                    const EdgeInsetsDirectional.fromSTEB(16, 0, 12, 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 6,
                  children: [
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          text,
                          maxLines: _open ? null : 2,
                          overflow: _open ? null : TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              color: Colors.white),
                        ),
                      ),
                    ),
                    if (long)
                      Icon(
                          _open
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 24,
                          color: Colors.white),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
