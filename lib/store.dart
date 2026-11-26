import 'dart:convert';
import 'grading.dart';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

typedef RowData = Map<String, dynamic>;
const levels = ['최하', '하', '중하', '중', '중상', '상', '최상'];
const seedGrades = {
  '열': '중1',
  '힘의 작용': '중1',
  '물질의 상태 변화': '중1',
  '기체의 성질': '중1',
  '생물의 구성과 다양성': '중1',
  '태양계': '중1',
  '빛과 파동': '중2',
  '전기와 자기': '중2',
  '물질의 특성': '중2',
  '물질의 구성': '중2',
  '식물과 에너지': '중2',
  '동물과 에너지': '중2',
  '지권의 변화': '중2',
  '별과 우주': '중2',
  '운동과 에너지': '중3',
  '화학 반응의 규칙성': '중3',
  '자극과 반응': '중3',
  '생식과 유전': '중3',
  '날씨와 기후 변화': '중3',
  '수권과 해수의 순환': '중3',
};
String schoolGrade(RowData r) =>
    r['grade'] ??
    (r['subject'] == '물리학' && r['source'] == 'STUDY CORE · 학년별 집중 연습 6300제' ? '고2' : null) ??
    (const {'STUDY CORE · 고2 중화 반응 200제', 'STUDY CORE · 고2 일반 선택 3500제'}.contains(r['source']) ? '고2' : null) ??
    (['통합과학1', '통합과학2'].contains(r['subject']) ? '고1' : null) ??
    (r['page'] > 0 || r['source'] == 'STUDY CORE · 단원별 추가 연습'
        ? seedGrades[r['unit']]
        : null) ??
    '미분류';
String uid() =>
    '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';

