import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/chats.dart';
import '../engine/command.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Kayıtlı sohbetler, sohbetin yanından açılır: yeni, ara, seç; üç noktadan
/// adını değiştir ya da sil.
class ChatDrawer extends StatefulWidget {
  const ChatDrawer({
    super.key,
    required this.open,
    required this.onOpen,
    required this.onNew,
    required this.onDeleted,
  });

  /// Şu an açık olan sohbet.
  final String? open;
  final void Function(String id) onOpen;
  final VoidCallback onNew;
  final void Function(String id) onDeleted;

  @override
  State<ChatDrawer> createState() => _ChatDrawerState();
}

class _ChatDrawerState extends State<ChatDrawer> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Chat c, String q) =>
      foldText(c.title).contains(q) ||
      c.turns.any((t) =>
          foldText(t.question).contains(q) || foldText(t.text).contains(q));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    final q = foldText(_search.text.trim());
    final chats = [
      for (final c in store.chats)
        if (q.isEmpty || _matches(c, q)) c,
    ];
    final today = store.today;
    String group(Chat c) => switch (c.day.daysUntil(today)) {
          <= 0 => l.tabToday,
          1 => l.chatYesterday,
          < 7 => l.chatWeek,
          _ => l.chatOlder,
        };
    final rows = <Widget>[];
    String? last;
    for (final c in chats) {
      final g = group(c);
      if (g != last) {
        rows.add(Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 4),
          child: Text(g,
              style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted)),
        ));
        last = g;
      }
      rows.add(_row(context, c));
    }
    return Drawer(
      backgroundColor: AppColors.ground,
      width: (MediaQuery.sizeOf(context).width * .86).clamp(0, 360).toDouble(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Text(l.chatList, style: display(26)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onNew();
                },
                icon: const Icon(Icons.add_comment_outlined),
                label: Text(l.chatNew),
              ),
            ),
            if (store.chats.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: l.chatSearch,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  if (chats.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(l.chatNone,
                          style: const TextStyle(
                              fontSize: 16, color: AppColors.muted)),
                    ),
                  ...rows,
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(l.chatKept,
                  style: const TextStyle(
                      fontSize: 13.5, height: 1.35, color: AppColors.muted)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Chat c) {
    final l = context.l10n;
    final on = c.id == widget.open;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListTile(
        selected: on,
        selectedTileColor: const Color(0xFFCFE3E7),
        selectedColor: AppColors.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsetsDirectional.only(start: 12),
        title: Text(
          c.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: 16.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500),
        ),
        onTap: () {
          Navigator.of(context).pop();
          widget.onOpen(c.id);
        },
        trailing: PopupMenuButton<bool>(
          icon: const Icon(Icons.more_vert_rounded, color: AppColors.muted),
          onSelected: (rename) =>
              rename ? renameChat(context, c) : _delete(context, c),
          itemBuilder: (_) => [
            PopupMenuItem(value: true, child: Text(l.chatRename)),
            PopupMenuItem(value: false, child: Text(l.delete)),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, Chat c) async {
    final l = context.l10n;
    final store = AppScope.read(context).store;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(c.title),
        content: Text(l.chatDeleteAsk),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.warnText),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await store.deleteChat(c.id);
    widget.onDeleted(c.id);
  }
}

Future<void> renameChat(BuildContext context, Chat c) async {
  final store = AppScope.read(context).store;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(c.title),
  );
  final title = name?.trim() ?? '';
  if (title.isNotEmpty) await store.renameChat(c.id, Chat.titleOf(title));
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.name);
  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _field = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.chatRename),
      content: TextField(
        controller: _field,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(counterText: ''),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_field.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}

/// Bu sohbete hangi eski sohbetler bağlansın? Seçim listesiyle kapanır.
class LinkChatsScreen extends StatefulWidget {
  const LinkChatsScreen({super.key, required this.selected, this.open});

  final List<String> selected;
  final String? open;

  @override
  State<LinkChatsScreen> createState() => _LinkChatsScreenState();
}

class _LinkChatsScreenState extends State<LinkChatsScreen> {
  late final _chosen = [...widget.selected];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final chats = [
      for (final c in AppScope.of(context).store.chats)
        if (c.id != widget.open) c,
    ];
    return PageFrame(
      top: const BackRow(),
      bottom: [
        if (chats.isNotEmpty)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_chosen),
            child: Text(l.save),
          ),
      ],
      children: [
        Heading(l.chatLink),
        Text(
          chats.isEmpty ? l.chatNone : l.chatLinkHint,
          style: const TextStyle(
              fontSize: 16, height: 1.45, color: AppColors.muted),
        ),
        if (chats.isNotEmpty)
          Panel(
            children: [
              for (final c in chats)
                CheckboxListTile(
                  value: _chosen.contains(c.id),
                  activeColor: AppColors.green,
                  title: Text(c.title,
                      style: const TextStyle(
                          fontSize: 17,
                          height: 1.25,
                          fontWeight: FontWeight.w700)),
                  subtitle: Text(context.dates.short(c.day)),
                  onChanged: _chosen.contains(c.id)
                      ? (_) => setState(() => _chosen.remove(c.id))
                      : _chosen.length >= Chat.maxLinks
                          ? null
                          : (_) => setState(() => _chosen.add(c.id)),
                ),
            ],
          ),
      ],
    );
  }
}
