import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Import cell values from the first worksheet of a standard, unencrypted XLSX.
List<Map<String, dynamic>> readExcel(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  XmlDocument xml(String path) {
    final f = zip.findFile(path);
    if (f == null) throw FormatException('Excel 항목 누락 · $path');
    return XmlDocument.parse(utf8.decode(f.content as List<int>));
  }

  final sheet = xml('xl/workbook.xml').findAllElements('sheet').first;
  final relation = sheet.getAttribute('r:id');
  final target = xml('xl/_rels/workbook.xml.rels')
      .findAllElements('Relationship')
      .firstWhere((e) => e.getAttribute('Id') == relation)
      .getAttribute('Target')!;
  final path = target.startsWith('/')
      ? target.substring(1)
      : Uri.parse('xl/workbook.xml').resolve(target).toString();
  final shared = zip.findFile('xl/sharedStrings.xml') == null
      ? <String>[]
      : xml('xl/sharedStrings.xml')
            .findAllElements('si')
            .map((e) => e.findAllElements('t').map((t) => t.innerText).join())
            .toList();
  final table = <Map<String, String>>[];
  for (final row in xml(path).findAllElements('row')) {
    final values = <String, String>{};
    for (final c in row.findElements('c')) {
      final col = (c.getAttribute('r') ?? '').replaceAll(RegExp(r'\d'), '');
      final type = c.getAttribute('t');
      final raw = c.getElement('v')?.innerText ?? '';
      values[col] = type == 's'
          ? shared[int.parse(raw)]
          : type == 'inlineStr'
          ? c.findAllElements('t').map((e) => e.innerText).join()
          : raw;
    }
    if (values.values.any((v) => v.isNotEmpty)) table.add(values);
  }
  if (table.isEmpty || !table.first.containsValue('body'))
    throw const FormatException('첫 행에 body 열이 필요합니다.');
  return [
    for (final r in table.skip(1))
      {
        for (final e in table.first.entries)
          if ((r[e.key] ?? '').isNotEmpty) e.value: r[e.key],
      },
  ];
}
