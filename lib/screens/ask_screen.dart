import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/brief.dart';
import '../engine/command.dart';
import '../engine/quick.dart';
import '../services/economist_service.dart';
import '../theme.dart';
import '../widgets/command_rows.dart';
import '../widgets/common.dart';
import '../widgets/labels.dart';

/// Ekonomistine sor: önce açık izin, sonra tek satır. Rakamlar telefonda
/// hesaplanır; yapay zeka yorumlar, değişiklik ancak dokununca olur.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, this.initial});

  /// + satırına yazılıp buraya getirilen soru.
  final String? initial;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _Turn {
  _Turn(this.question);
  final String question;

  /// Kodlu hali; sonraki soruya bağlam olarak gider.
  String? raw;
  String? text;
  List<Command> commands = const [];
  bool failed = false;
  bool limit = false;
  bool get waiting => text == null && !failed && !limit;
}

class _AskScreenState extends State<AskScreen> {
  final _field = TextEditingController();
  final _turns = <_Turn>[];

  bool get _busy => _turns.isNotEmpty && _turns.last.waiting;

  @override
  void initState() {
    super.initState();
    final q = widget.initial?.trim() ?? '';
    if (q.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AppScope.read(context).store.economistOn == true) {
        _ask(q);
      } else {
        _field.text = q;
      }
    });
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _ask(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    final l = context.l10n;
    final scope = AppScope.read(context);
    final store = scope.store;
    final data = store.data!;
    final money = context.planMoney;
    final lang = context.lang.split(RegExp('[-_]')).first;
    final brief = briefOf(
      store.facts!,
      money,
      question: q,
      cardsLeft: store.cardsLeft,
      livingNames: {for (final x in data.living) x.id: livingName(l, x)},
      asked: readSpend(q, money: money, cards: data.cards).amount,
    );
    final past = [
      for (final t in _turns)
        if (t.raw != null) ...[
          Said(t.question, mine: true),
          Said(t.raw!, mine: false),
        ],
    ];
    final turn = _Turn(q);
    setState(() => _turns.add(turn));
    _field.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final a = await scope.economist.ask(
        question: q,
        lang: lang,
        facts: brief.facts,
        past: past.length > 4 ? past.sublist(past.length - 4) : past,
      );
      turn.raw = a.text;
      turn.commands = brief.commands(a.actions, canPay: store.canPay);
      turn.text = brief.named(a.text);
    } on AskLimit {
      turn.limit = true;
    } on AskFailed {
      turn.failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    if (store.data == null) return const SizedBox.shrink();
    if (store.economistOn != true) return _consent(context);
    return PageFrame(
      pinned: true,
      top: const BackRow(),
      bottom: [
        TextField(
          controller: _field,
          maxLength: 300,
          minLines: 1,
          maxLines: 4,
          textInputAction: TextInputAction.send,
          onSubmitted: _ask,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            counterText: '',
            hintText: l.ecoHint,
            suffixIcon: IconButton(
              tooltip: l.ecoTitle,
              icon: const Icon(Icons.arrow_upward_rounded),
              color: AppColors.green,
              onPressed: _busy ? null : () => _ask(_field.text),
            ),
          ),
        ),
        Text(
          l.ecoCaution,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 13.5, height: 1.3, color: AppColors.muted),
        ),
      ],
      children: [
        Heading(l.ecoTitle),
        if (_turns.isEmpty) ...[
          Text(l.ecoIntro,
              style: const TextStyle(fontSize: 17, height: 1.45)),
          Panel(
            children: [
              for (final (i, (icon, tone, q)) in [
                (Icons.calendar_month_rounded, Look.blue, l.ecoQ1),
                (Icons.content_cut_rounded, Look.pink, l.ecoQ2),
                (Icons.receipt_long_rounded, Look.violet, l.ecoQ3),
              ].indexed)
                LookRow(
                  first: i == 0,
                  look: Look.of(icon, tone),
                  title: q,
                  below: '',
                  amount: '',
                  onTap: () => _ask(q),
                ),
            ],
          ),
        ],
        // En yenisi üstte: cevap kaydırmadan görünür.
        for (final t in _turns.reversed) _turn(context, t),
      ],
    );
  }

  Widget _turn(BuildContext context, _Turn t) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          t.question,
          style: const TextStyle(
              fontSize: 16, height: 1.35, color: AppColors.muted),
        ),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          elevation: 6,
          shadowColor: const Color(0x330D3640),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Semantics(
              liveRegion: true,
              child: t.text != null
                  ? SelectableText(
                      t.text!,
                      style: const TextStyle(
                          fontSize: 19,
                          height: 1.45,
                          fontWeight: FontWeight.w600),
                    )
                  : Text(
                      t.waiting
                          ? l.ecoThinking
                          : t.limit
                              ? l.ecoLimit
                              : l.ecoFail,
                      style: const TextStyle(
                          fontSize: 17, height: 1.45, color: AppColors.muted),
                    ),
            ),
          ),
        ),
        if (t.commands.isNotEmpty)
          CommandRows(t.commands, onDone: (run) async {
            // Aynı öneri ikinci kez yapılmasın.
            setState(() => t.commands = const []);
            await run(this.context);
          }),
      ],
    );
  }

  Widget _consent(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.read(context).store;
    return PageFrame(
      top: const BackRow(),
      bottom: [
        FilledButton(
          onPressed: () async {
            await store.setEconomist(true);
            if (mounted && _field.text.trim().isNotEmpty) {
              await _ask(_field.text);
            }
          },
          child: Text(l.ecoAllow, textAlign: TextAlign.center),
        ),
        TextButton(
          onPressed: () async {
            await store.setEconomist(false);
            if (context.mounted) Navigator.of(context).pop();
          },
          child: Text(l.notNow),
        ),
      ],
      children: [
        Heading(l.ecoTitle),
        for (final p in [l.ecoIntro, l.ecoSees, l.ecoKeeps])
          Text(p, style: const TextStyle(fontSize: 17, height: 1.5)),
      ],
    );
  }
}
