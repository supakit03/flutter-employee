import 'package:material_ui/material_ui.dart';

/// BizCore's own colors and shapes (Design Rules, v3.7.2), sized for thumbs.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.page,
    required this.card,
    required this.ink,
    required this.quiet,
    required this.line,
    required this.fill,
    required this.primary,
    required this.link,
    required this.selected,
    required this.success,
    required this.successFill,
    required this.warning,
    required this.warningFill,
    required this.danger,
    required this.dangerFill,
  });

  static const light = Palette(
    page: Color(0xFFF7F7F8),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF0A0A0A),
    quiet: Color(0xFF636363),
    line: Color(0xFFE5E5E5),
    fill: Color(0xFFEFEFF0),
    primary: Color(0xFF1447E6),
    link: Color(0xFF1447E6),
    selected: Color(0xFFE8EDFD),
    success: Color(0xFF127036),
    successFill: Color(0xFFE6F4EA),
    warning: Color(0xFF9F4807),
    warningFill: Color(0xFFFDF1E1),
    danger: Color(0xFFB8000A),
    dangerFill: Color(0xFFFDE9E9),
  );

  static const dark = Palette(
    page: Color(0xFF0A0A0A),
    card: Color(0xFF171717),
    ink: Color(0xFFFAFAFA),
    quiet: Color(0xFFA1A1A1),
    line: Color(0xFF2E2E2E),
    fill: Color(0xFF262626),
    primary: Color(0xFF155DFC),
    link: Color(0xFF6BB0FF),
    selected: Color(0xFF142850),
    success: Color(0xFF4ADE80),
    successFill: Color(0xFF12301D),
    warning: Color(0xFFFBBF24),
    warningFill: Color(0xFF33260B),
    danger: Color(0xFFFF7A7D),
    dangerFill: Color(0xFF3A1618),
  );

  /// Under white text, light and dark.
  static const dangerButton = Color(0xFFB8000A);

  final Color page, card, ink, quiet, line, fill;
  final Color primary, link, selected;
  final Color success, successFill, warning, warningFill, danger, dangerFill;

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : other ?? this;
}

abstract final class Sizes {
  static const gutter = 16.0;
  static const radius = 14.0;
  static const button = 52.0;

  /// One column of content stops growing here.
  static const maxWidth = 640.0;

  /// Two columns beside each other stop growing here.
  static const maxColumns = 1040.0;

  /// From here the tabs are at the side instead of the bottom: tablets, and
  /// phones held sideways, where height is scarce.
  static const sideTabs = 600.0;

  /// From here the side tabs have their names beside the icons.
  static const wideTabs = 1100.0;

  /// From here two columns fit beside each other.
  static const columns = 600.0;

  /// From here a list and what was picked from it fit beside each other.
  static const split = 700.0;
}

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sizes.radius));
  final scheme = ColorScheme.fromSeed(seedColor: p.primary, brightness: brightness).copyWith(
    primary: p.primary,
    onPrimary: const Color(0xFFF5F8FF),
    surface: p.page,
    onSurface: p.ink,
    onSurfaceVariant: p.quiet,
    outline: p.line,
    outlineVariant: p.line,
    error: p.danger,
    secondaryContainer: p.selected,
    onSecondaryContainer: p.link,
  );
  const button = TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600);
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );
  final base = ThemeData(brightness: brightness, colorScheme: scheme, fontFamily: 'Inter');
  return base.copyWith(
    extensions: [p],
    scaffoldBackgroundColor: p.page,
    textTheme: base.textTheme
        .copyWith(
          headlineMedium: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.2),
          titleLarge: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.25),
          titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.1, height: 1.3),
          bodyLarge: const TextStyle(fontSize: 16, letterSpacing: 0, height: 1.45),
          bodyMedium: const TextStyle(fontSize: 14.5, letterSpacing: 0, height: 1.4),
          labelMedium: const TextStyle(fontSize: 13, letterSpacing: 0, fontWeight: FontWeight.w500, height: 1.3),
        )
        .apply(fontFamily: 'Inter', bodyColor: p.ink, displayColor: p.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: p.page,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 0,
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, Sizes.button), shape: shape, textStyle: button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, Sizes.button),
        shape: shape,
        textStyle: button,
        foregroundColor: p.ink,
        backgroundColor: p.card,
        side: BorderSide(color: p.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: p.link,
        textStyle: button.copyWith(fontSize: 15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      hintStyle: TextStyle(color: p.quiet, letterSpacing: 0),
      helperStyle: TextStyle(color: p.quiet, letterSpacing: 0),
      errorMaxLines: 4,
      helperMaxLines: 3,
      border: border(p.line),
      enabledBorder: border(p.line),
      focusedBorder: border(p.link, 2),
      errorBorder: border(p.danger),
      focusedErrorBorder: border(p.danger, 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.card,
      indicatorColor: p.selected,
      surfaceTintColor: Colors.transparent,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? p.link : p.quiet,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? p.link : p.quiet),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.card,
      indicatorColor: p.selected,
      minWidth: 80,
      minExtendedWidth: 216,
      selectedLabelTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: p.link,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: p.quiet,
      ),
      selectedIconTheme: IconThemeData(size: 24, color: p.link),
      unselectedIconTheme: IconThemeData(size: 24, color: p.quiet),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: Sizes.maxWidth),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : p.quiet),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.primary : p.fill),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.primary : p.quiet),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
