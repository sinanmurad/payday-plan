import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/ledger.dart';
import '../screens/analysis_screen.dart';
import '../screens/fix_screen.dart';
import '../services/plan_store.dart';
import '../theme.dart';
import 'card_forms.dart';
import 'common.dart';
import 'forms.dart';
import 'labels.dart';

/// Başlık + açıklama + en çok bir düğme.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.title,
    required this.body,
    this.action,
    this.onAction,
    this.other,
    this.onOther,
    this.warn = false,
  });

  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  /// İkinci, eşit ağırlıkta seçenek.
  final String? other;
  final VoidCallback? onOther;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final ink = warn ? AppColors.warnInk : AppColors.ink;
    return Material(
      color: warn ? AppColors.warnCard : Colors.white,
      borderRadius: BorderRadius.circular(24),
      elevation: 6,
      shadowColor: const Color(0x330D3640),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 18, action == null ? 16 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Text(
              title.tidy,
              style: TextStyle(
                fontSize: 18,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Text(
              body.tidy,
              style: TextStyle(fontSize: 16, height: 1.4, color: ink),
            ),
            if (action != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor:
                        warn ? AppColors.warnInk : AppColors.green,
                  ),
                  onPressed: onAction,
                  child: Text(action!, textAlign: TextAlign.center),
                ),
              ),
            if (other != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: AppColors.green,
                  ),
                  onPressed: onOther,
                  child: Text(other!, textAlign: TextAlign.center),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Akıllı analizden gelen öneri ve yapılabilecek tek iş.
class TipCard extends StatelessWidget {
  const TipCard(this.tip, {super.key});
  final Tip tip;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final t = tip;
    final (title, body) = tipText(context, t);
    if (t.kind == TipKind.askPay) {
      return NoteCard(
        title: title,
        body: body,
        action: l.payCard,
        onAction: () => answerWithCard(context),
        other: l.payCash,
        onOther: () {
          final PlanStore store = AppScope.read(context).store;
          final before = store.data!;
          store.payWith(Living.cash);
          _done(context, () => store.restore(before));
        },
      );
    }
    final (String, VoidCallback)? action = switch (t.kind) {
      TipKind.income => (
          l.incomeYes,
          () => receiveIncome(context, t.due!),
        ),
      TipKind.twice => (
          l.twiceFix,
          () async {
            final store = AppScope.read(context).store;
            final before = store.data!;
            await store.removeBill(t.bill!.id);
            if (context.mounted) {
              _done(context, () => store.restore(before));
            }
          },
        ),
      TipKind.lowPay => (
          l.lowPayFix(m.format(t.amount)),
          () => AppScope.read(context).store.setBasePay(t.amount),
        ),
      TipKind.statement => (
          l.enterStatement,
          () => askStatement(context, t.card!),
        ),
      TipKind.deficit => (l.seeAnalysis, () => openAnalysis(context)),
      TipKind.cardGrows => (
          l.changeCard,
          () => editCard(context, card: t.card),
        ),
      TipKind.gap => (
          l.seeFix,
          () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => FixScreen(target: t.period!.key))),
        ),
      TipKind.stale => (l.checkBalance, () => checkBalance(context)),
      TipKind.debtGrows => (
          l.changeDebt,
          () => editDebt(context, debt: t.debt),
        ),
      TipKind.bigBill => (
          l.startSaving(m.format(t.amount)),
          () => _saveFor(context),
        ),
      TipKind.payExtra => (l.payExtraButton, () => _payExtra(context)),
      TipKind.ahead || TipKind.cushion => (
          l.moveToSavings(m.format(t.amount)),
          () => _toCushion(context),
        ),
      _ => null,
    };
    return NoteCard(
      title: title,
      body: body,
      warn: t.warns,
      action: action?.$1,
      onAction: action?.$2,
    );
  }

  void _done(BuildContext context, VoidCallback undo) => showNote(
        context,
        context.l10n.addedToPlan,
        action: context.l10n.undo,
        onAction: undo,
      );

  Future<void> _saveFor(BuildContext context) async {
    final store = AppScope.read(context).store;
    final before = store.data!;
    final bill = tip.bill!;
    await store.saveGoal(Goal(
      id: 'bill:${bill.id}',
      name: bill.name,
      target: bill.amount,
      perPay: tip.amount,
    ));
    if (context.mounted) _done(context, () => store.restore(before));
  }

  Future<void> _toCushion(BuildContext context) async {
    final store = AppScope.read(context).store;
    final before = store.data!;
    await addToCushion(context, saved: tip.amount);
    if (context.mounted) _done(context, () => store.restore(before));
  }

  Future<void> _payExtra(BuildContext context) async {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.payExtraButton),
        content: Text(l.payExtraAsk(m.format(tip.amount), tip.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l.notYet),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l.markPaid),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final before = store.data!;
    await store.payExtra(tip.debt!.id, tip.amount);
    if (context.mounted) _done(context, () => store.restore(before));
  }
}

/// Güvenlik payını başlatır ya da büyütür.
Future<void> addToCushion(BuildContext context,
    {int saved = 0, int? perPay, int? target}) {
  final store = AppScope.read(context).store;
  final old = store.data!.goals.where((g) => g.isCushion).firstOrNull;
  final month = pathFor(store.facts!)
      .firstWhere((s) => s.kind == StepKind.monthAhead)
      .need;
  final goal = old ??
      Goal(
        id: Goal.cushionId,
        name: '',
        target: month > 0 ? month : (saved > 0 ? saved : 1),
      );
  return store.saveGoal(goal.copyWith(
    saved: goal.saved + saved,
    perPay: perPay,
    target: target,
  ));
}
