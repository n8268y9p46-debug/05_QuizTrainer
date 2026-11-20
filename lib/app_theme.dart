// ============================================================================
// app_theme.dart —— 界面主题
//
// 想换配色只改 AppColors 里的常量；想换圆角/阴影改 AppTheme.radius / cardShadow。
// 所有页面都从这里取色，不要在页面里写死颜色，方便统一换肤。
// ============================================================================

import 'package:material_ui/material_ui.dart';

class AppColors {
  static const seed = Color(0xFF3F51B5);
  static const bg = Color(0xFFF5F6FA);
  static const surface = Colors.white;
  static const ink = Color(0xFF1F2430);
  static const inkSoft = Color(0xFF6B7280);
  static const primary = Color(0xFF3F51B5);
  static const primarySoft = Color(0xFFE8EAF6);
  static const accent = Color(0xFF00897B);

  static const ok = Color(0xFF2E7D32);
  static const okSoft = Color(0xFFE8F5E9);
  static const bad = Color(0xFFC62828);
  static const badSoft = Color(0xFFFDECEA);
  static const warn = Color(0xFFEF6C00);

  static const divider = Color(0xFFE6E8EF);
}

class AppTheme {
  static const double radius = 16;
  static const double radiusSm = 10;

  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];

  static ThemeData build({
    Brightness brightness = Brightness.light,
    bool red = false,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: red ? const Color(0xffb51d30) : AppColors.seed,
      brightness: brightness,
    );
    final isDark = brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? const Color(0xFF12141A) : AppColors.bg,
      fontFamily: 'Microsoft YaHei',
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF12141A) : AppColors.bg,
        foregroundColor: isDark ? Colors.white : AppColors.ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : AppColors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF1B1E26) : AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF1B1E26) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? Colors.white12 : AppColors.divider,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
      ),
    );
  }

  /// 通用卡片装饰：页面里套一层就行，避免每页重复写阴影与圆角。
  static BoxDecoration cardDecoration(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: dark ? const Color(0xFF1B1E26) : AppColors.surface,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: cardShadow,
    );
  }
}
