import 'dart:convert';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:file_picker/file_picker.dart';
import 'export.dart';
import 'store.dart';
import 'ink.dart';
import 'assistant.dart';
import 'recognize.dart';
import 'paper.dart';
import 'editor.dart';

Widget original(RowData q) {
  if (q['picture'] != null)
    return Image.memory(
      q['picture'],
      fit: BoxFit.contain,
      width: 588,
      gaplessPlayback: true,
    );
  final body = q['body'] as String;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final part
          in body
              .splitMapJoin(
                RegExp(r'\$([^\$]+)\$'),
                onMatch: (m) => '\u0000${m[0]}\u0000',
              )
              .split('\u0000'))
        if (part.startsWith(r'$') && part.endsWith(r'$') && part.length > 1)
          Math.tex(
            part.substring(1, part.length - 1),
            textStyle: const TextStyle(color: Colors.black),
          )
        else
          Text(part, style: const TextStyle(color: Colors.black, fontSize: 19)),
      for (final (i, c) in (jsonDecode(q['choices']) as List).indexed)
        Text(
          '${i + 1}. $c',
          style: const TextStyle(color: Colors.black, fontSize: 17),
        ),
    ],
  );
}

class Workbook extends StatefulWidget {
  final Store db;
  final String id;
  final int index;
  const Workbook({
    super.key,
    required this.db,
    required this.id,
    this.index = 0,
  });
  @override
  State<Workbook> createState() => _WorkbookState();
}

class _WorkbookState extends State<Workbook> with WidgetsBindingObserver {
  Store get db => widget.db;
  late int pos = widget.index;
  List<RowData> pages = [];
  RowData? q;
  bool done = false, busy = false;

  final reply = TextEditingController();
  final clock = Stopwatch();
  Timer? timer;
  DateTime? deadline;
  int remaining = 0;
  void checkTime() {
    if (!mounted || done || deadline == null) return;
    final seconds = deadline!.difference(DateTime.now()).inSeconds;
    if (seconds <= 0 && !busy) {
      timer?.cancel();
      setState(() => busy = true);
      tick();
      writes.then((_) => db.submit(widget.id)).then((_) => init()).whenComplete(
        () {
          if (mounted) setState(() => busy = false);
        },
      );
    } else if (seconds != remaining)
      setState(() => remaining = seconds);
  }

