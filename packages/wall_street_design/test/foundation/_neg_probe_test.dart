import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main() {
  group('ensureContrast', () {
    test('leaves a color that already passes untouched', () {
      final c = WsColors.dark;
      expect(ensureContrast(c.contentPrimary, c.backgroundSecondary, 4.5), c.contentPrimary);
    });

    test('lightens on a dark ground and darkens on a light one until the target is met', () {
      const mid = Color(0xFF6B6B6B);
      final onDark = ensureContrast(mid, WsPrimitives.gray900, 4.5);
      final onLight = ensureContrast(mid, WsPrimitives.white, 7);
      expect(contrastRatio(onDark, WsPrimitives.gray900), greaterThanOrEqualTo(4.5));
      expect(relativeLuminance(onDark), greaterThan(relativeLuminance(mid)));
      expect(contrastRatio(onLight, WsPrimitives.white), greaterThanOrEqualTo(7));
      expect(relativeLuminance(onLight), lessThan(relativeLuminance(mid)));
    });

    test('an out-of-range target returns the most contrasting reachable color', () {
      const ground = Color(0xFF777777);
      final best = ensureContrast(const Color(0xFF7A7A7A), ground, 21);
      expect(contrastRatio(best, ground), greaterThan(4));
    });
  });
}
