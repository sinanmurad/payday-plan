import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/chats.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Kayıtlı sohbetler: aç, adını değiştir, sil. Seçilenin kimliğiyle kapanır.
class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key, this.open});

  /// Şu an açık olan sohbet.
  final String? open;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final chats = AppScope.of(context).store.chats;
    return PageFrame(
      top: const BackRow(),
      children: [
        Heading(l.chatList),
        Text(
          chats.isEmpty ? l.chatNone : l.chatKept,
          style: const TextStyle(
              fontSize: 16, height: 1.45, color: AppColors.muted),
        ),
        if (chats.isNotEmpty)
          Panel(
            children: [
              for (final (i, c) in chats.indexed)
                Row(
                  children: [
                    Expanded(
                      child: LookRow(
                        first: i == 0,
                        look: Look.of(
                          c.linked.isEmpty
                              ? Icons.chat_bubble_rounded
                              : Icons.link_rounded,
                          c.id == open ? Look.green : Look.blue,
                        ),
                        title: c.title,
                        below: context.dates.short(c.day),
                        amount: '',
                        onTap: () => Navigator.of(context).pop(c.id),
                      ),
                    ),
                    PopupMenuButton<bool>(
                      icon: const Icon(Icons.more_vert_rounded,
                          color: AppColors.muted),
                      onSelected: (rename) =>
                          rename ? _rename(context, c) : _delete(context, c),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: true, child: Text(l.chatRename)),
                        PopupMenuItem(value: false, child: Text(l.delete)),
                      ],
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _rename(BuildContext context, Chat c) async {
    final store = AppScope.read(context).store;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(c.title),
    );
    final title = name?.trim() ?? '';
    if (title.isNotEmpty) await store.renameChat(c.id, Chat.titleOf(title));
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
    if (yes == true) await store.deleteChat(c.id);
  }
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
