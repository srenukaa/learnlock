import 'package:flutter/material.dart';

/// LearnLock — Soft Yellow & Frosted Glass design tokens
/// Pale-yellow canvas, obsidian text, golden accent, frosted-glass cards.
/// Light / Dark semantic pairs are co-located for easy theming.
abstract final class AppColors {
  // ── Light canvas ──────────────────────────────────────
  static const canvas = Color(0xFFFBF6CA); // soft pale-yellow
  static const canvasWarm = Color(0xFFF5F0B8); // deeper yellow for gradients
  static const paper = Color(0xFFFFFFFF);
  static const paperMuted = Color(0xFFF9F3B7);
  static const line = Color(0xFFE8E2C6);
  static const lineStrong = Color(0xFFDDD8C0);

  // Backward-compat aliases (used by legacy code)
  static const bg = canvas;
  static const bgDeep = paperMuted;
  static const surface = paper;

  // ── Frosted Glass tokens ──────────────────────────────
  static Color get glassFill => Colors.white.withValues(alpha: 0.7);
  static Color get glassFillDark => Colors.white.withValues(alpha: 0.08);
  static Color get glassBorder => Colors.white.withValues(alpha: 0.3);
  static Color get glassBorderDark => Colors.white.withValues(alpha: 0.1);

  // ── Dark canvas ───────────────────────────────────────
  static const canvasDark = Color(0xFF10100E);
  static const paperDark = Color(0xFF1C1C1A);
  static const paperMutedDark = Color(0xFF252521);
  static const lineDark = Color(0xFF2E2E2A);
  static const lineStrongDark = Color(0xFF3A3A35);

  static const bgDark = canvasDark;
  static const surfaceDark = paperDark;

  // ── Ink ───────────────────────────────────────────────
  static const ink = Color(0xFF161616); // deep obsidian charcoal
  static const inkSoft = Color(0xFF2A2A28);
  static const muted = Color(0xFF7A786A);
  static const mutedSoft = Color(0xFF9A9788);

  static const inkDark = Color(0xFFFFF9E6);
  static const inkSoftDark = Color(0xFFE8E2C6);
  static const mutedDark = Color(0xFF9A9988);

  // ── Accent — Golden Yellow ─────────────────────────────
  static const accent = Color(0xFFFFD439); // warm golden-yellow
  static const accentDeep = Color(0xFFFFC000);
  static const accentSoft = Color(0xFFFFF0A0);
  static const accentInk = ink;

  // ── Semantic ──────────────────────────────────────────
  static const success = Color(0xFF0E9F6E);
  static const successSoft = Color(0xFFDEF7EC);
  static const successDark = Color(0xFF34D399);

  static const danger = Color(0xFFE5484D);
  static const dangerSoft = Color(0xFFFDE8E8);
  static const dangerDark = Color(0xFFF87171);

  static const violet = Color(0xFF7C5CFF);
  static const violetSoft = Color(0xFFEDE9FF);

  static const orange = Color(0xFFFF8A00);
  static const teal = Color(0xFF0EA5A0);

  // ── Shadows / Overlays ────────────────────────────────
  static Color inkShadow(double opacity) => ink.withValues(alpha: opacity);
  static const hardShadow = ink; // kept for backward compat

  // ── Helper: surface for current brightness ────────────
  static Color surfaceFor(bool isDark) => isDark ? paperDark : paper;
  static Color canvasFor(bool isDark) => isDark ? canvasDark : canvas;
  static Color lineFor(bool isDark) => isDark ? lineDark : line;
  static Color inkFor(bool isDark) => isDark ? inkDark : ink;
  static Color mutedFor(bool isDark) => isDark ? mutedDark : muted;
}
