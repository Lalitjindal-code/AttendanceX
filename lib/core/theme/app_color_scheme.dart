import 'package:flutter/material.dart';

/// Seed color and generated [ColorScheme]s for Attendify — Ocean Slate design language.
///
/// Primary seed: Deep Slate Teal (#0F6E7A).
/// Provides [light], [dark], and [amoled] color schemes.
/// Semantic tokens (success, warning, danger) are kept distinct from the brand
/// primary so attendance statuses remain immediately scannable.
abstract final class AppColorScheme {
  AppColorScheme._();

  // ── Brand Seed ──────────────────────────────────────────────────────────────

  /// Primary brand seed — Deep Slate Teal.
  static const Color seedColor = Color(0xFF0F6E7A);

  // ── Generated Schemes ────────────────────────────────────────────────────────

  /// Light theme [ColorScheme].
  static final ColorScheme light = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: Brightness.light,
    primary: const Color(0xFF0F6E7A),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFCBECEF),
    onPrimaryContainer: const Color(0xFF002F35),
    secondary: const Color(0xFFD97706),
    onSecondary: const Color(0xFF2B1700),
    secondaryContainer: const Color(0xFFFEF3C7),
    onSecondaryContainer: const Color(0xFF78350F),
    tertiary: const Color(0xFFBE123C),
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFFEE2E2),
    onTertiaryContainer: const Color(0xFF7F1D1D),
    error: const Color(0xFFBE123C),
    onError: Colors.white,
    surface: Colors.white,
    onSurface: const Color(0xFF0E1B1E),
    onSurfaceVariant: const Color(0xFF4D6065),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFF5F8F9),
    surfaceContainer: const Color(0xFFECF2F3),
    surfaceContainerHigh: const Color(0xFFE2EBED),
    surfaceContainerHighest: const Color(0xFFD6E2E5),
    outline: const Color(0xFFAFC2C6),
    outlineVariant: const Color(0xFFDCE7E9),
  );

  /// Dark theme [ColorScheme].
  static final ColorScheme dark = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: Brightness.dark,
    primary: const Color(0xFF5AD2DC),
    onPrimary: const Color(0xFF00363C),
    primaryContainer: const Color(0xFF004E57),
    onPrimaryContainer: const Color(0xFFB8F2F7),
    secondary: const Color(0xFFFBBF24),
    onSecondary: const Color(0xFF451A03),
    secondaryContainer: const Color(0xFF78350F),
    onSecondaryContainer: const Color(0xFFFEF3C7),
    tertiary: const Color(0xFFF87171),
    onTertiary: const Color(0xFF410E18),
    tertiaryContainer: const Color(0xFF991B1B),
    onTertiaryContainer: const Color(0xFFFEE2E2),
    error: const Color(0xFFF87171),
    onError: const Color(0xFF410E18),
    surface: const Color(0xFF0B1214),
    onSurface: const Color(0xFFEEF4F5),
    onSurfaceVariant: const Color(0xFFA0B5BA),
    surfaceContainerLowest: const Color(0xFF070C0E),
    surfaceContainerLow: const Color(0xFF121C1F),
    surfaceContainer: const Color(0xFF1A262A),
    surfaceContainerHigh: const Color(0xFF223136),
    surfaceContainerHighest: const Color(0xFF2A3C42),
    outline: const Color(0xFF5C7379),
    outlineVariant: const Color(0xFF2B3B40),
  );

  /// AMOLED / true-black dark theme [ColorScheme].
  static final ColorScheme amoled = dark.copyWith(
    surface: const Color(0xFF000000),
    surfaceContainerLowest: const Color(0xFF000000),
    surfaceContainerLow: const Color(0xFF0B0F10),
    surfaceContainer: const Color(0xFF131A1C),
    surfaceContainerHigh: const Color(0xFF1B2326),
    surfaceContainerHighest: const Color(0xFF232E32),
    onSurface: const Color(0xFFFAFAFF),
  );

  // ── Semantic / Custom Color Overrides ────────────────────────────────────────

  /// ✓ Present — Emerald green.
  static const Color success = Color(0xFF10B981);
  static const Color successContainer = Color(0xFFD1FAE5);
  static const Color onSuccessContainer = Color(0xFF064E3B);
  static const Color successDark = Color(0xFF34D399);

  /// ⚠ Warning / Due soon — Amber.
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color warningDark = Color(0xFFFCD34D);

  /// ✗ Danger / Overdue / Absent — Rose red.
  static const Color danger = Color(0xFFEF4444);
  static const Color dangerContainer = Color(0xFFFEE2E2);
  static const Color dangerDark = Color(0xFFF87171);

  // ── Hero Gradient Tokens ─────────────────────────────────────────────────────
  static const List<Color> heroGradient = [
    Color(0xFF0D2B3E),
    Color(0xFF0F6E7A),
  ];

  // ── Task Priority Colors ─────────────────────────────────────────────────────
  static const Color taskCritical = Color(0xFFEF4444);
  static const Color taskHigh = Color(0xFFF97316);
  static const Color taskMedium = Color(0xFF0284C7);
  static const Color taskLow = Color(0xFF10B981);

  // ── Subject Accent Colors (8-color cycle) ────────────────────────────────────
  static const List<Color> subjectColors = [
    Color(0xFF0F6E7A), // Slate Teal
    Color(0xFF0284C7), // Ocean Blue
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFFEC4899), // Rose Pink
    Color(0xFF14B8A6), // Teal
    Color(0xFFF97316), // Coral Orange
    Color(0xFF64748B), // Cool Slate
  ];
}
