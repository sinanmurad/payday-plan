import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/chats.dart';
import '../engine/command.dart';
import '../engine/reply.dart';
import '../services/backup_files.dart';
import '../services/economist_service.dart';
import '../services/plan_store.dart';
import '../theme.dart';
import '../widgets/command_rows.dart';
import '../widgets/common.dart';
import '../widgets/economist_card.dart';
import '../widgets/free_math.dart';
import 'chats_screen.dart';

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

  _Turn.saved(ChatTurn t)
      : question = t.question,
        saved = t,
        text = t.text,
        commands = t.commands;

  final key = GlobalKey();

  /// Sohbete yazılmış hali; sonraki soruya bağlam olarak gider.
  ChatTurn? saved;
  String? text;
  List<Command> commands = const [];
  bool failed = false;
  bool limit = false;
  bool month = false;
  bool get waiting => text == null && !failed && !limit;
}

class _AskScreenState extends State<AskScreen> {
  final _field = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _turns = <_Turn>[];

  /// Açık sohbet; ilk cevap gelene kadar kayıt yoktur.
  String? _chat;
  List<String> _linked = const [];

  /// Bu ekranda kaydedilen son değişiklik: hangi mesaj, önceki ve yeni plan.
  (_Turn, PlanData, PlanData)? _last;
  bool _applying = false;

  /// Arada başka bir şey değiştiyse geri alma onu da silerdi.
  bool _undoable(PlanStore store) =>
      _last != null && identical(store.data, _last!.$3);

  bool get _busy => _applying || _turns.isNotEmpty && _turns.last.waiting;

  @override
  void initState() {
    super.initState();
    final q = widget.initial?.trim() ?? '';
    if (q.isEmpty) {
      // Bugün konuşulduysa kaldığı yerden, değilse temiz sayfa.
      final store = AppScope.read(context).store;
      final last = store.chats.firstOrNull;
      if (last != null && last.day == store.today) _load(last);
      return;
    }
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
    _focus.dispose();
    _scroll.dispose();
    _field.dispose();
    super.dispose();
  }

  void _load(Chat? c) {
    _turns
      ..clear()
      ..addAll([for (final t in c?.turns ?? const <ChatTurn>[]) _Turn.saved(t)]);
    _chat = c?.id;
    _linked = c?.linked ?? const [];
    if (_turns.isNotEmpty) _show(_turns.last, slow: false);
  }

