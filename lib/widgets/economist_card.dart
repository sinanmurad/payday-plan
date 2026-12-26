import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/brief.dart';
import '../engine/command.dart';
import '../engine/money.dart';
import '../engine/quick.dart';
import '../l10n/app_localizations.dart';
import '../screens/ask_screen.dart';
import '../services/economist_service.dart';
import '../theme.dart';
import 'common.dart';
import 'labels.dart';

/// Ekonomistin cevabı: [raw] kodlu hali (sonraki soruya bağlam), [text] adlı.
class Told {
  const Told(this.raw, this.text, this.commands);
  final String raw;
  final String text;
  final List<Command> commands;
}

/// Tek kapı: özet telefonda çıkarılır, sunucuya kodlu gider, cevap adlanır.
Future<Told> askEconomist({
  required AppScope scope,
  required AppLocalizations l,
  required Money money,
  required String lang,
  required String question,
  List<Said> past = const [],
}) async {
  final store = scope.store;
  final data = store.data!;
  final brief = briefOf(
    store.facts!,
    money,
    question: question,
    cardsLeft: store.cardsLeft,
    livingNames: {for (final x in data.living) x.id: livingName(l, x)},
    asked: readSpend(question, money: money, cards: data.cards).amount,
  );
  final a = await scope.economist.ask(
    question: question,
    lang: lang.split(RegExp('[-_]')).first,
    facts: brief.facts,
    past: past.length > 4 ? past.sublist(past.length - 4) : past,
  );
  final text = brief.named(a.text);
  if (text.isEmpty) throw AskFailed('empty');
  return Told(a.text, text, brief.commands(a.actions, canPay: store.canPay));
}

/// Ana ekrandaki ekonomist. İzin verildiyse günde bir kez plana bakar ve bu
/// kişiye özel tek şeyi söyler; cevap telefonda durur, ertesi gün yenilenir.
class EconomistCard extends StatefulWidget {
  const EconomistCard({super.key});

  @override
  State<EconomistCard> createState() => _EconomistCardState();
}

class _EconomistCardState extends State<EconomistCard> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = AppScope.of(context).store;
    if (store.wantsInsight(context.lang)) {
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
            Said(l.ecoDaily, mine: true),
            Said(before.raw, mine: false),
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
        : Insight(day: day, lang: lang, raw: told.raw, text: told.text));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    if (store.economistOn == false) return const SizedBox.shrink();
    final said = store.insight;
    final text = store.economistOn != true
        ? l.ecoIntro
        : said != null && said.lang == context.lang
            ? said.text
            : store.insightBusy
                ? l.ecoThinking
                : l.ecoIntro;
    void open() => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AskScreen()));
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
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
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(
                  spacing: 10,
                  children: [
                    const Icon(Icons.forum_rounded,
                        size: 24, color: AppColors.sun),
                    Expanded(
                      child: Text(
                        l.ecoSetting,
                        style: const TextStyle(
                            fontSize: 18,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: Colors.white),
                      ),
                    ),
                  ],
                ),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    text,
                    style: const TextStyle(
                        fontSize: 17,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                        color: Colors.white),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.sun,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 13),
                    child: Text(
                      l.ecoTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 17,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
