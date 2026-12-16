import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tokens from the LearnLoop design canvas (light): cream paper, hard black outlines, clay accent.
class C {
  static const bg = Color(0xFFF3F0DC);
  static const panel = Colors.white;
  static const ink = Color(0xFF0B0B0B);
  static const mute = Color(0xFF5C5A4E);
  static const accent = Color(0xFFC47F5C);
  static const green = Color(0xFF3E8E62);
  static const slip = Color(0xFFF5EDA8);
  static const warn = Color(0xFFF59E0B);
  static const marker = Color(0xFFB45309);
  static const track = Color(0xFFE2DEC4);
  static const grid = Color(0xFFE3E0CC);
  static const bad = Color(0xFFB23A24);
  static const covers = [Color(0xFFBBD6EA), Color(0xFFADD8BD), Color(0xFFC4B0F5), Color(0xFFDDD070), Color(0xFFDDB0C5)];
}

TextStyle h1([double size = 44]) => GoogleFonts.inter(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -.045 * size, color: C.ink, height: 1.05);
TextStyle serif(double size, {Color color = C.ink, double? h}) => GoogleFonts.newsreader(fontSize: size, fontWeight: FontWeight.w500, color: color, height: h);
TextStyle hand(double size, {Color color = C.ink, FontWeight w = FontWeight.w500}) => GoogleFonts.caveat(fontSize: size, fontWeight: w, color: color, height: 1.4);

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.light);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: C.accent, primary: C.accent, surface: C.bg),
    textTheme: base.textTheme.apply(bodyColor: C.ink, displayColor: C.ink),
    dividerColor: C.ink,
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.ink)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: C.ink, foregroundColor: Colors.white)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: C.ink, side: const BorderSide(color: C.ink, width: 2))),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: C.ink)),
    iconTheme: const IconThemeData(color: C.ink),
    checkboxTheme: CheckboxThemeData(side: const BorderSide(color: C.ink, width: 2), checkColor: const WidgetStatePropertyAll(Colors.white)),
    sliderTheme: const SliderThemeData(activeTrackColor: C.ink, thumbColor: C.ink, inactiveTrackColor: C.track),
    splashFactory: NoSplash.splashFactory,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.ink,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(backgroundColor: C.panel, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.ink, width: 2.5))),
  );
}

const _hard = BorderSide(color: C.ink, width: 2.5);

class NbCard extends StatelessWidget {
  const NbCard({super.key, required this.child, this.onTap, this.onLongPress, this.padding = const EdgeInsets.all(22), this.color = C.panel, this.border = C.ink, this.shadow = true});
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final EdgeInsets padding;
  final Color color, border;
  final bool shadow;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 2),
          boxShadow: shadow ? const [BoxShadow(color: C.ink, offset: Offset(4, 4))] : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, onLongPress: onLongPress, child: Padding(padding: padding, child: child)),
        ),
      );
}

class NbRow extends StatelessWidget {
  const NbRow({super.key, required this.child, this.onTap, this.color = C.panel, this.border = C.ink, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12)});
  final Widget child;
  final VoidCallback? onTap;
  final Color color, border;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12), border: Border.all(color: border, width: 2.5)),
        child: Material(color: Colors.transparent, borderRadius: BorderRadius.circular(10), clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child))),
      );
}

/// Primary (`go`) and outline (`ol`) buttons.
class NbBtn extends StatelessWidget {
  const NbBtn(this.label, {super.key, this.onTap, this.primary = true, this.icon, this.busy = false, this.small = false});
  final String label;
  final VoidCallback? onTap;
  final bool primary, busy, small;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final off = onTap == null || busy;
    return Semantics(button: true, enabled: !off, label: label.isEmpty ? 'Send' : label, excludeSemantics: true, child: Opacity(
      opacity: off ? .5 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: primary ? C.ink : C.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.ink, width: 2),
          boxShadow: primary ? null : const [BoxShadow(color: C.ink, offset: Offset(2, 2))],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: off ? null : onTap,
            child: Container(
              constraints: BoxConstraints(minHeight: small ? 40 : 48, minWidth: 48),
              padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (busy) Padding(padding: EdgeInsets.only(right: 10), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.5, color: primary ? Colors.white : C.ink)))
                else if (icon != null && label.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(icon, size: 18, color: primary ? Colors.white : C.ink))
                else if (icon != null) Icon(icon, size: 18, color: primary ? Colors.white : C.ink),
                Flexible(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: small ? 14 : 15, color: primary ? Colors.white : C.ink))),
              ]),
            ),
          ),
        ),
      ),
    ));
  }
}