  /// Sayfa zaten sona bağlı; yukarı çıkılmışsa sona inilir. Ekrana sığmayan
  /// uzun cevapta başı görünür.
  void _show(_Turn t, {bool slow = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = t.key.currentContext;
      if (!mounted || at == null || !_scroll.hasClients) return;
      final height = (at.findRenderObject() as RenderBox?)?.size.height ?? 0;
      const time = Duration(milliseconds: 250);
      if (height > _scroll.position.viewportDimension) {
        Scrollable.ensureVisible(at,
            alignment: 1,
            duration: slow ? time : Duration.zero,
            curve: Curves.easeOut);
      } else if (_scroll.offset != 0) {
        slow
            ? _scroll.animateTo(0, duration: time, curve: Curves.easeOut)
            : _scroll.jumpTo(0);
      }
    });
  }

  /// Uygulamanın kendi cevabı ya da ekonomistinki: ekranda ve kayıtta.
  Future<void> _keep(_Turn turn, ChatTurn saved, PlanStore store) {
    turn
      ..saved = saved
      ..text = saved.text
      ..commands = saved.commands;
    final id = _chat ??= DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    // Ekran kapansa da cevap sohbette kalır.
    final chat = store.chat(id) ??
        Chat(
          id: id,
          title: Chat.titleOf(saved.question),
          day: store.today,
          linked: _linked,
        );
    return store.saveChat(chat.adding(saved, store.today));
  }

  /// Uygulama konuşur: sonuç yapay zekadan değil, yapılan işten gelir.
  Future<_Turn> _tell(String question, String raw, String text) async {
    final store = AppScope.read(context).store;
    final turn = _Turn(question);
    setState(() => _turns.add(turn));
    await _keep(
        turn,
        ChatTurn(question: question, raw: raw, text: text, done: true),
        store);
    if (mounted) {
      setState(() {});
      _show(turn);
    }
    return turn;
  }

  Future<void> _waiting(_Turn t, List<Command> left) async {
    final store = AppScope.read(context).store;
    t.commands = left;
    final old = t.saved;
    if (old == null) return;
    final now = t.saved = old.waiting(left);
    final c = store.chat(_chat);
    if (c != null) await store.saveChat(c.replacing(old, now));
  }

  /// Onaylanan değişiklikleri yapar ve planda ne değiştiğini söyler.
  Future<void> _apply(_Turn t, List<Command> list, {String said = ''}) async {
    if (_busy) return;
    final store = AppScope.read(context).store;
    final l = context.l10n;
    final m = context.planMoney;
    final before = store.data!;
    int left() => todayLeft(store.plan!, store.data!.spends);
    final was = left();
    final lines = <String>[];
    var onCard = false;
    setState(() => _applying = true);
    try {
      for (final c in list) {
        if (!mounted) return;
        if (!commandAlive(store, c)) continue;
        final from = store.data;
        final line = commandLine(context, c);
        final card = commandOnCard(context, c);
        await runCommand(context, c, quiet: true);
        if (identical(from, store.data)) continue;
        lines.add(line);
        onCard |= card;
      }
    } finally {
      _applying = false;
    }
    if (!mounted) return;
    setState(() {});
    if (lines.isEmpty) {
      // Form kapatıldıysa öneri yerinde durur.
      if (list.every((c) => !commandAlive(store, c))) {
        await _waiting(t, const []);
        if (mounted) await _tell(said, 'NOTHING CHANGED.', l.ecoMissed);
      }
      return;
    }
    final after = store.data!;
    final now = left();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    int shown(int v) => v < 0 ? 0 : v;
    await _waiting(t, [
      for (final c in t.commands)
        if (!list.contains(c)) c,
    ]);
    if (!mounted) return;
    final done = await _tell(
      said,
      'SAVED: the person confirmed and the app changed the records. FACTS already include it.',
      [
        l.ecoSaved,
        ...lines,
        if (shown(was) != shown(now))
          '${l.todayLabel}: ${m.format(shown(was))} ${rtl ? '←' : '→'} ${m.format(shown(now))}'
        else if (onCard)
          l.ecoByCard,
      ].join('\n'),
    );
    if (mounted) setState(() => _last = (done, before, after));
  }

  Future<void> _undo({String said = ''}) async {
    final store = AppScope.read(context).store;
    if (_busy || !_undoable(store)) return;
    final before = _last!.$2;
    final text = context.l10n.ecoUndone;
    setState(() => _last = null);
    await store.restore(before);
    if (!mounted) return;
    await _tell(
        said, 'UNDONE: the last change was taken back. FACTS show it.', text);
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    showNote(context, context.l10n.copied);
  }

  Future<void> _share(String text) {
    final box = context.findRenderObject() as RenderBox?;
    return backupFiles.shareText(
        text,
        box == null
            ? const Rect.fromLTWH(0, 0, 1, 1)
            : box.localToGlobal(Offset.zero) & box.size);
  }

  /// Bütün sohbet, düz yazı.
  String get _whole => [
        for (final t in _turns)
          if (t.text != null) ...[
            if (t.question.isNotEmpty) '– ${t.question}',
            t.text!,
          ],
      ].join('\n\n');

  Future<void> _link() async {
    final store = AppScope.read(context).store;
    final chosen = await Navigator.of(context).push(
        MaterialPageRoute<List<String>>(
            builder: (_) => LinkChatsScreen(selected: _linked, open: _chat)));
    if (!mounted || chosen == null) return;
    setState(() => _linked = chosen);
    final c = store.chat(_chat);
    if (c != null) await store.saveChat(c.copyWith(linked: chosen));
  }

  Future<void> _ask(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    // "Onaylıyorum" bir soru değildir: iş burada yapılır.
    final last = _turns.lastOrNull;
    final reply = readReply(q, context.lang.split(RegExp('[-_]')).first);
    if (reply != null) {
      final waits = last != null && last.commands.isNotEmpty;
      final undo = !waits &&
          reply == Reply.undo &&
          _undoable(AppScope.read(context).store);
      if (waits || undo) {
        _field.clear();
        FocusManager.instance.primaryFocus?.unfocus();
        if (undo) return _undo(said: q);
        if (reply == Reply.yes) return _apply(last!, last.commands, said: q);
        await _waiting(last!, const []);
        if (!mounted) return;
        await _tell(q, 'CANCELLED: nothing was changed.',
            context.l10n.ecoCancelled);
        return;
      }
    }
    final scope = AppScope.read(context);
    final l = context.l10n;
    final money = context.planMoney;
    final lang = context.lang;
    final past = [
      for (final t in _turns)
        if (t.saved case final ChatTurn x) x,
    ];
    final store = scope.store;
    final linked = [
      for (final id in _linked)
        if (store.chat(id) case final Chat c) c,
    ];
    final turn = _Turn(q);
    setState(() => _turns.add(turn));
    _field.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    _show(turn);
    try {
      final told = await askEconomist(
        scope: scope,
        l: l,
        money: money,
        lang: lang,
        question: q,
        past: past,
        linked: linked,
      );
      await _keep(
          turn,
          ChatTurn(
            question: q,
            raw: told.raw,
            text: told.text,
            refs: told.refs,
            commands: told.commands,
            math: [
              if (told.math && mounted)
                for (final (a, b, c, _) in freeLines(context)) (a, b, c),
            ],
          ),
          store);
      // Yeni öneri eskisinin yerine geçer; aynı iş iki kez onaylanmasın.
      if (told.commands.isNotEmpty) {
        for (final t in _turns) {
          if (t != turn && t.commands.isNotEmpty) await _waiting(t, const []);
        }
      }
    } on AskLimit catch (e) {
      turn.limit = true;
      turn.month = e.month;
    } on AskFailed {
      turn.failed = true;
    }
    if (!mounted) return;
    setState(() {});
    _show(turn);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    if (store.data == null) return const SizedBox.shrink();
    if (store.economistOn != true) return _consent(context);
    final ready = [
      (Icons.calendar_month_rounded, Look.blue, l.ecoQ1),
      (Icons.insights_rounded, Look.green, l.ecoQ4),
      (Icons.savings_rounded, Look.yellow, l.ecoQ5),
      (Icons.content_cut_rounded, Look.pink, l.ecoQ2),
      (Icons.receipt_long_rounded, Look.violet, l.ecoQ3),
    ];
    return PageFrame(
      pinned: true,
      scroll: _scroll,
      latest: _turns.isNotEmpty,
      drawer: ChatDrawer(
        open: _chat,
        onOpen: (id) => setState(() => _load(store.chat(id))),
        onNew: () => setState(() => _load(null)),
        onDeleted: (id) => setState(() {
          if (id == _chat) {
            _load(null);
          } else {
            _linked = [for (final x in _linked) if (x != id) x];
          }
        }),
      ),
      top: Row(
        children: [
          const BackRow(),
          Builder(
            builder: (inside) => IconButton(
              tooltip: l.chatList,
              color: AppColors.ink,
              iconSize: 28,
              onPressed: _busy
                  ? null
                  : () {
                      _focus.unfocus();
                      Scaffold.of(inside).openDrawer();
                    },
              icon: const Icon(Icons.menu_rounded),
            ),
          ),
          Expanded(child: _title(context, store)),
          IconButton(
            tooltip: l.chatLink,
            color: _linked.isEmpty ? AppColors.ink : AppColors.green,
            iconSize: 26,
            onPressed: _busy ? null : _link,
            icon: Badge(
              isLabelVisible: _linked.isNotEmpty,
              backgroundColor: AppColors.green,
              label: Text('${_linked.length}'),
              child: const Icon(Icons.link_rounded),
            ),
          ),
          IconButton(
            tooltip: l.chatNew,
            color: AppColors.ink,
            iconSize: 26,
            onPressed: _busy || _turns.isEmpty
                ? null
                : () => setState(() => _load(null)),
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      bottom: [
        TextField(
          controller: _field,
          focusNode: _focus,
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
        // Yazarken yer sohbete kalır.
        if (MediaQuery.viewInsetsOf(context).bottom == 0)
          Text(
          l.ecoCaution,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 13.5, height: 1.3, color: AppColors.muted),
        ),
      ],
      children: [
        if (_turns.isEmpty) ...[
          Heading(l.ecoTitle),
          Text(l.ecoIntro,
              style: const TextStyle(fontSize: 17, height: 1.45)),
          Panel(
            children: [
              for (final (i, (icon, tone, q)) in ready.indexed)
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
        // Sohbet sırası: eski yukarıda, yeni altta.
        for (final t in _turns) _turn(context, t),
      ],
    );
  }

  /// Sohbetin adı; dokununca adını değiştir, kopyala, paylaş.
  Widget _title(BuildContext context, PlanStore store) {
    final l = context.l10n;
    final c = store.chat(_chat);
    if (c == null) return const SizedBox.shrink();
    return PopupMenuButton<int>(
      enabled: !_busy,
      onSelected: (i) => switch (i) {
        0 => renameChat(context, c),
        1 => _copy(_whole),
        _ => _share(_whole),
      },
      itemBuilder: (_) => [
        for (final (i, (icon, text)) in [
          (Icons.edit_outlined, l.chatRename),
          (Icons.copy_rounded, l.copy),
          (Icons.ios_share_rounded, l.share),
        ].indexed)
          PopupMenuItem(
            value: i,
            child: Row(
              spacing: 12,
              children: [Icon(icon, size: 21), Flexible(child: Text(text))],
            ),
          ),
      ],
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              c.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
            ),
          ),
          const Icon(Icons.expand_more_rounded, size: 20, color: AppColors.muted),
        ],
      ),
    );
  }

  Widget _small(IconData icon, String label, VoidCallback onTap) => IconButton(
        tooltip: label,
        iconSize: 20,
        color: AppColors.muted,
        onPressed: onTap,
        icon: Icon(icon),
      );

  Widget _turn(BuildContext context, _Turn t) {
    final l = context.l10n;
    final done = t.saved?.done ?? false;
    final store = AppScope.of(context).store;
    return Column(
      key: t.key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        // Düğmeyle onaylandıysa yazılmış bir soru yoktur.
        if (t.question.isNotEmpty) Padding(
          padding: const EdgeInsetsDirectional.only(start: 48),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xFFCFE3E7),
                borderRadius: BorderRadiusDirectional.only(
                  topStart: Radius.circular(20),
                  topEnd: Radius.circular(20),
                  bottomStart: Radius.circular(20),
                  bottomEnd: Radius.circular(6),
                ),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Text(
                  t.question,
                  style: const TextStyle(fontSize: 17, height: 1.35),
                ),
              ),
            ),
          ),
        ),
        Material(
          color: done ? const Color(0xFFD9EDE6) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          elevation: done ? 0 : 6,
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
                              ? (t.month ? l.ecoLimitMonth : l.ecoLimit)
                              : l.ecoFail,
                      style: const TextStyle(
                          fontSize: 17, height: 1.45, color: AppColors.muted),
                    ),
            ),
          ),
        ),
        // Hesap yapay zekadan değil, uygulamadan: toplamı her zaman tutar.
        if (t.saved?.math case final List<(String, String, String)> math
            when math.isNotEmpty)
          Panel(
            children: [
              for (final (i, (label, below, amount)) in math.indexed)
                AmountRow(
                  first: i == 0,
                  label: label,
                  below: below.isEmpty ? null : below,
                  amount: amount,
                  total: i > 0 && label == l.safeRow,
                  actionIcon: Icons.chevron_right_rounded,
                  onTap: () => showFreeMath(context),
                ),
            ],
          ),
        if (t.commands.isNotEmpty) ...[
          Panel(
            children: [
              for (final (i, c) in t.commands.indexed)
                CommandRow(c, first: i == 0, onTap: () => _apply(t, [c])),
            ],
          ),
          FilledButton.icon(
            onPressed: _busy ? null : () => _apply(t, t.commands),
            icon: const Icon(Icons.check_rounded),
            label: Text(l.ecoConfirm),
          ),
        ] else if (t.text != null && done && _last?.$1 == t && _undoable(store))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _undo,
              icon: const Icon(Icons.undo_rounded),
              label: Text(l.undo),
            ),
          )
        else if (t.text != null && !done)
          Row(
            children: [
              _small(Icons.copy_rounded, l.copy, () => _copy(t.text!)),
              _small(Icons.ios_share_rounded, l.share, () => _share(t.text!)),
            ],
          ),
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
