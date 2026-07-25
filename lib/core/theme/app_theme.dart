import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  AppColors._();

  // Brand — soft indigo / teal contrast
  static const Color primary = Color(0xFF6366F1);
  static const Color primaryDark = Color(0xFF4F46E5);
  static const Color primaryLight = Color(0xFF818CF8);
  static const Color accent = Color(0xFF14B8A6);

  // Switch off-state neutrals
  static const Color switchOffDark = Color(0xFF64748B);
  static const Color switchOffLight = Color(0xFF94A3B8);

  // Dark surfaces — Fluid Ambient night sky (deep blue-grey)
  static const Color darkBackground = Color(0xFF0A0E1C);
  static const Color darkSurface = Color(0xFF0E1424);
  static const Color darkCard = Color(0xFF121A2E);
  // Hairline instead of a heavy border: soft white overlay.
  static const Color darkBorder = Color(0x1EFFFFFF);
  static const Color darkElevated = Color(0xFF18203A);
  static const Color darkGrid = Color(0xFF16203A);

  // Light surfaces
  static const Color lightBackground = Color(0xFFF4F4FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFD4D4EC);
  static const Color lightElevated = Color(0xFFEEEEF8);
  static const Color lightGrid = Color(0xFFE8E8F4);

  // Status
  static const Color connected = Color(0xFF14B8A6);
  static const Color connecting = Color(0xFFFFB347);
  static const Color disconnected = Color(0xFFFF6B6B);

  // Text — dark theme
  static const Color textPrimaryDark = Color(0xFFECECF8);
  static const Color textSecondaryDark = Color(0xFF8888A8);

  // Text — light theme
  static const Color textPrimaryLight = Color(0xFF12122A);
  static const Color textSecondaryLight = Color(0xFF5C5C7A);

  // Legacy aliases used across widgets
  static const Color textPrimary = textPrimaryDark;
  static const Color textSecondary = textSecondaryDark;

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, Color(0xFF8B5CF6)],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, Color(0xFF00B894)],
  );

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6366F1), Color(0xFF14B8A6)],
  );

  static const LinearGradient glowGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x506C63FF), Color(0x0000D4AA)],
  );
}

class AppRadius {
  AppRadius._();
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
}

class AppTypography {
  AppTypography._();

  static TextStyle display(String text, {Color? color, double size = 28}) {
    return GoogleFonts.spaceGrotesk(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
      color: color,
    );
  }

  static TextStyle heading(String text, {Color? color, double size = 18}) {
    return GoogleFonts.spaceGrotesk(
      fontSize: size,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: color,
    );
  }

  /// Fluid Ambient numerals — large, light, airy (Google Sans flavour).
  static TextStyle fluid(
    String text, {
    Color? color,
    double size = 40,
    FontWeight weight = FontWeight.w300,
  }) {
    return GoogleFonts.outfit(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: -0.5,
      color: color,
    );
  }

  static TextStyle mono(String text, {Color? color, double size = 13}) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: FontWeight.w500,
      color: color,
    );
  }

  static TextStyle label(String text, {Color? color, double size = 11}) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.2,
      color: color,
    );
  }
}

class AppTheme {
  AppTheme._();

  /// [primary]/[accent]/[connected]/[connecting]/[disconnected] override the
  /// matching [AppColors] default when set — see [CustomThemeColors] for why
  /// this only reaches things that read colors through `Theme.of`/
  /// `context.colors`, not the many `const AppColors.xxx` literals sprinkled
  /// through the app.
  static ThemeData dark({
    Color? primary,
    Color? accent,
    Color? connected,
    Color? connecting,
    Color? disconnected,
  }) =>
      _build(
        Brightness.dark,
        primary: primary,
        accent: accent,
        connected: connected,
        connecting: connecting,
        disconnected: disconnected,
      );

  static ThemeData light({
    Color? primary,
    Color? accent,
    Color? connected,
    Color? connecting,
    Color? disconnected,
  }) =>
      _build(
        Brightness.light,
        primary: primary,
        accent: accent,
        connected: connected,
        connecting: connecting,
        disconnected: disconnected,
      );

