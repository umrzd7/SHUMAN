import 'package:flutter/material.dart';

/// «Old Money Atelier»: эспрессо, чормағзи дуддодашуда, чарми коняк ва биринҷи кӯҳна.
class C {
  static const bg = Color(0xFF110F0D);
  static const surface = Color(0xFF191612);
  static const surface2 = Color(0xFF231E18);
  static const border = Color(0x24D6C3A5);
  static const borderFocus = Color(0x8CC29B61);
  static const text = Color(0xFFF3ECE1);
  static const sub = Color(0xFFB5A895);
  static const muted = Color(0xFF7E7263);
  static const primary = Color(0xFFC29B61);
  static const primary2 = Color(0xFF9E7A45);
  static const onPrimary = Color(0xFF110F0D);
  static const primarySoft = Color(0xFF2A2219);
  static const accentSoft = Color(0xFF2F2419);
  static const cognac = Color(0xFF6E472B);
  static const danger = Color(0xFFD97A7A);
  static const dangerFill = Color(0xFF8C2D2D);
  static const dangerSoft = Color(0xFF2A1716);
  static const success = Color(0xFFC9B38C);
  static const shadow = Color(0x33000000);
  static const skeleton = Color(0xFF272119);
  static const photoBg = Color(0xFFEFEAE0);
}

const serif = 'Cormorant';
const sans = 'Inter';

const heroGradients = [
  [Color(0xFF2A2016), Color(0xFF4A3420)],
  [Color(0xFF231A12), Color(0xFF6E472B)],
  [Color(0xFF1B1713), Color(0xFF3A2D20)],
];

/// Ҳаракат: нарм, бе ҷаҳиш.
const ease = Curves.easeOutCubic;
const fast = Duration(milliseconds: 160);
const normal = Duration(milliseconds: 260);

ThemeData appTheme() {
  final scheme = const ColorScheme.dark(
    primary: C.primary,
    onPrimary: C.onPrimary,
    secondary: C.cognac,
    onSecondary: C.text,
    surface: C.surface,
    onSurface: C.text,
    error: C.danger,
    onError: C.onPrimary,
    outline: C.border,
    outlineVariant: C.border,
    surfaceTint: Colors.transparent,
    primaryContainer: C.accentSoft,
    onPrimaryContainer: C.text,
    secondaryContainer: C.surface2,
    onSecondaryContainer: C.text,
    surfaceContainerHighest: C.surface2,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: sans, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.bg,
    dividerColor: C.border,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: C.text,
      titleTextStyle: TextStyle(fontFamily: sans, fontSize: 18, fontWeight: FontWeight.w800, color: C.text),
    ),
    // гузариши нарм: экрани нав аз рост бо хира шудан меояд (Android 15), бе «ҷаҳиш»
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
    }),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      hintStyle: const TextStyle(color: C.muted),
      labelStyle: const TextStyle(color: C.sub),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: C.border)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: C.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: C.borderFocus, width: 1.4)),
      errorBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: C.danger)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.surface2,
      contentTextStyle: TextStyle(color: C.text, fontFamily: sans),
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
    // хомӯш/фаъол бояд дар заминаи торик равшан намоён бошад
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? C.primary : C.sub),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? C.primary.withValues(alpha: 0.35) : C.surface2),
      trackOutlineColor:
          WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? C.primary : C.borderFocus),
    ),

    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: C.primary,
      foregroundColor: C.onPrimary,
      elevation: 2,
      focusElevation: 2,
      hoverElevation: 3,
      highlightElevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      extendedTextStyle: const TextStyle(fontFamily: sans, fontWeight: FontWeight.w700, fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.primary,
        foregroundColor: C.onPrimary,
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontFamily: sans, fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.primary)),
    chipTheme: ChipThemeData(
      backgroundColor: C.surface,
      selectedColor: C.accentSoft,
      side: const BorderSide(color: C.border),
      labelStyle: const TextStyle(fontFamily: sans, color: C.text, fontSize: 13),
      checkmarkColor: C.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
    datePickerTheme: const DatePickerThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
  );
}

TextStyle serifStyle(double size, {Color color = C.text, FontWeight weight = FontWeight.w600, double? height}) =>
    TextStyle(fontFamily: serif, fontSize: size, fontWeight: weight, color: color, height: height);

String money(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b смн';
}

Color hexColor(String hex) {
  var h = hex.replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  return Color(int.parse(h, radix: 16));
}
