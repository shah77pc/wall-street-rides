/// Ride-platform brand variant of the existing Wall Street visual system.
/// The original Bazaar generated tokens, base theme, components and goldens are unchanged.
library;

import 'package:flutter/material.dart';

import 'src/foundation/color_math.dart';
import 'src/foundation/theme.dart';
import 'src/foundation/tokens.g.dart';
import 'src/motion/transitions.dart';

/// Existing amber palette with a dark ink foreground and contrast-aware accent text.
WsColors rideBrandColors(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = dark ? WsColors.dark : WsColors.light;
  const fill = WsPrimitives.yellow400;
  final textBase = dark ? WsPrimitives.yellow400 : WsPrimitives.yellow700;
  final ink = ensureContrast(
    ensureContrast(textBase, base.backgroundSecondary, 4.5),
    base.backgroundTertiary,
    4.5,
  );
  return base.copyWith(
    accent: fill,
    accentHover: Color.lerp(fill, WsPrimitives.white, 0.18)!,
    accentSubtle: fill.withValues(alpha: dark ? 0.16 : 0.18),
    contentOnAccent: WsPrimitives.black,
    contentAccent: ink,
    focusRing: ink,
    mapRoute: dark ? WsPrimitives.yellow400 : WsPrimitives.yellow700,
    // Neutral surfaces, primary controls, semantic info/positive/warning/negative
    // and map terrain roles remain those of the original Wall Street system.
  );
}

/// Apply the amber variant once at each RidePlatform app root.
ThemeData rideThemeData(Brightness brightness) =>
    wsThemeData(brightness, colors: rideBrandColors(brightness)).copyWith(
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        for (final platform in TargetPlatform.values)
          platform: const WsSharedAxisPageTransitionsBuilder(),
      }),
    );

