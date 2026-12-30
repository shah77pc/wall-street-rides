import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';

Future<String?> saveFile(String filename, Uint8List bytes) async {
  const type = XTypeGroup(
    label: 'CSV spreadsheet',
    extensions: ['csv'],
    mimeTypes: ['text/csv'],
  );
  final destination = await getSaveLocation(
    suggestedName: filename,
    acceptedTypeGroups: [type],
  );
  if (destination == null) return null;
  final data = XFile.fromData(bytes, mimeType: 'text/csv', name: filename);
  await data.saveTo(destination.path);
  return destination.path;
}
