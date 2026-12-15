import 'package:flutter/material.dart';

/// Рангҳои мавзӯъ. Ду палитра: торик («Old Money Atelier» — эспрессо, чормағз, коняк, биринҷ)
/// ва равшан (каймоқӣ, қаҳваранг, тиллоии тира). [C.apply] палитраро иваз мекунад; пас аз он
/// барнома аз нав кашида мешавад (main.dart → rebuildAll).
class _Palette {
  final Color bg, surface, surface2, border, borderFocus, text, sub, muted, primary, primary2, onPrimary;
  final Color primarySoft, accentSoft, cognac, danger, dangerFill, dangerSoft, success, shadow, skeleton, photoBg;
  const _Palette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.borderFocus,
    required this.text,
    required this.sub,
    required this.muted,
    required this.primary,
    required this.primary2,
    required this.onPrimary,
    required this.primarySoft,
    required this.accentSoft,
    required this.cognac,
    required this.danger,
    required this.dangerFill,
    required this.dangerSoft,
    required this.success,
    required this.shadow,
    required this.skeleton,
    required this.photoBg,
  });
}

const _dark = _Palette(
  bg: Color(0xFF110F0D),
  surface: Color(0xFF191612),
  surface2: Color(0xFF231E18),
  border: Color(0x24D6C3A5),
  borderFocus: Color(0x8CC29B61),
  text: Color(0xFFF3ECE1),
  sub: Color(0xFFB5A895),
  muted: Color(0xFF7E7263),
  primary: Color(0xFFC29B61),
  primary2: Color(0xFF9E7A45),
  onPrimary: Color(0xFF110F0D),
  primarySoft: Color(0xFF2A2219),
  accentSoft: Color(0xFF2F2419),
  cognac: Color(0xFF6E472B),
  danger: Color(0xFFD97A7A),
  dangerFill: Color(0xFF8C2D2D),
  dangerSoft: Color(0xFF2A1716),
  success: Color(0xFFC9B38C),
  shadow: Color(0x33000000),
  skeleton: Color(0xFF272119),
  photoBg: Color(0xFFEFEAE0),
);

const _light = _Palette(
  bg: Color(0xFFF6F1E9),
  surface: Color(0xFFFFFCF7),
  surface2: Color(0xFFEFE7DA),
  border: Color(0x2E5A4630),
  borderFocus: Color(0xA6A57A3F),
  text: Color(0xFF1E1813),
  sub: Color(0xFF6B5D4D),
  muted: Color(0xFF9C8D7A),
  primary: Color(0xFFA57A3F),
  primary2: Color(0xFF86622F),
  onPrimary: Color(0xFFFFFCF7),
  primarySoft: Color(0xFFF1E5D1),
  accentSoft: Color(0xFFF3E7D3),
  cognac: Color(0xFFE7D2BC),
  danger: Color(0xFFB8463F),
  dangerFill: Color(0xFFF2D3CF),
  dangerSoft: Color(0xFFFBECEA),
  success: Color(0xFF5F7A3F),
  shadow: Color(0x1F3B2A17),
  skeleton: Color(0xFFEAE1D3),
  photoBg: Color(0xFFEFEAE0),
);

class C {
  /// Ҳоло мавзӯи равшан аст?
  static bool light = false;
  static _Palette _p = _dark;

  static void apply({required bool light}) {
    C.light = light;
    _p = light ? _light : _dark;
  }

  static Color get bg => _p.bg;
  static Color get surface => _p.surface;
  static Color get surface2 => _p.surface2;
  static Color get border => _p.border;
  static Color get borderFocus => _p.borderFocus;
  static Color get text => _p.text;
  static Color get sub => _p.sub;
  static Color get muted => _p.muted;
  static Color get primary => _p.primary;
  static Color get primary2 => _p.primary2;
  static Color get onPrimary => _p.onPrimary;
  static Color get primarySoft => _p.primarySoft;
  static Color get accentSoft => _p.accentSoft;
  static Color get cognac => _p.cognac;
  static Color get danger => _p.danger;
  static Color get dangerFill => _p.dangerFill;
  static Color get dangerSoft => _p.dangerSoft;
  static Color get success => _p.success;
  static Color get shadow => _p.shadow;
  static Color get skeleton => _p.skeleton;
  static Color get photoBg => _p.photoBg;

  /// Логотип: сафед дар торик, тиллоӣ дар равшан.
  static String get logo => light ? 'assets/images/logo_dark.png' : 'assets/images/logo_light.png';

  /// Ранги торики баннер/градиент дар мавзӯи равшан нарм (каймоқӣ) мешавад, то матни тира хонда шавад.
  static Color tone(Color c) => light ? Color.lerp(c, const Color(0xFFFFFCF7), 0.80)! : c;
  static List<Color> tones(List<Color> l) => [for (final c in l) tone(c)];
}

/// Номи мавзӯъҳо (барои танзимот).
const themeNames = {'dark': 'Торик', 'light': 'Равшан', 'system': 'Мисли телефон'};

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
  final scheme = (C.light ? const ColorScheme.light() : const ColorScheme.dark()).copyWith(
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
  final base = ThemeData(
      useMaterial3: true, colorScheme: scheme, fontFamily: sans, brightness: C.light ? Brightness.light : Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.bg,
    dividerColor: C.border,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: C.text,
      titleTextStyle: TextStyle(fontFamily: sans, fontSize: 18, fontWeight: FontWeight.w800, color: C.text),
    ),
    // гузариши нарм: экрани нав аз рост бо хира шудан меояд (Android 15), бе «ҷаҳиш»
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(backgroundColor: C.bg),
    }),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      hintStyle: TextStyle(color: C.muted),
      labelStyle: TextStyle(color: C.sub),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.border)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.borderFocus, width: 1.4)),
      errorBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.danger)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.surface2,
      contentTextStyle: TextStyle(color: C.text, fontFamily: sans),
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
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
      side: BorderSide(color: C.border),
      labelStyle: TextStyle(fontFamily: sans, color: C.text, fontSize: 13),
      checkmarkColor: C.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dialogTheme: DialogThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
    datePickerTheme: DatePickerThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
  );
}

TextStyle serifStyle(double size, {Color? color, FontWeight weight = FontWeight.w600, double? height}) =>
    TextStyle(fontFamily: serif, fontSize: size, fontWeight: weight, color: color ?? C.text, height: height);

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
