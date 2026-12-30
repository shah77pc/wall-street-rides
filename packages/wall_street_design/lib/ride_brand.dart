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


/// Warm ivory mobility palette, with a deep teal option for nighttime.
/// Other role surfaces retain the existing rideBrandColors until migration.
WsColors riderPremiumColors(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = rideBrandColors(brightness);
  final surface = dark ? const Color(0xFF14272A) : const Color(0xFFFFFDF6);
  final raised = dark ? const Color(0xFF203638) : const Color(0xFFF4EAD5);
  final amber = const Color(0xFFFFBD43);
  final ink = ensureContrast(
    ensureContrast(dark ? const Color(0xFFFFD079) : const Color(0xFF805112), surface, 4.5),
    raised, 4.5,
  );
  return base.copyWith(
    backgroundPrimary: dark ? const Color(0xFF0F1D20) : const Color(0xFFF7F1E2),
    backgroundSecondary: surface,
    backgroundTertiary: raised,
    backgroundInverse: dark ? const Color(0xFFFFF9EC) : const Color(0xFF292318),
    contentPrimary: dark ? const Color(0xFFFFF7E4) : const Color(0xFF292318),
    contentSecondary: dark ? const Color(0xFFC4D3C9) : const Color(0xFF5D5545),
    contentTertiary: dark ? const Color(0xFFA7BFB5) : const Color(0xFF716751),
    contentInverse: dark ? const Color(0xFF292318) : const Color(0xFFFFF9EC),
    contentAccent: ink,
    borderOpaque: dark ? const Color(0xFF426260) : const Color(0xFFCBBEA2),
    borderSelected: dark ? const Color(0xFFFFD079) : const Color(0xFF805112),
    borderInput: dark ? const Color(0xFF70958A) : const Color(0xFF82725A),
    accent: amber,
    accentHover: const Color(0xFFFFCE69),
    accentSubtle: amber.withValues(alpha: dark ? .22 : .24),
    contentOnAccent: const Color(0xFF292318),
    focusRing: ink,
    mapGround: dark ? const Color(0xFF1E3533) : const Color(0xFFE3D6B9),
    mapStreet: dark ? const Color(0xFF36534D) : const Color(0xFFF5EAD5),
    mapStreetMajor: dark ? const Color(0xFF5B7466) : const Color(0xFFFFFCF1),
    mapPark: dark ? const Color(0xFF397F55) : const Color(0xFFA9D18A),
    mapWater: dark ? const Color(0xFF215674) : const Color(0xFF8BC9E4),
    mapRoute: dark ? amber : const Color(0xFF9A5C0A),
    mapRouteDone: dark ? const Color(0xFFA4B8AA) : const Color(0xFF746B54),
    mapMarker: dark ? const Color(0xFFFFF7E4) : const Color(0xFF292318),
  );
}

/// Bright ivory default plus an intentional deep teal night mode.
ThemeData riderPremiumThemeData(Brightness brightness) =>
    wsThemeData(brightness, colors: riderPremiumColors(brightness)).copyWith(
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        for (final platform in TargetPlatform.values)
          platform: const WsSharedAxisPageTransitionsBuilder(),
      }),
    );
