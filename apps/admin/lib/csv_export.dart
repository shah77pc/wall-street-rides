import 'dart:convert';
import 'dart:typed_data';
import 'csv_download_stub.dart'
    if (dart.library.io) 'csv_download_io.dart'
    if (dart.library.js_interop) 'csv_download_web.dart'
    as download;

/// RFC-style CSV with CRLF, UTF-8 BOM for spreadsheet readers, and neutralization
/// of formula-like *text*. Numbers stay numeric; visible text is never evaluated.
String csvCell(Object? input) {
  if (input == null) return '';
  if (input is num || input is bool) return input.toString();
  var text = input.toString();
  final trimmed = text.trimLeft();
  if (trimmed.isNotEmpty && ['=', '+', '-', '@'].contains(trimmed[0]) ||
      text.startsWith('\t') ||
      text.startsWith('\r')) {
    text = "'$text";
  }
  return '"${text.replaceAll('"', '""')}"';
}

Uint8List csvBytes(List<String> headers, Iterable<List<Object?>> rows) {
  final lines = <String>[
    headers.map(csvCell).join(','),
    ...rows.map((row) {
      if (row.length != headers.length) {
        throw ArgumentError('CSV row width must match header count.');
      }
      return row.map(csvCell).join(',');
    }),
  ];
  return Uint8List.fromList(utf8.encode('\uFEFF${lines.join('\r\n')}\r\n'));
}

String csvFilename(String report, [DateTime? now]) {
  final safe = report.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '-');
  final date = (now ?? DateTime.now())
      .toUtc()
      .toIso8601String()
      .replaceAll(':', '-')
      .split('.')
      .first;
  return 'ride-platform-$safe-$date.csv';
}

Future<String?> saveCsv(
  String report,
  List<String> headers,
  Iterable<List<Object?>> rows,
) => download.saveFile(csvFilename(report), csvBytes(headers, rows));
