import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Colours of the approved design, one set per brightness.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.paper,
    required this.panel,
    required this.raised,
    required this.ink,
    required this.muted,
    required this.line,
    required this.fieldLine,
    required this.field,
    required this.accent,
    required this.accentSoft,
    required this.amount,
    required this.amountInk,
    required this.primary,
    required this.onPrimary,
    required this.primaryIcon,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.segment,
    required this.card,
    required this.cardLine,
  });

  static const light = AppPalette(
    paper: Color(0xFFF5F8F6),
    panel: Color(0xFFFFFFFF),
    raised: Color(0xFFEAF1EE),
    ink: Color(0xFF14222B),
    muted: Color(0xFF52635E),
    line: Color(0xFFD9E4DF),
    fieldLine: Color(0xFF8A9C95),
    field: Color(0xFFFFFFFF),
    accent: Color(0xFF00746A),
    accentSoft: Color(0xFFDCF3EB),
    amount: Color(0xFFE9F7B4),
    amountInk: Color(0xFF3D4A0C),
    primary: Color(0xFF14222B),
    onPrimary: Color(0xFFFFFFFF),
    primaryIcon: Color(0xFFD4F45F),
    warning: Color(0xFF6E4A0E),
    warningSoft: Color(0xFFF7E9C5),
    danger: Color(0xFFA82A39),
    dangerSoft: Color(0xFFFBE3E5),
    segment: Color(0xFFFFFFFF),
    card: Color(0xFF14222B),
    cardLine: Color(0xFF2C3F49),
  );

  static const dark = AppPalette(
    paper: Color(0xFF101A20),
    panel: Color(0xFF18262C),
    raised: Color(0xFF23363B),
    ink: Color(0xFFEEF8F4),
    muted: Color(0xFFA7BBB4),
    line: Color(0xFF304448),
    fieldLine: Color(0xFF6F8A82),
    field: Color(0xFF142126),
    accent: Color(0xFF70E3CA),
    accentSoft: Color(0xFF24453D),
    amount: Color(0xFF46521B),
    amountInk: Color(0xFFE9F7B4),
    primary: Color(0xFFD4F45F),
    onPrimary: Color(0xFF14222B),
    primaryIcon: Color(0xFF14222B),
    warning: Color(0xFFF0CD7A),
    warningSoft: Color(0xFF443716),
    danger: Color(0xFFFF969F),
    dangerSoft: Color(0xFF4A262B),
    segment: Color(0xFF3E5A60),
    card: Color(0xFF1B3036),
    cardLine: Color(0xFF35505A),
  );

  /// Text on [card], which is dark in both themes.
  static const onCard = Color(0xFFF4FBF8);
  static const onCardMuted = Color(0xFFB9D0C9);
  static const lime = Color(0xFFD4F45F);

  final Color paper;
  final Color panel;
  final Color raised;
  final Color ink;
  final Color muted;
  final Color line;
  final Color fieldLine;
  final Color field;
  final Color accent;
  final Color accentSoft;
  final Color amount;
  final Color amountInk;
  final Color primary;
  final Color onPrimary;
  final Color primaryIcon;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color segment;
  final Color card;
  final Color cardLine;

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

class AppTheme {
  static SystemUiOverlayStyle overlayStyle(Brightness brightness) {
    final icons = brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      statusBarBrightness: brightness,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
    );
  }

  static final light = _theme(AppPalette.light, Brightness.light);
  static final dark = _theme(AppPalette.dark, Brightness.dark);

  static ThemeData _theme(AppPalette p, Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF009B8B),
          brightness: brightness,
        ).copyWith(
          primary: p.accent,
          onPrimary: p.panel,
          secondary: AppPalette.lime,
          surface: p.panel,
          onSurface: p.ink,
          onSurfaceVariant: p.muted,
          outline: p.fieldLine,
          outlineVariant: p.line,
          error: p.danger,
        );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [p],
      scaffoldBackgroundColor: p.paper,
      fontFamily: 'Roboto',
      splashFactory: InkSparkle.splashFactory,
      textTheme: TextTheme(
        headlineSmall: TextStyle(
          color: p.ink,
          fontSize: 27,
          fontWeight: FontWeight.w800,
          height: 1.25,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: p.ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: p.ink,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
        bodyLarge: TextStyle(color: p.ink, fontSize: 16, height: 1.35),
        bodyMedium: TextStyle(color: p.ink, fontSize: 15, height: 1.35),
        bodySmall: TextStyle(color: p.muted, fontSize: 13, height: 1.45),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.field,
        hintStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w400),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 16,
        ),
        border: border(p.fieldLine),
        enabledBorder: border(p.fieldLine),
        focusedBorder: border(p.accent, 2),
        errorBorder: border(p.danger),
        focusedErrorBorder: border(p.danger, 2),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          iconColor: p.primaryIcon,
          disabledBackgroundColor: p.raised,
          disabledForegroundColor: p.muted,
          disabledIconColor: p.muted,
          elevation: 0,
          minimumSize: const Size.fromHeight(56),
          shape: buttonShape,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          side: BorderSide(color: p.fieldLine),
          minimumSize: const Size.fromHeight(52),
          shape: buttonShape,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.panel : p.fieldLine,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? p.accent : Colors.transparent,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accent : p.fieldLine,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.panel,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.panel,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.accentSoft,
        height: 66,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? p.accent : p.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            color: s.contains(WidgetState.selected) ? p.accent : p.muted,
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class AppLayout {
  /// Single-column cap, so forms stay phone-sized on tablets.
  static const maxContentWidth = 560.0;

  /// Two-pane cap.
  static const maxWideWidth = 1080.0;

  /// From this width the navigation moves to a rail beside the content.
  static const railWidth = 720.0;

  /// Content at least this wide shows two panes next to each other.
  static const twoPaneWidth = 760.0;
}
