import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'store.dart';
import 'grading.dart';

String classify(String text) {
  final rules = {
    '화학': ['분자', '반응식', '원자', '용해도', '산화'],
    '물리학': ['전류', '속력', '자기장', '열평형'],
    '생명과학': ['세포', '유전', '광합성', '염색체'],
    '지구과학': ['행성', '별자리', '기압', '해류'],
    '수학': ['함수', '미분', '방정식'],
  };
  final scores = {
    for (final e in rules.entries) e.key: e.value.where(text.contains).length,
  };
  final sorted = scores.keys.toList()
    ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
  return scores[sorted.first]! > 0 ? sorted.first : '미분류';
}

Future<void> insertQuestion(
  Store db,
  RowData r, {
  required String source,
  Uint8List? picture,
}) async {
  final body = (r['body'] ?? '').toString().trim();
  if (body.isEmpty && picture == null)
    throw const FormatException('본문이 필요합니다.');
  final choices = r['choices'] is List
      ? List<String>.from(r['choices'])
      : (r['choices'] ?? '')
            .toString()
            .split('|')
            .where((e) => e.isNotEmpty)
            .toList();
  var key = (r['key'] ?? '').toString();
  final custom = r['kind'];
  if (custom == 'numeric') {
    final rubric = r['rubric'] ?? jsonDecode(key);
    if (rubric is! Map ||
        rubric['value'] is! num ||
        !units.containsKey(rubric['unit'] ?? '') ||
        (rubric['tolerance'] ?? 0) < 0)
      throw const FormatException('수치형 채점 기준 오류');
    key = jsonEncode(rubric);
  }
  if (custom == 'polynomial' && polynomial(key) == null)
    throw const FormatException('정수 계수 한 변수 다항식만 가능합니다.');
  final kind = ['multi', 'numeric', 'polynomial'].contains(custom)
      ? custom
      : choices.isNotEmpty
      ? 'choice'
      : key.isEmpty
      ? 'review'
      : 'short';
  if (kind == 'choice' &&
      choices.isNotEmpty &&
      (choices.length < 2 ||
          key.isNotEmpty &&
              (int.tryParse(key) == null ||
                  int.parse(key) < 1 ||
                  int.parse(key) > choices.length)))
    throw const FormatException('선택지와 정답 번호를 확인하세요.');
  final subject = (r['subject'] ?? '').toString();
  final level = r['level'] ?? '중';
  if (!levels.contains(level)) throw const FormatException('난이도 오류');
  final id = r['id'] ?? 'MY-${uid()}';
  await db.transaction(() async {
    await db
        .customStatement('INSERT INTO q VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)', [
          id,
          subject.isEmpty ? classify(body) : subject,
          (r['unit'] ?? '').toString().trim().isEmpty ? '사용자 등록' : r['unit'],
          r['topic'] ?? '미분류',
          level,
          body,
          jsonEncode(choices),
          key,
          r['solution'] ?? '',
          kind,
          0,
          0,
          picture,
          source,
        ]);
    await db.setPref(
      'grade:$id',
      (r['grade'] ?? '').toString().trim().isEmpty
          ? '미분류'
          : r['grade'].toString().trim(),
    );
  });
}

