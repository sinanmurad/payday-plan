import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../engine/money.dart';
import '../theme.dart';

/// Kayan içerik + altta sabit düğmeler. Büyük yazı boyutunda da taşmaz.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.children,
    this.bottom = const [],
    this.background = AppColors.ground,
    this.gap = 20,
    this.top,
    this.bleed,
    this.pinned = false,
    this.scroll,
    this.drawer,
    this.latest = false,
  });

  /// Sohbet: sayfa sona bağlıdır. Mesaj, klavye ya da cevap yeri oynatmaz.
  final bool latest;

  /// Baştan açılan yan menü; düğmesi [top] içindedir.
  final Widget? drawer;

  final ScrollController? scroll;

  /// Alt kısımda yazı alanı var: klavye açılınca da yerinde kalır.
  final bool pinned;

  /// Kenar boşluksuz, içeriğin altında.
  final Widget? bleed;

  final List<Widget> children;
  final List<Widget> bottom;
  final Color background;
  final double gap;

  /// Geri / kapat / ayarlar satırı.
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final dark = background.computeLuminance() < 0.3;
    // Küçük telefonda ya da büyük yazıda alttaki düğmeler sayfayla kayar.
    final media = MediaQuery.of(context);
    final inline = !pinned && media.size.height / media.textScaler.scale(1) < 560;
    final keyboardOpen = media.viewInsets.bottom > 0;
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: bottom,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: background,
        drawer: drawer,
        // Kenardan çekmek telefonda "geri" demektir.
        drawerEnableOpenDragGesture: false,
        body: SafeArea(
          // Alttaki menünün altına kayan içerik için yer içeride bırakılır.
          bottom: bottom.isNotEmpty,
          child: Column(
            children: [
              if (top != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(width: double.infinity, child: top),
                ),
              Expanded(
                child: LayoutBuilder(builder: (_, box) => SingleChildScrollView(
                  key: ValueKey(latest),
                  controller: scroll,
                  reverse: latest,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  // Kısa sohbet yine yukarıdan başlar.
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: latest ? box.maxHeight : 0),
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                            24, top == null ? 20 : 4, 24, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: gap,
                          children: [
                            ...children,
                            if (inline && bottom.isNotEmpty) footer,
                          ],
                        ),
                      ),
                      ?bleed,
                      if (bottom.isEmpty)
                        SizedBox(height: MediaQuery.paddingOf(context).bottom),
                    ],
                  ),
                  ),
                )),
              ),
              if (!inline && (pinned || !keyboardOpen) && bottom.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Üstünde sayfa açılmışsa geri düğmesi, sekmeyse hiçbir şey.
Widget? backIfPushed(BuildContext context) =>
    (ModalRoute.of(context)?.canPop ?? false) ? const BackRow() : null;

/// Renkli kare içinde simge.
class Tile extends StatelessWidget {
  const Tile(this.look, {super.key, this.size = 44, this.round = false});
  final Look look;
  final double size;
  final bool round;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: look.back,
          borderRadius: BorderRadius.circular(round ? size / 2 : size * .32),
        ),
        child: Icon(look.icon, size: size * .54, color: look.front),
      );
}

/// Bir ödemenin ya da türün simgesi ve renkleri.
class Look {
  const Look(this.icon, this.back, this.front);
  final IconData icon;
  final Color back;
  final Color front;

  static const yellow = (Color(0xFFFFE9A8), Color(0xFF7D5200));
  static const red = (Color(0xFFFFD9CF), Color(0xFFA83419));
  static const blue = (Color(0xFFD5E6F7), Color(0xFF1D5188));
  static const violet = (Color(0xFFE4DCF8), Color(0xFF5B3FA0));
  static const green = (Color(0xFFCDEEE0), Color(0xFF0B6146));
  static const pink = (Color(0xFFFFDBE6), Color(0xFFA32358));
  static const grey = (Color(0xFFE3EAEC), Color(0xFF3B5962));

  static Look of(IconData icon, (Color, Color) tone) =>
      Look(icon, tone.$1, tone.$2);
}

/// Simge, ad, alt satır, tutar.
class LookRow extends StatelessWidget {
  const LookRow({
    super.key,
    required this.look,
    required this.title,
    required this.below,
    required this.amount,
    this.first = false,
    this.onTap,
    this.color,
  });

  final Look look;
  final String title;
  final String below;
  final String amount;
  final bool first;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Row(
              spacing: 13,
              children: [
                Tile(look),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 17,
                              height: 1.25,
                              fontWeight: FontWeight.w700)),
                      if (below.isNotEmpty) Text(below,
                          style: const TextStyle(
                              fontSize: 14.5,
                              height: 1.3,
                              color: AppColors.muted)),
                    ],
                  ),
                ),
                Text(amount,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: color)),
              ],
            ),
          ),
        ),
      );
}