class NbChip extends StatelessWidget {
  const NbChip(this.label, {super.key, this.on = false, this.onTap, this.fill});
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final Color? fill;
  @override
  Widget build(BuildContext context) => Semantics(button: onTap != null, selected: on, label: label, excludeSemantics: true, child: Container(
        decoration: BoxDecoration(
          color: fill ?? (on ? C.ink : C.panel),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: C.ink, width: 2),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(99),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Container(constraints: const BoxConstraints(minHeight: 40), padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fill == null && on ? Colors.white : C.ink))]))),
        ),
      ));
}

class Lb extends StatelessWidget {
  const Lb(this.text, {super.key, this.color = C.mute});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .72, color: color));
}

class NbField extends StatelessWidget {
  const NbField({super.key, required this.controller, this.hint, this.lines = 1, this.maxLines, this.onSubmitted, this.obscure = false, this.suffix, this.onChanged, this.autofocus = false, this.size = 15});
  final TextEditingController controller;
  final String? hint;
  final int lines;
  final int? maxLines;
  final bool obscure, autofocus;
  final ValueChanged<String>? onSubmitted, onChanged;
  final Widget? suffix;
  final double size;
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        minLines: lines,
        maxLines: obscure ? 1 : (maxLines ?? (lines == 1 ? 1 : null)),
        obscureText: obscure,
        autofocus: autofocus,
        onSubmitted: onSubmitted,
        onChanged: onChanged,
        style: TextStyle(fontSize: size, color: C.ink),
        cursorColor: C.ink,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: C.mute),
          suffixIcon: suffix,
          filled: true,
          fillColor: Colors.white,
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: _hard),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: _hard),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.accent, width: 2.5)),
        ),
      );
}

class NbSwitch extends StatelessWidget {
  const NbSwitch(this.value, this.onChanged, {super.key});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => onChanged(!value),
        child: Container(
          width: 52, height: 30, padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: value ? C.accent : C.track, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.ink, width: 2.5)),
          child: AnimatedAlign(duration: const Duration(milliseconds: 150), alignment: value ? Alignment.centerRight : Alignment.centerLeft, child: Container(width: 18, height: 18, decoration: BoxDecoration(color: value ? C.ink : Colors.white, shape: BoxShape.circle, border: Border.all(color: C.ink, width: 2)))),
        ),
      );
}

class Seg<T> extends StatelessWidget {
  const Seg({super.key, required this.options, required this.value, required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: C.panel, border: Border.all(color: C.ink, width: 2), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final e in options.entries)
            GestureDetector(
              onTap: () => onChanged(e.key),
              child: Container(
                constraints: const BoxConstraints(minHeight: 38),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: e.key == value ? C.ink : Colors.transparent, borderRadius: BorderRadius.circular(7)),
                child: Text(e.value, style: TextStyle(fontSize: 14, color: e.key == value ? Colors.white : C.mute, fontWeight: e.key == value ? FontWeight.w700 : FontWeight.w400)),
              ),
            ),
        ]),
      );
}

class Centered extends StatelessWidget {
  const Centered({super.key, required this.child, this.max = 1100});
  final Widget child;
  final double max;
  @override
  Widget build(BuildContext context) => Align(alignment: Alignment.topCenter, heightFactor: 1, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child));
}

/// Short note. Errors stay longer and can be dismissed.
void toast(BuildContext c, String m, {bool error = false}) {
  final sm = ScaffoldMessenger.of(c);
  sm.hideCurrentSnackBar();
  sm.showSnackBar(SnackBar(
    content: Text(m),
    duration: Duration(seconds: error ? 12 : 4),
    backgroundColor: error ? C.bad : null,
    action: error ? SnackBarAction(label: 'Dismiss', textColor: Colors.white, onPressed: sm.hideCurrentSnackBar) : null,
  ));
}
