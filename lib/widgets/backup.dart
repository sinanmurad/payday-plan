import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/backup_files.dart';
import 'common.dart';

Future<void> saveBackup(BuildContext context) async {
  final store = AppScope.read(context).store;
  final text = store.exportText();
  if (text == null) return;
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null
      ? const Rect.fromLTWH(0, 0, 1, 1)
      : box.localToGlobal(Offset.zero) & box.size;
  await backupFiles.save('Saldovero-${store.today}.json', text, origin);
}

Future<void> restoreBackup(BuildContext context) async {
  final l = context.l10n;
  final store = AppScope.read(context).store;
  final navigator = Navigator.of(context);
  if (store.data != null) {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.backupRestore),
        content: Text(l.backupReplace),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l.backupPick),
          ),
        ],
      ),
    );
    if (yes != true) return;
  }
  String? text;
  try {
    text = await backupFiles.pick();
  } catch (_) {
    text = '';
  }
  if (text == null) return;
  final ok = await store.importText(text);
  if (context.mounted) showNote(context, ok ? l.backupDone : l.backupBad);
  if (ok) navigator.popUntil((r) => r.isFirst);
}
