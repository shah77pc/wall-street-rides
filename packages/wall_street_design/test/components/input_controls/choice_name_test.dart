import 'package:flutter_test/flutter_test.dart';
import 'package:wall_street_design/wall_street_design.dart';

void main() {
  test('WsCheck and WsSwitch refuse to be nameless in debug', () {
    expect(() => WsCheck(value: false, onChanged: (_) {}), throwsAssertionError);
    expect(() => WsSwitch(value: false, onChanged: (_) {}), throwsAssertionError);
  });

  test('a semanticLabel alone is enough', () {
    expect(() => WsCheck(value: false, onChanged: (_) {}, semanticLabel: 'Select row 1'), returnsNormally);
    expect(() => WsSwitch(value: true, onChanged: null, semanticLabel: 'Alerts'), returnsNormally);
  });
}
