import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/backup.dart';
import '../widgets/common.dart';
import 'ask_screen.dart';
import 'privacy_screen.dart';
import 'setup_screen.dart';
import 'subscribe_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = AppScope.of(context);
    void push(Widget s) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => s));

    Widget tile(String text, VoidCallback onTap, {Color? color}) => ListTile(
          title: Text(
            text,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          onTap: onTap,
        );

    return PageFrame(
      top: const BackRow(),
      children: [
        Heading(l.settingsTitle),
        Panel(
          children: [
            tile(l.changeNumbers, () => push(const SetupScreen(editing: true))),
            if (scope.subscription.isPro.value == true)
              SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              title: Text(
                l.remindersSetting,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              value: scope.store.remindersOn ?? false,
              onChanged: (on) async {
                if (!on) return scope.store.setReminders(false);
                final ok = await scope.reminders.askPermission();
                await scope.store.setReminders(ok);
                if (!ok && context.mounted) {
                  showNote(context, l.remindersBlocked);
                }
              },
            ),
            if (scope.subscription.isPro.value == true)
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                title: Text(
                  l.ecoSetting,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w600),
                ),
                value: scope.store.economistOn ?? false,
                // Açmak izin ekranından geçer.
                onChanged: (on) => on
                    ? push(const AskScreen())
                    : scope.store.setEconomist(false),
              ),
          ],
        ),
        Panel(
          children: [
            tile(
              l.manageSubscription,
              () => openUrl(
                defaultTargetPlatform == TargetPlatform.android
                    ? AppConfig.manageUrlAndroid
                    : AppConfig.manageUrlIos,
              ),
            ),
            tile(l.restore, () async {
              final ok = await scope.subscription.restore();
              if (!ok && context.mounted) showNote(context, l.restoreNone);
            }),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Panel(
              children: [
                tile(l.backupSave, () => saveBackup(context)),
                tile(l.backupRestore, () => restoreBackup(context)),
              ],
            ),
            Text(
              l.backupHint,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        Panel(
          children: [
            tile(l.privacy, () => push(const PrivacyScreen())),
            tile(l.terms, openTerms),
          ],
        ),
        Panel(
          children: [
            tile(l.eraseAll, () => _erase(context), color: AppColors.warnText),
          ],
        ),
        Text(
          l.notAdvice,
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }

  Future<void> _erase(BuildContext context) async {
    final l = context.l10n;
    final scope = AppScope.read(context);
    final navigator = Navigator.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.eraseAll),
        content: Text(l.eraseConfirm),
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
    await scope.reminders.cancelAll();
    await scope.store.eraseAll();
    navigator.popUntil((r) => r.isFirst);
  }
}