class Editor extends StatefulWidget {
  final Store db;
  final RowData? draft;
  final String? id;
  final String text, source;
  final Uint8List? image;
  const Editor({
    super.key,
    required this.db,
    this.draft,
    this.id,
    this.text = '',
    this.source = '직접 등록',
    this.image,
  });
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final fields = <String, TextEditingController>{
    for (final s in [
      'body',
      'grade',
      'subject',
      'unit',
      'topic',
      'choices',
      'key',
      'solution',
    ])
      s: TextEditingController(),
  };
  String level = '중', note = '';
  bool ready = false, seed = false;
  Uint8List? picture;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    picture = widget.image;
    fields['body']!.text = widget.text;
    final draft = widget.draft;
    if (draft != null) {
      for (final k in fields.keys) {
        final v = draft[k];
        fields[k]!.text = v is List ? v.join('|') : v?.toString() ?? '';
      }
      level = levels.contains(draft['level']) ? draft['level'] : '중';
    }
    if (widget.id != null) {
      final r = (await widget.db.rows('SELECT * FROM q WHERE id=?', [
        widget.id!,
      ])).single;
      for (final k in fields.keys) {
        fields[k]!.text = k == 'choices'
            ? (jsonDecode(r[k]) as List).join('|')
            : r[k] ?? '';
      }
      fields['grade']!.text = await widget.db.pref(
        'grade:${widget.id}',
        schoolGrade(r),
      );
      level = r['level'];
      picture = r['picture'];
      seed = r['page'] > 0;
      note = await widget.db.pref('memo:${widget.id}');
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.id ??
            (widget.draft == null ? '문제 등록 및 검토' : 'AI 초안 · 정답과 조건 검토'),
      ),
    ),
    body: !ready
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(18),
            children: [
              if (picture != null) Image.memory(picture!),
              for (final pair in {
                'body': '문제 본문',
                'grade': '학년 (예: 중2)',
                'subject': '과목',
                'unit': '대단원',
                'topic': '소단원 · 개념',
                'choices': '보기 ( | 로 구분)',
                'key': '채점용 정답 (객관식은 번호)',
                'solution': '정답 해설',
              }.entries)
                TextField(
                  controller: fields[pair.key],
                  readOnly:
                      seed &&
                      ['body', 'choices', 'key', 'solution'].contains(pair.key),
                  minLines: 1,
                  maxLines: 5,
                  decoration: InputDecoration(labelText: pair.value),
                ),
              TextButton(
                onPressed: () => setState(
                  () =>
                      fields['subject']!.text = classify(fields['body']!.text),
                ),
                child: const Text('본문에서 과목 추정'),
              ),
              DropdownButton<String>(
                value: level,
                items: [
                  for (final l in levels)
                    DropdownMenuItem(value: l, child: Text(l)),
                ],
                onChanged: (v) => setState(() => level = v!),
              ),
              if (widget.id != null)
                TextFormField(
                  initialValue: note,
                  decoration: const InputDecoration(labelText: '개인 메모'),
                  onChanged: (v) => note = v,
                ),
              FilledButton(
                onPressed: () async {
                  try {
                    final data = <String, dynamic>{
                      for (final e in fields.entries) e.key: e.value.text,
                      'level': level,
                    };
                    if (widget.id == null) {
                      await insertQuestion(
                        widget.db,
                        data,
                        source: widget.source,
                        picture: picture,
                      );
                    } else {
                      await widget.db.transaction(() async {
                        if (!seed) {
                          final used = (await widget.db.rows(
                            'SELECT 1 FROM items WHERE qid=? LIMIT 1',
                            [widget.id!],
                          )).isNotEmpty;
                          if (used) {
                            throw const FormatException(
                              '시험지에 사용한 문항은 풀이 기록 보존을 위해 편집할 수 없습니다.',
                            );
                          }
                          await widget.db.customStatement(
                            'DELETE FROM q WHERE id=?',
                            [widget.id],
                          );
                          await insertQuestion(
                            widget.db,
                            {...data, 'id': widget.id},
                            source: widget.source,
                            picture: picture,
                          );
                        } else {
                          await widget.db.customStatement(
                            'UPDATE q SET subject=?,unit=?,topic=?,level=? WHERE id=?',
                            [
                              data['subject'],
                              data['unit'],
                              data['topic'],
                              level,
                              widget.id,
                            ],
                          );
                        }
                        await widget.db.setPref(
                          'grade:${widget.id}',
                          fields['grade']!.text.trim().isEmpty
                              ? '미분류'
                              : fields['grade']!.text.trim(),
                        );
                        await widget.db.setPref('memo:${widget.id}', note);
                      });
                    }
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    if (context.mounted)
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
                child: const Text('저장'),
              ),
            ],
          ),
  );
}
