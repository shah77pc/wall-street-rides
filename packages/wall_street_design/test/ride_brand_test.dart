import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('ride amber variant is accessible without changing semantic roles ($brightness)', () {
      final base = brightness == Brightness.dark ? WsColors.dark : WsColors.light;
      final colors = rideBrandColors(brightness);
      expect(colors.accent, WsPrimitives.yellow400);
      expect(colors.contentOnAccent, WsPrimitives.black);
      expect(contrastRatio(colors.accent, colors.contentOnAccent), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(colors.accentHover, colors.contentOnAccent), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(colors.contentAccent, colors.backgroundSecondary), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(colors.contentAccent, colors.backgroundTertiary), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(colors.mapRoute, colors.mapGround), greaterThanOrEqualTo(3.0));
      expect(colors.contentPrimary, base.contentPrimary);
      expect(colors.backgroundPrimary, base.backgroundPrimary);
      expect(colors.info, base.info);
      expect(colors.positive, base.positive);
      expect(colors.negative, base.negative);
      final theme = rideThemeData(brightness);
      expect(theme.extension<WsThemeExt>()!.colors, colors);
      expect(theme.colorScheme.primary, colors.accent);
      expect(theme.colorScheme.onPrimary, colors.contentOnAccent);
    });
  }
}