  Future<void> writes = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    init();
  }

  Future<void> init() async {
    done =
        (await db.rows('SELECT submitted FROM exams WHERE id=?', [
          widget.id,
        ])).single['submitted'] ==
        1;
    pages = await db.rows(
      'SELECT qid,mark FROM items WHERE exam=? ORDER BY pos',
      [widget.id],
    );
    await load();
    timer?.cancel();
    deadline = DateTime.tryParse(await db.pref('deadline:${widget.id}'));
    if (mounted && !done && deadline != null) {
      timer = Timer.periodic(const Duration(seconds: 1), (_) => checkTime());
      checkTime();
    }
  }

  Future<void> load() async {
    final r = (await db.rows(
      'SELECT q.*,i.reply,i.ink,i.flag,i.mark,i.reason,i.due,i.seconds FROM q JOIN items i ON q.id=i.qid WHERE exam=? AND pos=?',
      [widget.id, pos],
    )).single;
    if (!mounted) return;
    reply.text = r['reply'];
    clock.reset();
    if (!done) clock.start();
    setState(() => q = Map.of(r));
  }

  void update(String column, Object v) {
    final id = q!['id'];
    q![column] = v;
    writes = writes.then(
      (_) => db.customStatement(
        'UPDATE items SET $column=? WHERE exam=? AND qid=?',
        [v, widget.id, id],
      ),
    );
  }

  void tick() {
    clock.stop();
    if (q != null && !done) {
      update('seconds', (q!['seconds'] as int) + clock.elapsed.inSeconds);
    }
    clock.reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!done) clock.start();
    } else if (clock.isRunning) {
      tick();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    tick();
    WidgetsBinding.instance.removeObserver(this);
    reply.dispose();
    super.dispose();
  }

  Future<void> goto(int v) async {
    if (busy) return;
    setState(() => busy = true);
    tick();
    await writes;
    pos = v;
    await load();
    if (mounted) setState(() => busy = false);
  }

  Future<void> submit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('이 시험지를 제출할까요?'),
        content: const Text('미응답 문항도 함께 기록됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('계속 풀기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('제출'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    tick();
    await writes;
    await db.submit(widget.id);
    await init();
    if (mounted) setState(() => busy = false);
  }

  Future<void> review(String mode) async {
    final qid = q!['id'] as String;
    String target = qid;
    if (mode == '유사 문제') {
      final related = await db.rows(
        'SELECT id FROM q WHERE id!=? AND subject=? AND topic=? ORDER BY (kind=?) DESC,(level=?) DESC,random() LIMIT 1',
        [qid, q!['subject'], q!['topic'], q!['kind'], q!['level']],
      );
      if (related.isEmpty) {
        if (mounted)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('같은 소단원에 다른 문항이 없습니다.')));
        return;
      }
      target = related.first['id'];
    }
    final id = await db.exam('$mode · $target', [
      target,
    ], copy: mode == '기존 필기 수정' ? widget.id : null);
    if (mounted)
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Workbook(db: db, id: id),
        ),
      );
  }

  Future<void> ai(String op) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = q!;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawColor(Colors.white, BlendMode.src);
      StrokePainter(jsonDecode(r['ink'])).paint(canvas, const Size(620, 820));
      final pic = rec.endRecording();
      final im = await pic.toImage(620, 820);
      final png = await im.toByteData(format: ui.ImageByteFormat.png);
      pic.dispose();
      im.dispose();
      if (!mounted) return;
      final result = await askModel(
        context,
        db,
        op,
        r['body'] + '\n' + r['choices'],
        r['reply'],
        image: op == 'review' ? base64Encode(png!.buffer.asUint8List()) : '',
      );
      if (result == null || !mounted) return;
      if (op == 'generate') {
        final draft = Map<String, dynamic>.from(jsonDecode(result));
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                Editor(db: db, draft: draft, source: 'AI 생성 · 사용자 검토'),
          ),
        );
      } else {
        await db.setPref('analysis:${widget.id}:${r['id']}', result);
        if (mounted)
          await showDialog(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('AI 풀이 검토 · 참고용'),
              content: SingleChildScrollView(child: SelectableText(result)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('닫기'),
                ),
              ],
            ),
          );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('AI 요청 실패 · $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> compare() async {
    final r = q!;
    final older = await db.rows(
      'SELECT i.ink,i.reply,i.mark,e.created FROM items i JOIN exams e ON e.id=i.exam WHERE i.qid=? AND i.exam!=? AND e.submitted=1 ORDER BY created DESC LIMIT 1',
      [r['id'], widget.id],
    );
    if (!mounted) return;
    if (older.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('같은 문항의 다른 제출 기록이 없습니다.')));
      return;
    }
    Widget side(String label, RowData data) => Expanded(
      child: Column(
        children: [
          Text(label),
          Text("${data['mark']} · ${data['reply']}"),
          Expanded(
            child: InkSheet(
              original: original(r),
              workbookPage: true,
              strokes: jsonDecode(data['ink']),
              readonly: true,
              changed: (_) {},
            ),
          ),
        ],
      ),
    );
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(title: Text("${r['id']} 풀이 비교")),
          body: SafeArea(
            child: Row(
              children: [
                side('다른 제출 기록', older.first),
                const VerticalDivider(),
                side('열어 둔 기록', r),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> paper() async {
    tick();
    await writes;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaperEntry(db: db, exam: widget.id),
      ),
    );
    if (mounted) await init();
  }

  Future<void> manual(String mark) async {
    final due = DateTime.now().add(const Duration(days: 1)).toIso8601String();
    await db.customStatement(
      'UPDATE items SET mark=?,due=? WHERE exam=? AND qid=?',
      [mark, mark == '오답' ? due : '', widget.id, q!['id']],
    );
    await init();
  }

  Future<void> export(String mode) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await writes;
      await FilePicker.platform.saveFile(
        fileName: 'study-${widget.id}.pdf',
        bytes: await examPdf(db, widget.id, mode),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('PDF 저장 실패 · $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(context) {
    final r = q;
    if (r == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final marks = {
      for (final m in ['정답', '오답', '미응답', '검토'])
        m: pages.where((p) => p['mark'] == m).length,
    };
    Widget answer() {
      final options = jsonDecode(r['choices']) as List;
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (done) ...[
              Text(
                marks.entries.map((e) => '${e.key} ${e.value}').join(' · '),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              Text(
                "${r['mark']}   제출 답안 · ${r['reply'] == '' ? '미응답' : r['reply']}",
                style: Theme.of(context).textTheme.titleMedium,
              ),
              SelectableText(r['solution']),
              if (r['mark'] == '검토')
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => manual('정답'),
                      child: const Text('직접 채점 · 정답'),
                    ),
                    TextButton(
                      onPressed: () => manual('오답'),
                      child: const Text('직접 채점 · 오답'),
                    ),
                  ],
                ),
              if (r['mark'] == '오답')
                DropdownButton<String>(
                  hint: const Text('오답 원인 기록'),
                  value: r['reason'] == '' ? null : r['reason'],
                  items: [
                    for (final v in [
                      '개념 부족',
                      '계산 실수',
                      '조건 누락',
                      '공식 적용 오류',
                      '시간 부족',
                      '해석 오류',
                    ])
                      DropdownMenuItem(value: v, child: Text(v)),
                  ],
                  onChanged: (v) => setState(() => update('reason', v!)),
                ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: busy ? null : () => ai('review'),
                    child: const Text('AI 풀이 검토'),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => ai('generate'),
                    child: const Text('AI 유사 문항 초안'),
                  ),
                  for (final m in ['새로 풀기', '기존 필기 수정', '유사 문제'])
                    TextButton(onPressed: () => review(m), child: Text(m)),
                ],
              ),
            ] else if (r['kind'] == 'choice')
              Wrap(
                spacing: 8,
                children: [
                  for (
                    var i = 1;
                    i <= (options.isEmpty ? 5 : options.length);
                    i++
                  )
                    ChoiceChip(
                      label: Text('$i'),
                      selected: reply.text == '$i',
                      onSelected: (_) => setState(() {
                        reply.text = '$i';
                        update('reply', '$i');
                      }),
                    ),
                ],
              )
            else
              TextField(
                controller: reply,
                decoration: const InputDecoration(
                  labelText: '제출할 최종 답안',
                  hintText: '필기와 별도로 입력하세요',
                ),
                onChanged: (v) => update('reply', v),
              ),
          ],
        ),
      );
    }

    final sheet = InkSheet(
      key: ValueKey('${widget.id}/${r['id']}/$done'),
      original: original(r),
      workbookPage: true,
      strokes: jsonDecode(r['ink']),
      readonly: done,
      changed: (v) => update('ink', jsonEncode(v)),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(r['id']),
        actions: [
          IconButton(
            tooltip: '최종 답안 필기',
            onPressed: done
                ? null
                : () async {
                    final v = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AnswerPad(
                          db: db,
                          record: 'answer-ink:${widget.id}:${r['id']}',
                        ),
                      ),
                    );
                    if (v != null && v.isNotEmpty && mounted) {
                      setState(() {
                        reply.text = v;
                        update('reply', v);
                      });
                    }
                  },
            icon: const Icon(Icons.gesture),
          ),
          IconButton(
            tooltip: '나중에 풀기',
            onPressed: done
                ? null
                : () => setState(() => update('flag', r['flag'] == 1 ? 0 : 1)),
            icon: Icon(r['flag'] == 1 ? Icons.flag : Icons.flag_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'PDF 저장',
            onSelected: (v) {
              if (v == '종이 답안') {
                paper();
              } else if (v == '풀이 비교') {
                compare();
              } else {
                export(v);
              }
            },
            itemBuilder: (_) => [
              for (final s in [
                if (!done) '종이 답안',
                if (done) '풀이 비교',
                '원본',
                '필기 포함',
                if (done) ...['채점 포함', '정답 해설'],
              ])
                PopupMenuItem(
                  value: s,
                  child: Text(['종이 답안', '풀이 비교'].contains(s) ? s : '$s PDF'),
                ),
            ],
          ),
          if (!done)
            TextButton(
              onPressed: busy ? null : submit,
              child: const Text('제출'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!done && deadline != null)
              Text('남은 시간 ${remaining ~/ 60}분 ${remaining % 60}초'),
            if (busy) const LinearProgressIndicator(),
            Expanded(child: sheet),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .28,
              ),
              child: answer(),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: busy || pos == 0 ? null : () => goto(pos - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                DropdownButton<int>(
                  value: pos,
                  items: [
                    for (var i = 0; i < pages.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text('${i + 1} / ${pages.length}'),
                      ),
                  ],
                  onChanged: busy ? null : (v) => goto(v!),
                ),
                IconButton(
                  onPressed: busy || pos + 1 == pages.length
                      ? null
                      : () => goto(pos + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
