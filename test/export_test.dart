import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:study_core/store.dart';
import 'package:study_core/export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('reopen saved attempt and render four A4 PDF variants', () async {
    final folder = Directory.systemTemp.createTempSync();
    final disk = File('assets/bank.sqlite').copySync('${folder.path}/bank.db');
    var db = Store(NativeDatabase(disk));
    await db.init();
    final id = await db.exam('저장 검증', ['BIO-017']);
    const ink =
        '[{"id":"s1","tool":"볼펜","width":2.0,"color":4279312943,"points":[[10.0,300.0,0.8,0.0,1],[50.0,330.0,0.8,0.0,2]]}]';
    await db.customStatement('UPDATE items SET ink=?,reply="4" WHERE exam=?', [
      ink,
      id,
    ]);
    await db.submit(id);
    await db.close();
    db = Store(NativeDatabase(disk));
    await db.init();
    try {
      expect(
        (await db.rows('SELECT ink FROM items WHERE exam=?', [
          id,
        ])).single['ink'],
        ink,
      );
      for (final mode in ['원본', '필기 포함', '채점 포함', '정답 해설']) {
        final bytes = await examPdf(db, id, mode);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        expect(bytes.length, greaterThan(1000));
      }
    } finally {
      await db.close();
      folder.deleteSync(recursive: true);
    }
  });
}
