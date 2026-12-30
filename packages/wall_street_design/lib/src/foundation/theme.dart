import 'dart:async';

import 'package:flutter/material.dart';

import '../motion/motion_specs.dart';
import 'color_math.dart';
import 'tokens.g.dart';

/// Theme extension carrying the active Wall Street colors and shadows, plus the unmorphed base
/// colors so nested [WsMorphScope]s always derive from the theme, not from another morph.
@immutable
class WsThemeExt extends ThemeExtension<WsThemeExt> {
  /// Creates the extension; [colors] is [base] itself or a morph of it.
  const WsThemeExt({required this.colors, required this.base, required this.shadows, required this.brightness});

  /// The active colors, morphed when inside a product's [WsMorphScope].
  final WsColors colors;

  /// The theme's own colors, before any morph.
  final WsColors base;

  /// Elevation shadows for [brightness].
  final WsShadows shadows;

  /// Dark or light.
  final Brightness brightness;

  @override
  WsThemeExt copyWith({WsColors? colors, WsColors? base, WsShadows? shadows, Brightness? brightness}) => WsThemeExt(
        colors: colors ?? this.colors,
        base: base ?? this.base,
        shadows: shadows ?? this.shadows,
        brightness: brightness ?? this.brightness,
      );

  @override
  WsThemeExt lerp(covariant WsThemeExt? other, double t) {
    if (other == null) return this;
    return WsThemeExt(
      colors: WsColors.lerp(colors, other.colors, t),
      base: t < 0.5 ? base : other.base,
      shadows: _lerpShadows(shadows, other.shadows, t),
      brightness: t < 0.5 ? brightness : other.brightness,
    );
  }

  // Value equality: a rebuild with the same palette must compare equal, or AnimatedTheme restarts
  // a tween to the same colors on every rebuild (a live screen never settles).
  @override
  bool operator ==(Object other) =>
      other is WsThemeExt && other.colors == colors && other.base == base && other.shadows == shadows && other.brightness == brightness;

  @override
  int get hashCode => Object.hash(colors, base, shadows, brightness);

  // A light/dark switch fades the elevation shadows with the palette instead of snapping halfway.
  static WsShadows _lerpShadows(WsShadows a, WsShadows b, double t) {
    if (identical(a, b) || t <= 0) return a;
    if (t >= 1) return b;
    return WsShadows(
      s400: BoxShadow.lerpList(a.s400, b.s400, t)!,
      s500: BoxShadow.lerpList(a.s500, b.s500, t)!,
      s600: BoxShadow.lerpList(a.s600, b.s600, t)!,
      s700: BoxShadow.lerpList(a.s700, b.s700, t)!,
    );
  }
}

/// White or black, whichever contrasts more with [fill].
Color _onColor(Color fill) =>
    contrastRatio(fill, WsPrimitives.white) >= contrastRatio(fill, WsPrimitives.black) ? WsPrimitives.white : WsPrimitives.black;

/// Derives the morph palette for a product [design] color from the [base] theme colors.
WsColors wsMorphColors(WsColors base, Color design, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final accent = design.withValues(alpha: 1);
  final onAccent = _onColor(accent);
  Color tint(Color ground, double amount) => Color.alphaBlend(accent.withValues(alpha: amount), ground);
  final bgSecondary = tint(base.backgroundSecondary, 0.08);
  final bgTertiary = tint(base.backgroundTertiary, 0.08);
  // Accent text sits on secondary and tertiary grounds alike; both lie on the same side of the
  // text, so pushing on to the tertiary target keeps the secondary one.
  final textAccent = ensureContrast(ensureContrast(accent, bgSecondary, 4.5), bgTertiary, 4.5);
  return base.copyWith(
    backgroundPrimary: tint(base.backgroundPrimary, 0.06),
    backgroundSecondary: bgSecondary,
    backgroundTertiary: bgTertiary,
    accent: accent,
    // Hover moves away from the on-accent color so its label gains contrast: darker under white
    // text, lighter under black text (a pale design color).
    accentHover: lerpOklch(accent, onAccent == WsPrimitives.white ? WsPrimitives.black : WsPrimitives.white, 0.2),
    accentSubtle: accent.withValues(alpha: dark ? 0.2 : 0.14),
    contentOnAccent: onAccent,
    contentAccent: textAccent,
    focusRing: textAccent,
    mapRoute: accent,
  );
}

/// Material color scheme for the Wall Street colors [c].
ColorScheme _colorScheme(Brightness brightness, WsColors c) => ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.contentOnAccent,
      secondary: c.contentAccent,
      // content-accent is a text color, often too light for white on top of it.
      onSecondary: _onColor(c.contentAccent),
      error: c.negative,
      onError: _onColor(c.negative),
      surface: c.backgroundSecondary,
      onSurface: c.contentPrimary,
      onSurfaceVariant: c.contentSecondary,
      surfaceContainerHighest: c.backgroundTertiary,
      outline: c.borderInput,
      outlineVariant: c.borderOpaque,
      inverseSurface: c.backgroundInverse,
      onInverseSurface: c.contentInverse,
      scrim: c.backgroundOverlay,
    );

