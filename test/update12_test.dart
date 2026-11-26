import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_core/store.dart';
import 'package:study_core/type_map.dart';
import 'package:study_core/workbook.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('0.1.1 database: install all 20 units while retaining prior work', () async {
    final dir = Directory.systemTemp.createTempSync();
    final db = Store(
      NativeDatabase(File('assets/bank.sqlite').copySync('${dir.path}/q.db')),
    );
    try {
      await db.init();
      await db.customStatement("DELETE FROM q WHERE id LIKE 'SC12-%'");
      await db.customStatement(
        "DELETE FROM prefs WHERE id='content:unit-pack-12'",
      );
      await db.customStatement("DELETE FROM q WHERE id LIKE 'SC13-%'");
      await db.customStatement(
        "DELETE FROM prefs WHERE id='content:unit-pack-13'",
      );
      final id = await db.exam('이전 풀이', ['PHY-001']);
      await db.customStatement(
        "UPDATE items SET ink='[1]',reply='3' WHERE exam=?",
        [id],
      );
      await db.init();
      await db.init();
      final groups = await db.rows(
        "SELECT unit,count(*) AS n FROM q WHERE id LIKE 'SC12-%' GROUP BY unit",
      );
      final newGroups = await db.rows(
        "SELECT unit,count(*) AS n FROM q WHERE id LIKE 'SC13-%' GROUP BY unit",
      );
      expect(newGroups, hasLength(20));
      expect(newGroups.every((g) => g['n'] == 200), isTrue);
      expect(groups, hasLength(20));
      expect(groups.every((g) => g['n'] == 100), isTrue);
      expect((await db.rows('SELECT count(*) AS n FROM q')).single['n'], 31300);
      expect(
        (await db.rows('SELECT ink,reply FROM items WHERE exam=?', [
          id,
        ])).single,
        {'ink': '[1]', 'reply': '3'},
      );
    } finally {
      await db.close();
      dir.deleteSync(recursive: true);
    }
  });
  test(
    '0.1.2 to 0.1.3 retains a graded attempt on a previous expansion question',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      final db = Store(
        NativeDatabase(
          File('assets/bank.sqlite').copySync('${dir.path}/bank.db'),
        ),
      );
      try {
        await db.init();
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC13-%'");
        await db.customStatement(
          "DELETE FROM prefs WHERE id='content:unit-pack-13'",
        );
        final id = await db.exam('0.1.2 시험지', ['SC12-0001']);
        await db.customStatement(
          "UPDATE items SET reply=(SELECT key FROM q WHERE id='SC12-0001'), ink='[1]' WHERE exam=?",
          [id],
        );
        await db.submit(id);
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC14-%'");
        await db.customStatement(
          "DELETE FROM prefs WHERE id='content:unit-pack-14'",
        );
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC15-%'");
        await db.customStatement(
          "DELETE FROM prefs WHERE id='content:unit-pack-15'",
        );
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC16-%'");
        await db.customStatement(
          "DELETE FROM prefs WHERE id='content:unit-pack-16'",
        );
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC17-%'");
        await db.customStatement(
          "DELETE FROM prefs WHERE id='content:unit-pack-17'",
        );
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC18-%'");
        await db.customStatement("DELETE FROM prefs WHERE id='content:unit-pack-18'");
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC19-%'");
        await db.customStatement("DELETE FROM prefs WHERE id='content:unit-pack-19'");
        await db.customStatement("DELETE FROM q WHERE id LIKE 'SC20-%'");
        await db.customStatement("DELETE FROM prefs WHERE id='content:unit-pack-20'");
        final before = await db.rows('SELECT * FROM items WHERE exam=?', [id]);
        expect(before.single['mark'], '정답');
        await db.init();
        await db.init();
        expect(await db.rows('SELECT * FROM items WHERE exam=?', [id]), before);
        expect(
          (await db.rows('SELECT count(*) AS n FROM q')).single['n'],
          31300,
        );
      } finally {
        await db.close();
        dir.deleteSync(recursive: true);
      }
    },
  );
  testWidgets(
    'landscape workbook saves stylus ink below the question on the same page',
    (t) async {
      final dir = Directory.systemTemp.createTempSync();
      final db = Store(
        NativeDatabase(File('assets/bank.sqlite').copySync('${dir.path}/q.db')),
      );
      await db.init();
      final exam = await db.exam('필기', ['SC12-0001']);
      await t.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          home: Workbook(db: db, id: exam),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byTooltip('원본 분할 보기'), findsNothing);
      final label = find.text('풀이 필기');
      final point = t.getBottomLeft(label) + const Offset(80, 30);
      final pen = await t.createGesture(kind: PointerDeviceKind.stylus);
      await pen.down(point);
      await pen.moveBy(const Offset(40, 10));
      await pen.up();
      await t.pumpAndSettle();
      expect(
        jsonDecode(
          (await db.rows('SELECT ink FROM items WHERE exam=?', [
            exam,
          ])).single['ink'],
        ),
        hasLength(1),
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await db.close();
      dir.deleteSync(recursive: true);
    },
  );
  testWidgets('type map filters by last result and opens the chosen problem', (
    t,
  ) async {
    Map<String, dynamic> q(String id, String mark) => {
      'id': id,
      'latest': mark,
      'subject': '물리학',
      'unit': '전기와 자기',
      'topic': '저항',
      'level': '중',
      'body': '저항을 구하시오.',
      'correct': 0,
      'wrong': mark == '오답' ? 1 : 0,
    };
    String? chosen;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TypeMap(
            rows: [q('P1', '오답'), q('P2', '')],
            filters: const SizedBox(),
            favorites: {},
            practice: (row) => chosen = row['id'],
            details: () {},
          ),
        ),
      ),
    );
    await t.tap(find.text('오답 1'));
    await t.pumpAndSettle();
    expect(find.text('저항  ·  1문항'), findsOneWidget);
    await t.tap(find.byTooltip('P1 · 오답'));
    await t.pumpAndSettle();
    await t.tap(find.text('이 문항 풀기'));
    await t.pumpAndSettle();
    expect(chosen, 'P1');
  });
}
