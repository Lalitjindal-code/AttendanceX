import 'package:flutter/material.dart';

/// Material 3 type scale using Plus Jakarta Sans — Meridian design language.
///
/// Call [AppTextTheme.build] with the platform-default [TextTheme] to
/// produce a Plus Jakarta Sans-based theme preserving M3 role semantics.
///
/// Scale logic:
///   - Display      → 400–700 weight, tight letter-spacing (expressive hero stats)
///   - Headline     → 700 weight, normal spacing (bold section titles)
///   - Title        → 600 weight, slight tracking (card/dialog heads)
///   - Body         → 400 weight, comfortable leading (readable content)
///   - Label        → 600 weight, wide tracking (buttons, chips, nav)
abstract final class AppTextTheme {
  AppTextTheme._();

  /// Builds a Plus Jakarta Sans [TextTheme] from the given [base] theme.
  static TextTheme build(TextTheme base) {
    final t = base.apply(fontFamily: 'PlusJakartaSans');
    return t.copyWith(
      // ── Display ─────────────────────────────────────────────────────────────
      // Large hero stats, percentage numbers, dashboard big text
      displayLarge: t.displayLarge?.copyWith(
        fontSize: 57,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.0,
        height: 1.12,
      ),
      displayMedium: t.displayMedium?.copyWith(
        fontSize: 45,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.16,
      ),
      displaySmall: t.displaySmall?.copyWith(
        fontSize: 36,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.25,
        height: 1.22,
      ),

      // ── Headline ─────────────────────────────────────────────────────────────
      // Screen titles, modal titles, section heads
      headlineLarge: t.headlineLarge?.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.25,
      ),
      headlineMedium: t.headlineMedium?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
        height: 1.29,
      ),
      headlineSmall: t.headlineSmall?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        height: 1.33,
      ),

      // ── Title ────────────────────────────────────────────────────────────────
      // Card headings, dialog titles, section labels
      titleLarge: t.titleLarge?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.27,
      ),
      titleMedium: t.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        height: 1.5,
      ),
      titleSmall: t.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        height: 1.43,
      ),

      // ── Body ─────────────────────────────────────────────────────────────────
      // Primary reading content, descriptions, list items
      bodyLarge: t.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.15,
        height: 1.5,
      ),
      bodyMedium: t.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.1,
        height: 1.43,
      ),
      bodySmall: t.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.2,
        height: 1.33,
      ),

      // ── Label ────────────────────────────────────────────────────────────────
      // Buttons, chips, navigation labels, badges
      labelLarge: t.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        height: 1.43,
      ),
      labelMedium: t.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        height: 1.33,
      ),
      labelSmall: t.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
        height: 1.45,
      ),
    );
  }
}