/// Builds Material [ThemeData] whose color scheme and text theme follow Wall Street tokens.
///
/// [colors] replaces the generated palette for [brightness], e.g. the server's design bundle read
/// with [WsColors.fromTokens]. It becomes the base that [morph] and every [WsMorphScope] derive
/// from, so the product-color morph and its contrast rules still apply on top.
ThemeData wsThemeData(Brightness brightness, {Color? morph, WsColors? colors}) {
  final base = colors ?? (brightness == Brightness.dark ? WsColors.dark : WsColors.light);
  final c = morph == null ? base : wsMorphColors(base, morph, brightness);
  final shadows = brightness == Brightness.dark ? WsShadows.dark : WsShadows.light;
  TextStyle s(TextStyle style, [Color? color]) => style.copyWith(color: color ?? c.contentPrimary);
  final textTheme = TextTheme(
    displayLarge: s(WsType.displayLarge),
    displayMedium: s(WsType.displayMedium),
    displaySmall: s(WsType.displaySmall),
    headlineLarge: s(WsType.headingXlarge),
    headlineMedium: s(WsType.headingLarge),
    headlineSmall: s(WsType.headingMedium),
    titleLarge: s(WsType.headingMedium),
    titleMedium: s(WsType.headingSmall),
    titleSmall: s(WsType.labelLarge),
    bodyLarge: s(WsType.paragraphLarge),
    bodyMedium: s(WsType.paragraphMedium),
    bodySmall: s(WsType.paragraphSmall, c.contentSecondary),
    labelLarge: s(WsType.labelLarge),
    labelMedium: s(WsType.labelMedium),
    labelSmall: s(WsType.labelSmall),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'packages/${WsType.package}/Inter',
    // Unprefixed system families for scripts and emoji Inter lacks; reaches every default style.
    fontFamilyFallback: WsType.sansFallback,
    scaffoldBackgroundColor: c.backgroundPrimary,
    canvasColor: c.backgroundPrimary,
    dividerColor: c.borderOpaque,
    splashFactory: NoSplash.splashFactory,
    colorScheme: _colorScheme(brightness, c),
    textTheme: textTheme,
    extensions: [WsThemeExt(colors: c, base: base, shadows: shadows, brightness: brightness)],
  );
}

/// Wall Street accessors on [BuildContext].
extension WsContext on BuildContext {
  WsThemeExt get _ext => Theme.of(this).extension<WsThemeExt>() ??
      const WsThemeExt(colors: WsColors.dark, base: WsColors.dark, shadows: WsShadows.dark, brightness: Brightness.dark);

  /// Active semantic colors (morphed when inside a product's [WsMorphScope]).
  WsColors get ws => _ext.colors;

  /// Elevation shadows for the active theme.
  WsShadows get wsShadows => _ext.shadows;

  /// True when the user asked the system to reduce motion.
  bool get wsReduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// [d], or zero under reduced motion.
  Duration wsDuration(Duration d) => wsReduceMotion ? Duration.zero : d;
}

/// Root of a Wall Street UI: sets the theme for [brightness] and animates the whole app palette
/// to [morph] (a product design color) with [WsMotion.themeMorph] (`duration-slow`,
/// `easing-morph`; instant under reduced motion).
class WsTheme extends StatelessWidget {
  /// Creates the app theme root.
  const WsTheme({super.key, this.brightness = Brightness.dark, this.morph, this.lightColors, this.darkColors, required this.child});

  /// Dark (the default) or light.
  final Brightness brightness;

  /// The focused product's design color, or null for the base palette.
  final Color? morph;

  /// Server-sent palette for the light theme; null uses [WsColors.light].
  final WsColors? lightColors;

  /// Server-sent palette for the dark theme; null uses [WsColors.dark].
  final WsColors? darkColors;

  /// The app.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spec = WsMotion.themeMorph.resolve(context);
    return AnimatedTheme(
      data: wsThemeData(brightness, morph: morph, colors: brightness == Brightness.dark ? darkColors : lightColors),
      duration: spec.duration,
      curve: spec.curve,
      child: child,
    );
  }
}

/// Morphs everything below it to a product's [color]; `null` returns to the base palette.
/// Use around a product card, product sheet or tracking screen; it morphs with
/// [WsMotion.themeMorph], like [WsTheme]. It derives from the theme's base
/// palette, so server colors given to [WsTheme] (or [wsThemeData]) carry through without passing
/// them again.
class WsMorphScope extends StatelessWidget {
  /// Creates a morph scope.
  const WsMorphScope({super.key, required this.color, required this.child});

  /// The product's design color, or null for the base palette.
  final Color? color;

  /// The product's subtree.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = theme.extension<WsThemeExt>();
    if (ext == null) return child;
    final c = color == null ? ext.base : wsMorphColors(ext.base, color!, ext.brightness);
    // Mirrors wsThemeData with a morph, so Material widgets in the scope pick up the tinted grounds too.
    final data = theme.copyWith(
      colorScheme: _colorScheme(ext.brightness, c),
      scaffoldBackgroundColor: c.backgroundPrimary,
      canvasColor: c.backgroundPrimary,
      // copyWith replaces the whole extension set, so carry the app's own extensions through.
      extensions: [...theme.extensions.values.where((e) => e is! WsThemeExt), ext.copyWith(colors: c)],
    );
    final spec = WsMotion.themeMorph.resolve(context);
    return AnimatedTheme(data: data, duration: spec.duration, curve: spec.curve, child: child);
  }
}

/// Debounced app-level morph target. Hover and scroll triggers call [request]; the [debounce]
/// delay keeps a sweep across cards from flickering. Feed [value] into [WsTheme.morph].
class WsMorphController extends ValueNotifier<Color?> {
  /// Creates a controller at the base palette (null).
  WsMorphController() : super(null);

  /// The default wait before a requested color applies: 120ms.
  static const Duration debounce = Duration(milliseconds: 120);

  Timer? _timer;
  bool _disposed = false;

  /// Sets [value] to [color] once [delay] passes with no newer request. A zero or negative
  /// [delay] applies it at once. Ignored once the controller is disposed, so a hover or scroll
  /// callback that lands while its screen is torn down does not throw.
  void request(Color? color, {Duration delay = debounce}) {
    if (_disposed) return;
    _timer?.cancel();
    if (delay <= Duration.zero) {
      value = color;
    } else {
      _timer = Timer(delay, () => value = color);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