  static ThemeData _build(
    Brightness brightness, {
    Color? primary,
    Color? accent,
    Color? connected,
    Color? connecting,
    Color? disconnected,
  }) {
    final isDark = brightness == Brightness.dark;
    final effectivePrimary = primary ?? AppColors.primary;
    final effectiveAccent = accent ?? AppColors.accent;
    final effectiveConnected = connected ?? AppColors.connected;
    final effectiveConnecting = connecting ?? AppColors.connecting;
    final effectiveDisconnected = disconnected ?? AppColors.disconnected;

    final background =
        isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final card = isDark ? AppColors.darkCard : AppColors.lightCard;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final baseText = GoogleFonts.interTextTheme(
      ThemeData(brightness: brightness).textTheme,
    ).apply(bodyColor: textPrimary, displayColor: textPrimary);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: effectivePrimary,
        onPrimary: Colors.white,
        secondary: effectiveAccent,
        onSecondary: Colors.black,
        surface: surface,
        onSurface: textPrimary,
        error: effectiveDisconnected,
        onError: Colors.white,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: isDark ? 0 : 1,
        shadowColor:
            isDark ? Colors.transparent : effectivePrimary.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: border),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.heading('', color: textPrimary, size: 20),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: effectivePrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: GoogleFonts.spaceGrotesk(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: effectiveAccent,
          textStyle: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: effectivePrimary,
        foregroundColor: Colors.white,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: effectivePrimary.withValues(alpha: 0.18),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.jetBrainsMono(
            fontSize: 10,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.6,
            color: selected ? effectivePrimary : textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? effectivePrimary : textSecondary,
            size: 22,
          );
        }),
      ),
      textTheme: baseText.copyWith(
        headlineLarge: AppTypography.display('', color: textPrimary),
        headlineMedium: AppTypography.heading('', color: textPrimary, size: 22),
        titleLarge: AppTypography.heading('', color: textPrimary),
        titleMedium: AppTypography.heading('', color: textPrimary, size: 15),
        bodyLarge: TextStyle(color: textPrimary, fontSize: 16),
        bodyMedium: TextStyle(color: textSecondary, fontSize: 14),
        labelLarge: GoogleFonts.jetBrainsMono(
          color: textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
        labelSmall: AppTypography.label('', color: textSecondary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: effectiveAccent, width: 1.5),
        ),
        hintStyle: AppTypography.mono('', color: textSecondary, size: 12),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : (isDark ? AppColors.switchOffDark : AppColors.switchOffLight),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? effectiveAccent.withValues(alpha: 0.45)
              : (isDark
                  ? AppColors.darkBorder
                  : AppColors.lightBorder.withValues(alpha: 0.9)),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? effectiveAccent.withValues(alpha: 0.12)
              : Colors.transparent,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: border),
        ),
        titleTextStyle: AppTypography.heading('', color: textPrimary),
        contentTextStyle: TextStyle(color: textSecondary, fontSize: 14),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: card,
        contentTextStyle: AppTypography.mono('', color: textPrimary, size: 13),
        actionTextColor: effectiveAccent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: border),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      listTileTheme: ListTileThemeData(
        tileColor: card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: border),
        ),
        textStyle: TextStyle(color: textPrimary, fontSize: 14),
      ),
      extensions: [
        AppThemeColors(
          background: background,
          surface: surface,
          card: card,
          border: border,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          grid: isDark ? AppColors.darkGrid : AppColors.lightGrid,
          connected: effectiveConnected,
          connecting: effectiveConnecting,
          disconnected: effectiveDisconnected,
        ),
      ],
    );
  }
}

@immutable
class AppThemeColors extends ThemeExtension<AppThemeColors> {
  final Color background;
  final Color surface;
  final Color card;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color grid;
  final Color connected;
  final Color connecting;
  final Color disconnected;

  const AppThemeColors({
    required this.background,
    required this.surface,
    required this.card,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.grid,
    this.connected = AppColors.connected,
    this.connecting = AppColors.connecting,
    this.disconnected = AppColors.disconnected,
  });

  @override
  AppThemeColors copyWith({
    Color? background,
    Color? surface,
    Color? card,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? grid,
    Color? connected,
    Color? connecting,
    Color? disconnected,
  }) {
    return AppThemeColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      grid: grid ?? this.grid,
      connected: connected ?? this.connected,
      connecting: connecting ?? this.connecting,
      disconnected: disconnected ?? this.disconnected,
    );
  }

  @override
  AppThemeColors lerp(ThemeExtension<AppThemeColors>? other, double t) {
    if (other is! AppThemeColors) return this;
    return AppThemeColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      grid: Color.lerp(grid, other.grid, t)!,
      connected: Color.lerp(connected, other.connected, t)!,
      connecting: Color.lerp(connecting, other.connecting, t)!,
      disconnected: Color.lerp(disconnected, other.disconnected, t)!,
    );
  }
}

extension AppThemeExtension on BuildContext {
  AppThemeColors get colors =>
      Theme.of(this).extension<AppThemeColors>()!;

  bool get isDarkTheme => Theme.of(this).brightness == Brightness.dark;

  Color get cardColor => colors.card;

  Color get borderColor => colors.border;

  Color get textPrimaryColor => colors.textPrimary;

  Color get textSecondaryColor => colors.textSecondary;

  Color get surfaceColor => colors.surface;
}
