import 'package:flutter/material.dart';
import 'app_colors.dart';

ThemeData suiyongTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final canvas = dark ? const Color(0xFF111615) : const Color(0xFFF5F7F6);
  final paper = dark ? const Color(0xFF1E2523) : Colors.white;
  final ink = dark ? const Color(0xFFF1F5F3) : const Color(0xFF182421);
  final muted = dark ? const Color(0xFFB0BFBA) : const Color(0xFF5D6C67);
  final accent = dark ? const Color(0xFF78DFBF) : const Color(0xFF006D57);
  final tint = dark ? const Color(0xFF153E34) : const Color(0xFFE2F5EE);
  final line = dark ? const Color(0xFF343F3B) : const Color(0xFFE5EBE8);
  final colors = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
  ).copyWith(
    surface: paper,
    surfaceContainerLow: paper,
    surfaceContainerHighest: paper,
    onSurface: ink,
    onSurfaceVariant: muted,
    outlineVariant: line,
    primary: accent,
    onPrimary: dark ? canvas : Colors.white,
    secondaryContainer: tint,
    onSecondaryContainer: accent,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: colors);
  final text = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium!.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w700,
      color: ink,
    ),
    titleLarge: base.textTheme.titleLarge!.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      color: ink,
    ),
    titleMedium: base.textTheme.titleMedium!.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: ink,
    ),
    bodySmall: base.textTheme.bodySmall!.copyWith(
      fontSize: 13,
      height: 1.55,
      color: muted,
    ),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final button = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  final border = UnderlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  );
  Color nav(Set<WidgetState> states) =>
      states.contains(WidgetState.selected) ? accent : muted;
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: canvas,
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge,
      centerTitle: true,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: paper,
      indicatorColor: tint,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: nav(s), size: 23),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          color: nav(s),
          fontSize: 12,
          fontWeight:
              s.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w400,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      margin: EdgeInsets.zero,
      color: paper,
      elevation: 0,
      shape: shape,
      clipBehavior: Clip.antiAlias,
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall,
      iconColor: muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      horizontalTitleGap: 12,
      minVerticalPadding: 12,
      minTileHeight: 64,
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: paper,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
      labelStyle: TextStyle(color: muted),
      alignLabelWithHint: true,
      contentPadding: const EdgeInsets.all(16),
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(paper),
      shape: WidgetStatePropertyAll(button),
      constraints: const BoxConstraints(minHeight: 48),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: button,
        side: BorderSide(color: line),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: button,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
