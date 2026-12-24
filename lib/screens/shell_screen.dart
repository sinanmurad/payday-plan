import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'path_screen.dart';
import 'plan_screen.dart';

/// Dört sekme: bugün, maaşlar, yol, geçmiş.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.tab = 0});
  final int tab;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  late int _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final items = [
      (Icons.today_outlined, Icons.today_rounded, l.tabToday),
      (Icons.show_chart_rounded, Icons.show_chart_rounded, l.tabPlan),
      (Icons.flag_outlined, Icons.flag_rounded, l.tabPath),
      (Icons.history_rounded, Icons.history_rounded, l.tabHistory),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: switch (_tab) {
          1 => const PlanScreen(tab: true),
          2 => const PathScreen(),
          3 => const HistoryScreen(),
          _ => const HomeScreen(),
        },
        bottomNavigationBar: Material(
          color: Colors.white,
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                for (final (i, (icon, active, label)) in items.indexed)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == _tab,
                      child: InkWell(
                        onTap: () => setState(() => _tab = i),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 9, 4, 7),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 2,
                            children: [
                              Icon(
                                i == _tab ? active : icon,
                                size: 25,
                                color: i == _tab
                                    ? AppColors.green
                                    : AppColors.muted,
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: i == _tab
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: i == _tab
                                        ? AppColors.green
                                        : AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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
