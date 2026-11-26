import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:study_core/main.dart';
import 'package:study_core/store.dart';

void main() {
  testWidgets(
    'Android SQLite rules, bundled catalog, cascading selectors and generation',
    (t) async {
      final dir = Directory.systemTemp.createTempSync();
      final file = File('assets/bank.sqlite').copySync('${dir.path}/bank');
      final raw = sqlite3.open(file.path);
      raw.config.doubleQuotedStringLiterals = false;
      final db = Store(NativeDatabase.opened(raw));
      await db.init();
      expect(
        () => raw.select('SELECT count(*) FROM items WHERE mark="정답"'),
        throwsA(isA<SqliteException>()),
      );
      await t.binding.setSurfaceSize(const Size(1100, 1100));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: Home(db: db)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('문제은행 31300문항'), findsOneWidget);
      await t.tap(find.text('시험지 만들기'));
      await t.pumpAndSettle();
      expect(find.text('시험지 생성 · 후보 31300문항'), findsOneWidget);
      Future<void> choose(String caption, String value) async {
        final dropdown = find.byKey(ValueKey(caption + '전체'));
        await t.tap(dropdown);
        await t.pumpAndSettle();
        await t.tap(find.text(value).last);
        await t.pumpAndSettle();
      }

      await choose('학년', '고2');
      await choose('과목', '화학');
      await choose('대단원', '중화 반응');
      expect(find.text('시험지 생성 · 후보 200문항'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('대단원중화 반응')));
      await t.pumpAndSettle();
      await t.tap(find.text('화학 평형').last);
      await t.pumpAndSettle();
      expect(find.text('시험지 생성 · 후보 500문항'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('과목화학')));
      await t.pumpAndSettle();
      await t.tap(find.text('물리학').last);
      await t.pumpAndSettle();
      await choose('대단원', '전기와 자기');
      expect(find.text('시험지 생성 · 후보 1900문항'), findsOneWidget);
      await choose('난이도', '최상');
      expect(find.text('시험지 생성 · 후보 200문항'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('난이도최상')));
      await t.pumpAndSettle();
      await t.tap(find.text('전체').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('학년고2')));
      await t.pumpAndSettle();
      await t.tap(find.text('고1').last);
      await t.pumpAndSettle();
      await choose('과목', '통합과학2');
      await choose('대단원', '환경과 에너지');
      expect(find.text('시험지 생성 · 후보 1850문항'), findsOneWidget);
      await choose('소단원', '엘니뇨');
      await choose('난이도', '최상');
      expect(find.text('시험지 생성 · 후보 100문항'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('난이도최상')));
      await t.pumpAndSettle();
      await t.tap(find.text('전체').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('학년고1')));
      await t.pumpAndSettle();
      await t.tap(find.text('중2').last);
      await t.pumpAndSettle();
      await choose('과목', '물리학');
      await choose('대단원', '전기와 자기');
      expect(find.text('시험지 생성 · 후보 770문항'), findsOneWidget);
      await choose('소단원', '자기장과 전동기의 원리');
      final button = find.text('시험지 생성 · 후보 166문항');
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      final rows = await db.rows(
        'SELECT unit,topic FROM items JOIN q ON q.id=items.qid',
      );
      expect(rows, hasLength(10));
      expect(
        rows.every(
          (r) => r['unit'] == '전기와 자기' && r['topic'] == '자기장과 전동기의 원리',
        ),
        isTrue,
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await db.close();
      dir.deleteSync(recursive: true);
    },
  );
}
