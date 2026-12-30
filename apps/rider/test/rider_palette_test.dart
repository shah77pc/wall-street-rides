import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';
void main() {
  for(final brightness in Brightness.values) {
    test('premium rider palette contrast ($brightness)',(){
      final c=riderPremiumColors(brightness);
      expect(contrastRatio(c.contentPrimary,c.backgroundSecondary),greaterThanOrEqualTo(4.5));
      expect(contrastRatio(c.contentPrimary,c.backgroundTertiary),greaterThanOrEqualTo(4.5));
      expect(contrastRatio(c.contentSecondary,c.backgroundTertiary),greaterThanOrEqualTo(4.5));
      expect(contrastRatio(c.contentAccent,c.backgroundSecondary),greaterThanOrEqualTo(4.5));
      expect(contrastRatio(c.contentAccent,c.backgroundTertiary),greaterThanOrEqualTo(4.5));
      expect(contrastRatio(c.accent,c.contentOnAccent),greaterThanOrEqualTo(4.5));
      expect(contrastRatio(c.mapRoute,c.mapGround),greaterThanOrEqualTo(3.0));
      expect(c.mapPark,isNot(c.mapGround));
      expect(c.mapWater,isNot(c.mapGround));
    });
  }
}
