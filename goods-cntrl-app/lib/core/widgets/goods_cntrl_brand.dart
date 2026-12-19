import 'package:flutter/material.dart';

import '../../domain/enums/app_enums.dart';

/// Dual-tone `goodscntrl` brand wordmark (`goods` in onSurface, `cntrl` in primary).
class GoodsCntrlWordmark extends StatelessWidget {
  const GoodsCntrlWordmark({
    super.key,
    this.fontSize = 28,
    this.textAlign = TextAlign.center,
  });

  final double fontSize;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          height: 1.1,
        ),
        children: [
          TextSpan(
            text: 'goods',
            style: TextStyle(color: colorScheme.onSurface),
          ),
          TextSpan(
            text: 'cntrl',
            style: TextStyle(color: colorScheme.primary),
          ),
        ],
      ),
      textAlign: textAlign,
    );
  }
}

/// Compact M3 Expressive role pill badge displayed in root shell AppBars.
class RoleBadgePill extends StatelessWidget {
  const RoleBadgePill({
    super.key,
    required this.role,
  });

  final UserType role;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (role) {
      UserType.manufacturer ||
      UserType.distributor ||
      UserType.dealer ||
      UserType.admin => (
        colorScheme.secondary,
        colorScheme.onSecondary,
      ),
      UserType.carpenter => (
        colorScheme.tertiary,
        colorScheme.onTertiary,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        role.label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}
