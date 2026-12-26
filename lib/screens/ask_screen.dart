import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/chats.dart';
import '../engine/command.dart';
import '../services/economist_service.dart';
import '../theme.dart';
import '../widgets/command_rows.dart';
import '../widgets/common.dart';
import '../widgets/economist_card.dart';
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
        text = t.text;

  final key = GlobalKey();

  /// Sohbete yazılmış hali; sonraki soruya bağlam olarak gider.
  ChatTurn? saved;
  String? text;
  List<Command> commands = const [];
  bool failed = false;
  bool limit = false;
  bool get waiting => text == null && !failed && !limit;
}

class _AskScreenState extends State<AskScreen> with WidgetsBindingObserver {
  final _field = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  double _keyboard = 0;
  final _turns = <_Turn>[];

  /// Açık sohbet; ilk cevap gelene kadar kayıt yoktur.
  String? _chat;
  List<String> _linked = const [];

  bool get _busy => _turns.isNotEmpty && _turns.last.waiting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    _scroll.dispose();
    _field.dispose();
    super.dispose();
  }

  /// Klavye yükselirken son mesaj yazı kutusunun üstünde kalır.
  @override
  void didChangeMetrics() {
    final now = View.of(context).viewInsets.bottom;
    final rises = now > _keyboard;
    _keyboard = now;
    if (!rises || !_focus.hasFocus || _turns.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _load(Chat? c) {
    _turns
      ..clear()
      ..addAll([for (final t in c?.turns ?? const <ChatTurn>[]) _Turn.saved(t)]);
    _chat = c?.id;
    _linked = c?.linked ?? const [];
    if (_turns.isNotEmpty) _show(_turns.last, slow: false);
  }

  /// Soruyu ekranın tepesine getirir: cevap baştan okunur.
  void _show(_Turn t, {bool slow = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = t.key.currentContext;
      if (!mounted || at == null) return;
      Scrollable.ensureVisible(
        at,
        duration: slow ? const Duration(milliseconds: 250) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _openChats() async {
    final id = await Navigator.of(context).push(MaterialPageRoute<String>(
        builder: (_) => ChatsScreen(open: _chat)));
    if (!mounted) return;
    final store = AppScope.read(context).store;
    if (id != null) {
      setState(() => _load(store.chat(id)));
    } else if (_chat != null && store.chat(_chat) == null) {
      // Açık olan sohbet listeden silindi.
      setState(() => _load(null));
    } else {
      setState(() => _linked =
          _linked.where((x) => store.chat(x) != null).toList());
    }
  }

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
      final saved = ChatTurn(
        question: q,
        raw: told.raw,
        text: told.text,
        refs: told.refs,
      );
      turn.saved = saved;
      final id = _chat ??= DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      // Ekran kapansa da cevap sohbette kalır.
      final chat = store.chat(id) ??
          Chat(
            id: id,
            title: Chat.titleOf(q),
            day: store.today,
            linked: _linked,
          );
      await store.saveChat(chat.adding(saved, store.today));
      turn.commands = told.commands;
      turn.text = told.text;
    } on AskLimit {
      turn.limit = true;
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
      top: Row(
        children: [
          const Expanded(child: BackRow()),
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
            tooltip: l.chatList,
            color: AppColors.ink,
            iconSize: 26,
            onPressed: _busy ? null : _openChats,
            icon: const Icon(Icons.forum_outlined),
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

  Widget _turn(BuildContext context, _Turn t) {
    final l = context.l10n;
    return Column(
      key: t.key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Padding(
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