class Store extends GeneratedDatabase {
  Store(super.executor);
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo> get allTables => [];
  static Future<Store> open() async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/study.sqlite');
    if (!await file.exists()) {
      final data = await rootBundle.load('assets/bank.sqlite');
      final staged = File('${file.path}.new');
      await staged.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await staged.rename(file.path);
    }
    final db = Store(NativeDatabase.createInBackground(file));
    await db.init();
    return db;
  }

  Future<void> init() async {
    await customStatement(
      'CREATE TABLE IF NOT EXISTS exams(id TEXT PRIMARY KEY,title TEXT,created TEXT,submitted INTEGER DEFAULT 0)',
    );
    await customStatement(
      "CREATE TABLE IF NOT EXISTS items(exam TEXT,qid TEXT,pos INTEGER,reply TEXT DEFAULT '',mark TEXT DEFAULT '',ink TEXT DEFAULT '[]',seconds INTEGER DEFAULT 0,flag INTEGER DEFAULT 0,reason TEXT DEFAULT '',due TEXT DEFAULT '',PRIMARY KEY(exam,qid))",
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS items_question ON items(qid)',
    );
    await customStatement(
      'CREATE TABLE IF NOT EXISTS prefs(id TEXT PRIMARY KEY,value TEXT)',
    );
    await installUnitPack();
  }

  Future<void> installUnitPack() async {
    await _installPack('12', 'unit_pack.json', 2000);
    await _installPack('13', 'unit_pack13.json', 4000);
    await _installPack('14', 'unit_pack14.json', 1200);
    await _installPack('15', 'unit_pack15.json', 600);
    await _installPack('16', 'unit_pack16.json', 2400);
    await _installPack('20', 'unit_pack20.json', 6300);
    await _installPack('19', 'unit_pack19.json', 3500);
    await _installPack('18', 'unit_pack18.json', 200);
    await _installPack('17', 'unit_pack17.json', 9100);
  }

  Future<void> _installPack(String version, String asset, int count) async {
    final marker = 'content:unit-pack-$version';
    if (await pref(marker) == 'installed') return;
    if ((await rows("SELECT count(*) AS n FROM q WHERE id GLOB ?", [
          'SC$version-[0-9][0-9][0-9][0-9]',
        ])).single['n'] ==
        count) {
      await setPref(marker, 'installed');
      return;
    }
    final data =
        jsonDecode(await rootBundle.loadString('assets/$asset')) as List;
    await transaction(() async {
      await batch((b) {
        for (final row in data) {
          b.customStatement(
            'INSERT OR IGNORE INTO q VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
            List<Object?>.from(row),
          );
        }
      });
      await setPref(marker, 'installed');
    });
  }

  Future<List<RowData>> rows(
    String sql, [
    List<Object> args = const [],
  ]) async => (await customSelect(
    sql,
    variables: args.map((v) => Variable(v)).toList(),
  ).get()).map((r) => r.data).toList();
  Future<void> setPref(String id, String value) =>
      customStatement('INSERT OR REPLACE INTO prefs VALUES(?,?)', [id, value]);
  Future<String> pref(String id, [String fallback = '']) async =>
      (await rows('SELECT value FROM prefs WHERE id=?', [
        id,
      ])).firstOrNull?['value'] ??
      fallback;
  Future<String> exam(
    String title,
    List<String> ids, {
    String? copy,
    int minutes = 0,
  }) async {
    if (ids.isEmpty) throw const FormatException('출제할 문항이 없습니다.');
    final id = uid();
    await transaction(() async {
      await customStatement('INSERT INTO exams VALUES(?,?,?,0)', [
        id,
        title,
        DateTime.now().toIso8601String(),
      ]);
      if (minutes > 0)
        await setPref(
          'deadline:$id',
          DateTime.now().add(Duration(minutes: minutes)).toIso8601String(),
        );
      for (final (i, q) in ids.toSet().indexed) {
        await customStatement('INSERT INTO items(exam,qid,pos) VALUES(?,?,?)', [
          id,
          q,
          i,
        ]);
        if (copy != null)
          await customStatement(
            "UPDATE items SET ink=coalesce((SELECT ink FROM items WHERE exam=? AND qid=?),'[]') WHERE exam=? AND qid=?",
            [copy, q, id, q],
          );
      }
    });
    return id;
  }

  Future<void> submit(String id) => transaction(() async {
    final data = await rows(
      'SELECT i.*,q.key,q.kind FROM items i JOIN q ON q.id=i.qid JOIN exams e ON e.id=i.exam WHERE exam=? AND e.submitted=0',
      [id],
    );
    for (final item in data) {
      final mark = grade(item);
      await customStatement(
        'UPDATE items SET mark=?,due=? WHERE exam=? AND qid=?',
        [
          mark,
          mark == '오답'
              ? DateTime.now().add(const Duration(days: 1)).toIso8601String()
              : '',
          id,
          item['qid'],
        ],
      );
    }
    await customStatement('UPDATE exams SET submitted=1 WHERE id=?', [id]);
  });
  Future<Uint8List> backup() async {
    final body = await transaction(() async {
      final tables = <String, dynamic>{};
      for (final t in ['q', 'exams', 'items', 'prefs']) {
        tables[t] = (await rows('SELECT * FROM $t'))
            .map(
              (r) => {
                for (final e in r.entries)
                  e.key: e.value is Uint8List ? base64Encode(e.value) : e.value,
              },
            )
            .toList();
      }
      return jsonEncode(tables);
    });
    return Uint8List.fromList(
      gzip.encode(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'hash': sha256.convert(utf8.encode(body)).toString(),
            'body': body,
          }),
        ),
      ),
    );
  }

  Future<void> restore(Uint8List bytes) async {
    final env = jsonDecode(utf8.decode(gzip.decode(bytes)));
    if (env['version'] != 1 ||
        sha256.convert(utf8.encode(env['body'])).toString() != env['hash'])
      throw const FormatException('백업 버전 또는 체크섬 오류');
    final data = jsonDecode(env['body']);
    await transaction(() async {
      for (final t in ['q', 'exams', 'items', 'prefs']) {
        final columns = (await rows(
          'PRAGMA table_info($t)',
        )).map((r) => r['name'] as String).toList();
        await customStatement('DELETE FROM $t');
        for (final r in data[t] as List) {
          if (columns.any((c) => !r.containsKey(c)))
            throw const FormatException('필수 필드 누락');
          await customStatement(
            'INSERT INTO $t VALUES(${List.filled(columns.length, '?').join(',')})',
            [
              for (final c in columns)
                c == 'picture' && r[c] != null ? base64Decode(r[c]) : r[c],
            ],
          );
        }
      }
      if ((await rows(
        'SELECT 1 FROM items i LEFT JOIN q ON q.id=i.qid LEFT JOIN exams e ON e.id=i.exam WHERE q.id IS NULL OR e.id IS NULL LIMIT 1',
      )).isNotEmpty)
        throw const FormatException('연결되지 않은 기록');
      await installUnitPack();
    });
  }
}

String grade(RowData r) {
  final answer = (r['reply'] as String).trim(),
      key = (r['key'] as String).trim();
  if (answer.isEmpty) return '미응답';
  if (key.isEmpty || r['kind'] == 'review') return '검토';
  if (r['kind'] == 'choice') return answer == key ? '정답' : '오답';
  if (r['kind'] == 'numeric') return numeric(answer, key);
  if (r['kind'] == 'polynomial') return algebra(answer, key);
  if (r['kind'] == 'multi') {
    final a = answer.split(',').map((x) => x.trim()).toSet(),
        b = key.split(',').map((x) => x.trim()).toSet();
    return a.length == b.length && b.every(a.contains) ? '정답' : '오답';
  }
  if (r['kind'] == 'short') return answer == key ? '정답' : '검토';
  return '검토';
}
