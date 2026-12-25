import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/flow.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/spend_sheet.dart';
import 'calendar_screen.dart';
import 'cards_screen.dart';
import 'flow_screen.dart';
import 'home_screen.dart';

/// Dört sekme, ortada harcama düğmesi.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _tab = 0;

  static const _screens = [
    HomeScreen(),
    CalendarScreen(),
    FlowScreen(unit: FlowUnit.month),
    CardsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tabs = [
      (Icons.home_rounded, l.tabToday),
      (Icons.calendar_month_rounded, l.tabCalendar),
      (Icons.bar_chart_rounded, l.tabHistory),
      (Icons.credit_card_rounded, l.tabCards),
    ];
    Widget tab(int i) {
      final on = i == _tab;
      final (icon, label) = tabs[i];
      final ink = on ? AppColors.ink : const Color(0xFF56717A);
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkResponse(
            onTap: () => setState(() => _tab = i),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  width: 52,
                  height: 30,
                  decoration: BoxDecoration(
                    color: on ? const Color(0xFFD6ECEC) : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(icon, size: 24, color: ink),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                        color: ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      backgroundColor: AppColors.ground,
      body: _screens[_tab],
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 22),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: [
                  BoxShadow(color: Color(0x240D3640), blurRadius: 30, offset: Offset(0, -6)),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 64,
                    child: Row(
                      children: [
                        const SizedBox(width: 6),
                        tab(0),
                        tab(1),
                        const SizedBox(width: 76),
                        tab(2),
                        tab(3),
                        const SizedBox(width: 6),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: 62,
              height: 62,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.gold,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x8CD68C0A),
                      blurRadius: 16,
                      spreadRadius: -3,
                      offset: Offset(0, 8)),
                ],
              ),
              child: IconButton(
                tooltip: l.spentSomething,
                iconSize: 32,
                color: AppColors.ink,
                onPressed: () =>
                    showFormSheet<void>(context, SpendSheet(host: context)),
                icon: const Icon(Icons.add_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
