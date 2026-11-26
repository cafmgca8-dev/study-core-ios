import 'dart:convert';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'assistant.dart';
import 'store.dart';

class PaperEntry extends StatefulWidget {
  final Store db;
  final String exam;
  const PaperEntry({super.key, required this.db, required this.exam});
  @override
  State<PaperEntry> createState() => _PaperEntryState();
}

class _PaperEntryState extends State<PaperEntry> {
  List<RowData> rows = [];
  final edits = <TextEditingController>[];
  Uint8List? photo;
  String? path;
  int page = 0, count = 1, turns = 0;
  bool busy = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    widget.db
        .rows('SELECT qid,reply FROM items WHERE exam=? ORDER BY pos', [
          widget.exam,
        ])
        .then((r) {
          if (!mounted) return;
          setState(() {
            rows = r;
            edits.addAll(r.map((e) => TextEditingController(text: e['reply'])));
          });
        });
  }

  @override
  void dispose() {
    for (final c in edits) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pdf() async {
    final r = await const MethodChannel(
      'study_core/document',
    ).invokeMapMethod<String, dynamic>('page', {'path': path, 'index': page});
    photo = r!['bytes'];
    count = r['count'];
  }

  Future<void> choose() async {
    final f = (await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    ))?.files.single;
    if (f == null) return;
    page = 0;
    turns = 0;
    path = f.extension?.toLowerCase() == 'pdf' ? f.path : null;
    if (path != null) {
      await pdf();
    } else {
      photo = f.bytes;
      count = 1;
    }
  }

  Future<void> run(Future<void> Function() job) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await job();
    } catch (e) {
      error = '$e';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> readPhoto() async {
    final codec = await ui.instantiateImageCodec(
      photo!,
      targetWidth: 850,
      allowUpscaling: false,
    );
    final im = (await codec.getNextFrame()).image;
    final png = await im.toByteData(format: ui.ImageByteFormat.png);
    im.dispose();
    codec.dispose();
    if (!mounted) return;
    final ret = await askModel(
      context,
      widget.db,
      'paper',
      '시험지 순번과 문제 ID: ' +
          rows
              .asMap()
              .entries
              .map((e) => '${e.key + 1}=${e.value['qid']}')
              .join(', '),
      '',
      image: base64Encode(png!.buffer.asUint8List()),
    );
    if (ret == null) return;
    final answers = jsonDecode(ret) as Map;
    for (var i = 0; i < rows.length; i++) {
      final value = answers[rows[i]['qid']];
      if (value is String && value.isNotEmpty) edits[i].text = value;
    }
  }

  @override
  Widget build(context) => Scaffold(
    appBar: AppBar(title: const Text('종이 답안 확인')),
    body: SafeArea(
      child: Column(
        children: [
          Wrap(
            children: [
              TextButton(
                onPressed: busy ? null : () => run(choose),
                child: const Text('사진 · PDF 열기'),
              ),
              if (photo != null) ...[
                IconButton(
                  tooltip: '회전',
                  onPressed: () => setState(() => turns++),
                  icon: const Icon(Icons.rotate_right),
                ),
                TextButton(
                  onPressed: busy ? null : () => run(readPhoto),
                  child: const Text('AI 인식 후 검토'),
                ),
              ],
            ],
          ),
          if (error != '') Text(error),
          if (busy) const LinearProgressIndicator(),
          if (photo != null)
            Expanded(
              child: InteractiveViewer(
                maxScale: 6,
                child: RotatedBox(
                  quarterTurns: turns,
                  child: Image.memory(photo!),
                ),
              ),
            ),
          if (path != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: busy || page == 0
                      ? null
                      : () => run(() async {
                          page--;
                          await pdf();
                        }),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${page + 1}/$count'),
                IconButton(
                  onPressed: busy || page + 1 == count
                      ? null
                      : () => run(() async {
                          page++;
                          await pdf();
                        }),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => TextField(
                controller: edits[i],
                decoration: InputDecoration(
                  labelText: '${i + 1}. ${rows[i]['qid']} · 확인한 답안',
                ),
              ),
            ),
          ),
          FilledButton(
            onPressed: busy || rows.isEmpty
                ? null
                : () async {
                    await widget.db.transaction(() async {
                      for (var i = 0; i < rows.length; i++) {
                        await widget.db.customStatement(
                          'UPDATE items SET reply=? WHERE exam=? AND qid=? AND EXISTS (SELECT 1 FROM exams WHERE id=? AND submitted=0)',
                          [
                            edits[i].text,
                            widget.exam,
                            rows[i]['qid'],
                            widget.exam,
                          ],
                        );
                      }
                    });
                    if (context.mounted) Navigator.pop(context);
                  },
            child: const Text('확인한 답안 저장'),
          ),
        ],
      ),
    ),
  );
}