class BackRow extends StatelessWidget {
  const BackRow({super.key, this.color = AppColors.ink, this.close = false});
  final Color color;
  final bool close;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: IconButton(
          tooltip: close
              ? MaterialLocalizations.of(context).closeButtonTooltip
              : MaterialLocalizations.of(context).backButtonTooltip,
          color: color,
          iconSize: 26,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(close ? Icons.close_rounded : Icons.arrow_back_rounded),
        ),
      );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.size = 32, this.color});
  final String text;
  final double size;
  final Color? color;

  /// Sıkı harf aralığı yalnızca alfabesi buna uyan dillerde.
  static bool narrow(BuildContext context) =>
      !const {'ar', 'ja', 'ko'}.contains(context.lang.split('-').first);

  @override
  Widget build(BuildContext context) {
    final dar = narrow(context);
    return Semantics(
      header: true,
      child: Text(
        text,
        style: dar
            ? display(size, color: color)
            : TextStyle(
                fontSize: size,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: color,
              ),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.color = Colors.white});
  final List<Widget> children;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: AppColors.lift,
        ),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );
}

/// "Kira, 1 Şubat ........ −$1.420"
class AmountRow extends StatelessWidget {
  const AmountRow({
    super.key,
    required this.label,
    required this.amount,
    this.first = false,
    this.total = false,
    this.onTap,
    this.lineColor = AppColors.line,
    this.totalLine = AppColors.ink,
    this.amountColor,
    this.actionIcon = Icons.edit_outlined,
    this.below,
  });

  /// Adın altındaki küçük satır.
  final String? below;

  final String label;
  final String amount;
  final bool first;
  final bool total;
  final VoidCallback? onTap;
  final Color lineColor;
  final Color totalLine;
  final Color? amountColor;
  final IconData actionIcon;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      constraints: const BoxConstraints(minHeight: 46),
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(
                top: BorderSide(
                  color: total ? totalLine : lineColor,
                  width: total ? 2 : 1,
                ),
              ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text.rich(
              TextSpan(
                text: label,
                children: [
                  if (below != null)
                    TextSpan(
                      text: '\n$below',
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
              style: TextStyle(
                fontSize: total ? 17 : 16,
                fontWeight: total ? FontWeight.w700 : FontWeight.w500,
              ),
            )),
          ),
          const SizedBox(width: 12),
          Text(
            amount,
            style: TextStyle(
              fontSize: total ? 17 : 16,
              fontWeight: FontWeight.w700,
              color: amountColor,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(actionIcon, size: 18, color: AppColors.muted),
          ],
        ],
      ),
    );
    if (onTap == null) return MergeSemantics(child: row);
    return InkWell(onTap: onTap, child: MergeSemantics(child: row));
  }
}

/// İnce ilerleme çubuğu.
class Meter extends StatelessWidget {
  const Meter(this.value, {super.key, this.color = AppColors.green});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: ColoredBox(
            color: AppColors.line,
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: value.isFinite ? value.clamp(0.0, 1.0) : 0,
              child: ColoredBox(color: color, child: const SizedBox.expand()),
            ),
          ),
        ),
      );
}

class Labeled extends StatelessWidget {
  const Labeled({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          child,
        ],
      );
}

class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.label,
    required this.controller,
    required this.money,
    this.error,
    this.autofocus = false,
    this.allowNegative = false,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final Money money;
  final String? error;
  final bool autofocus;
  final bool allowNegative;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Labeled(
        label: label,
        child: Semantics(
          label: label,
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            onChanged: onChanged,
            // iPhone rakam klavyesinde "bitti" tuşu yok.
            onTapOutside: (_) =>
                FocusManager.instance.primaryFocus?.unfocus(),
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.numberWithOptions(
              decimal: money.digits > 0,
              signed: allowNegative,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(
                RegExp('[0-9٠-٩۰-۹０-９.,٫٬ −-]'),
              ),
              LengthLimitingTextInputFormatter(16),
            ],
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              // Para simgesi kutu boşken de görünsün.
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixText: '${money.symbol} ',
              prefixStyle: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
              errorText: error,
              errorMaxLines: 2,
            ),
          ),
        ),
      );
}

/// Metin kutusu gibi görünen seçici (tarih, sıklık, para birimi).
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = false,
    this.error,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool placeholder;
  final String? error;

  @override
  Widget build(BuildContext context) => Labeled(
        label: label,
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(errorText: error, errorMaxLines: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: placeholder ? AppColors.muted : null,
                      ),
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Kısa listeden seçim.
Future<T?> pickFrom<T>(
  BuildContext context, {
  required List<T> options,
  required T? selected,
  required String Function(T) label,
}) =>
    showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: options.length > 7,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            for (final o in options)
              ListTile(
                title: Text(
                  label(o),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: o == selected
                    ? const Icon(Icons.check_rounded, color: AppColors.green)
                    : null,
                selected: o == selected,
                onTap: () => Navigator.of(context).pop(o),
              ),
          ],
        ),
      ),
    );

/// Klavyeyle birlikte yukarı kayan alt sayfa.
Future<T?> showFormSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: child,
          ),
        ),
      ),
    );

void showNote(BuildContext context, String text,
    {String? action, VoidCallback? onAction}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        action: action == null
            ? null
            : SnackBarAction(label: action, onPressed: onAction ?? () {}),
      ),
    );
}

extension SheetMoney on BuildContext {
  /// Kayıtlı para birimiyle.
  Money get planMoney =>
      money(AppScope.of(this).store.data?.currency ?? 'USD');
}
