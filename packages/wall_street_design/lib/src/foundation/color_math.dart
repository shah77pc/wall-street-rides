import 'dart:math' as math;
import 'dart:ui' show Color;

// OKLab / OKLCH conversions (Björn Ottosson) and WCAG contrast.

double _toLinear(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
double _toGamma(double c) => c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055;
double _cbrt(double x) => x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

/// OKLab components of [c]: lightness 0..1, a, b.
(double, double, double) toOklab(Color c) {
  final r = _toLinear(c.r), g = _toLinear(c.g), b = _toLinear(c.b);
  final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

/// Color from OKLab components, clamped into sRGB.
Color fromOklab(double lightness, double a, double b, {double alpha = 1}) {
  final l = math.pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3).toDouble();
  final m = math.pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3).toDouble();
  final s = math.pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3).toDouble();
  double ch(double v) => _toGamma(v).clamp(0.0, 1.0);
  return Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: ch(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: ch(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: ch(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

/// Interpolates in OKLCH along the shorter hue arc, so red to green passes through a clean hue.
/// A near-gray endpoint borrows the other endpoint's hue to avoid a hue sweep.
Color lerpOklch(Color a, Color b, double t) {
  if (t <= 0 || a == b) return a;
  if (t >= 1) return b;
  final (l1, a1, b1) = toOklab(a);
  final (l2, a2, b2) = toOklab(b);
  final c1 = math.sqrt(a1 * a1 + b1 * b1), c2 = math.sqrt(a2 * a2 + b2 * b2);
  var h1 = math.atan2(b1, a1), h2 = math.atan2(b2, a2);
  const gray = 0.02;
  if (c1 < gray) h1 = h2;
  if (c2 < gray) h2 = h1;
  var dh = h2 - h1;
  if (dh > math.pi) dh -= 2 * math.pi;
  if (dh < -math.pi) dh += 2 * math.pi;
  final l = l1 + (l2 - l1) * t;
  final c = c1 + (c2 - c1) * t;
  final h = h1 + dh * t;
  return fromOklab(l, c * math.cos(h), c * math.sin(h), alpha: a.a + (b.a - a.a) * t);
}

/// WCAG 2 relative luminance.
double relativeLuminance(Color c) => 0.2126 * _toLinear(c.r) + 0.7152 * _toLinear(c.g) + 0.0722 * _toLinear(c.b);

/// WCAG 2 contrast ratio between two opaque colors (1..21).
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a), lb = relativeLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Shifts [c]'s OKLab lightness toward the end that contrasts with [ground] until it reaches
/// [target], keeping [c]'s hue and chroma. The push direction is the one that actually gains
/// contrast against [ground] (lightening toward white or darkening toward black), chosen by probing
/// both sides rather than from a fixed luminance threshold, so a mid-luminance [ground] never sends
/// an already-correct color the wrong way. Returns the smallest shift that reaches [target], or the
/// most contrasting reachable color if [target] is out of range.
Color ensureContrast(Color c, Color ground, double target) {
  if (contrastRatio(c, ground) >= target) return c;
  final (l, a, b) = toOklab(c);
  // Prefer the side (down toward black, up toward white) with more contrast headroom at its extreme.
  final darkFirst = contrastRatio(fromOklab(0, a, b, alpha: c.a), ground) >=
      contrastRatio(fromOklab(1, a, b, alpha: c.a), ground);
  var best = c;
  var bestRatio = contrastRatio(c, ground);
  for (final down in darkFirst ? const [true, false] : const [false, true]) {
    for (var step = 1; step <= 50; step++) {
      final nl = (down ? l - step * 0.02 : l + step * 0.02).clamp(0.0, 1.0);
      final candidate = fromOklab(nl, a, b, alpha: c.a);
      final ratio = contrastRatio(candidate, ground);
      if (ratio >= target) return candidate;
      if (ratio > bestRatio) {
        bestRatio = ratio;
        best = candidate;
      }
      // Lightness is clamped at the extreme, so further steps would repeat this candidate.
      if (nl == 0 || nl == 1) break;
    }
  }
  return best;
}
