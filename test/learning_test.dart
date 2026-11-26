import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:study_core/store.dart';
import 'package:study_core/xlsx.dart';
import 'package:study_core/selection.dart';
import 'package:study_core/workbook.dart';

void main() {
  test(
    'numeric units, tolerance, uncertain units, significant digits and polynomial domain',
    () {
      String scored(String kind, String reply, String key) =>
          grade({'kind': kind, 'reply': reply, 'key': key});
      final key = jsonEncode({
        'value': 12,
        'unit': 'cm',
        'sigfig': 3,
        'tolerance': 0.001,
      });
      expect(scored('numeric', '0.120 m', key), '정답');
      expect(scored('numeric', '0.12 m', key), '오답');
      expect(scored('numeric', '12 kg', key), '검토');
      expect(scored('polynomial', '2*x+x+1', '3x+1'), '정답');
      expect(scored('polynomial', 'x/x', '1'), '검토');
      expect(scored('multi', '3,2', '2,3'), '정답');
    },
  );
  test(
    'combined quotas with scarce multiple-choice questions and template XLSX',
    () {
      final data = [
        for (var i = 0; i < 8; i++)
          {
            'id': '$i',
            'level': i < 4 ? '하' : '상',
            'kind': i < 5 ? 'choice' : 'review',
          },
      ];
      final result = selectExam(data, 6, {'하': 3, '상': 3}, 4);
      expect(result.toSet().length, 6);
      expect(
        data
            .where((r) => result.contains(r['id']) && r['kind'] == 'choice')
            .length,
        4,
      );
      expect(
        () => selectExam(data, 6, {'하': 3, '상': 3}, 1),
        throwsFormatException,
      );
      expect(
        readExcel(
          File('templates/questions.xlsx').readAsBytesSync(),
        ).single['key'],
        '3',
      );
    },
  );
  testWidgets('answer, submit, read explanation, create independent retry', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    final file = File('assets/bank.sqlite').copySync('${dir.path}/bank');
    final db = Store(NativeDatabase(file));
    await db.init();
    final id = await db.exam('실전', ['CHM-001']);
    await t.pumpWidget(
      MaterialApp(
        home: Workbook(db: db, id: id),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, '2'));
    await t.pump();
    await t.tap(find.widgetWithText(TextButton, '제출'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '제출'));
    await t.pumpAndSettle();
    expect(find.textContaining('오답   제출 답안'), findsOneWidget);
    await t.ensureVisible(find.text('새로 풀기'));
    await t.pumpAndSettle();
    await t.tap(find.text('새로 풀기'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, '2'), findsOneWidget);
    expect(
      t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '2')).selected,
      isFalse,
    );
    expect(
      (await db.rows('SELECT * FROM items WHERE exam=?', [id])).single['mark'],
      '오답',
    );
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
