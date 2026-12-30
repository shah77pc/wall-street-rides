import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_admin/csv_export.dart';

void main() {
  test('quotes commas and double quotes, neutralizes spreadsheet formulas', () {
    final bytes = csvBytes(
      ['name', 'amount'],
      [
        ['A, "B"', -27],
        [' =SUM(A1:A9)', 42],
        ['@danger', 0],
      ],
    );
    final csv = utf8.decode(bytes);
    expect(csv, contains('"A, ""B""",-27\r\n'));
    expect(csv, contains('"\' =SUM(A1:A9)",42'));
    expect(csv, contains('"\'@danger",0'));
    expect(csvCell('normal'), '"normal"');
    expect(csvCell(-12), '-12');
    expect(bytes.take(3), [239, 187, 191]);
  });
  test('report file name cannot contain path traversal', () {
    expect(
      csvFilename('../fleet/report', DateTime.utc(2026, 1, 1)),
      matches(RegExp(r'^ride-platform-[a-z0-9_-]+-2026-01-01T00-00-00\.csv$')),
    );
  });
}
