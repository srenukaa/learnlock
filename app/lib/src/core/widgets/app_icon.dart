import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../di/providers.dart';
import '../theme/app_colors.dart';

// Global dedup cache — Kotlin also has LruCache, Dart side avoids
// re-calling platform channel while scrolling.
final Map<String, Future<String?>> appIconFutureCache = {};

class AppIcon extends ConsumerWidget {
  const AppIcon({super.key, required this.packageName, required this.label, this.size = 42});
  final String packageName;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final future = appIconFutureCache.putIfAbsent(
      packageName,
      () => ref.read(nativeProvider).getAppIcon(packageName),
    );

    return FutureBuilder<String?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null && snapshot.data!.isNotEmpty) {
          try {
            final bytes = base64Decode(snapshot.data!);
            return ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                bytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _fallback(isDark),
              ),
            );
          } catch (_) {
            return _fallback(isDark);
          }
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SizedBox(
            width: size,
            height: size,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                color: isDark ? AppColors.paperMutedDark : AppColors.paperMuted,
                alignment: Alignment.center,
                child: SizedBox(
                  width: size * 0.4,
                  height: size * 0.4,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.mutedFor(isDark)),
                ),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          appIconFutureCache.remove(packageName);
        }
        return _fallback(isDark);
      },
    );
  }

  Widget _fallback(bool isDark) {
    final letter = label.isNotEmpty ? label.characters.first.toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? AppColors.paperMutedDark : AppColors.paperMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong, width: 1.1),
      ),
      child: Text(
        letter,
        style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w900, color: isDark ? AppColors.inkDark : AppColors.ink),
      ),
    );
  }
}
