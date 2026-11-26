import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_core/store.dart';
import 'package:study_core/ink.dart';
import 'package:study_core/editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '2,000 indexed regions, independent attempts, grading, atomic restore',
    () async {
      final tmp = Directory.systemTemp.createTempSync();
      final file = File(
        'assets/bank.sqlite',
      ).copySync('${tmp.path}/test.sqlite');
      final db = Store(NativeDatabase(file));
      try {
        await db.init();
        expect(
          (await db.rows(
            'SELECT count(*) AS n FROM q WHERE answerPage>0 AND length(picture)>0',
          )).first['n'],
          2000,
        );
        final id = await db.exam('연습', [
          'CHM-001',
          'CHM-002',
          'PHY-001',
          'PHY-002',
          'CHM-001',
        ]);
        await db.customStatement(
          'UPDATE items SET reply="1" WHERE exam=? AND qid IN ("CHM-001","CHM-002")',
          [id],
        );
        await db.customStatement(
          'UPDATE items SET reply="제 의견",ink="[1]" WHERE exam=? AND qid="PHY-001"',
          [id],
        );
        await db.submit(id);
        expect(
          (await db.rows('SELECT mark FROM items WHERE exam=? ORDER BY pos', [
            id,
          ])).map((r) => r['mark']),
          ['정답', '오답', '검토', '미응답'],
        );
        final retry = await db.exam('깨끗한 재시도', ['PHY-001']);
        expect(
          (await db.rows('SELECT ink FROM items WHERE exam=?', [
            retry,
          ])).single['ink'],
          '[]',
        );
        final edited = await db.exam('이전 풀이 수정', ['PHY-001'], copy: id);
        expect(
          (await db.rows('SELECT ink FROM items WHERE exam=?', [
            edited,
          ])).single['ink'],
          '[1]',
        );
        final backup = await db.backup();
        await db.setPref('discard', 'old');
        await db.restore(backup);
        expect(await db.pref('discard'), '');
        expect(await db.rows('SELECT id FROM exams'), hasLength(3));
        await expectLater(
          db.restore(Uint8List.fromList([1, 2, 3])),
          throwsA(anything),
        );
        expect(await db.rows('SELECT id FROM exams'), hasLength(3));
        await insertQuestion(db, {
          'body': '원자 반응식',
          'key': 'H2O',
        }, source: '시험');
        expect(
          (await db.rows(
            "SELECT subject FROM q WHERE source='시험'",
          )).single['subject'],
          '화학',
        );
      } finally {
        await db.close();
        tmp.deleteSync(recursive: true);
      }
    },
  );
  testWidgets(
    'pen-only mode ignores touch, saves stylus points and supports undo',
    (t) async {
      List result = [];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InkSheet(
              original: const Text('문제'),
              strokes: const [],
              changed: (v) => result = v,
            ),
          ),
        ),
      );
      final p = t.getCenter(find.byType(CustomPaint).last);
      await t.dragFrom(p, const Offset(12, 20));
      expect(result, isEmpty);
      final pen = await t.createGesture(kind: PointerDeviceKind.stylus);
      await pen.down(p);
      await pen.moveBy(const Offset(12, 17));
      await pen.up();
      await t.pump();
      expect(result.length, 1);
      expect(result.first['points'].length, greaterThan(1));
      await t.tap(find.byTooltip('실행 취소'));
      await t.pump();
      expect(result, isEmpty);
      await t.tap(find.byTooltip('다시 실행'));
      await t.pump();
      expect(result.length, 1);
    },
  );
}
