import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'assistant.dart';
import 'ink.dart';
import 'store.dart';

class AnswerPad extends StatefulWidget {
  final Store db;
  final String record;
  const AnswerPad({super.key, required this.db, required this.record});
  @override
  State<AnswerPad> createState() => _AnswerPadState();
}

class _AnswerPadState extends State<AnswerPad> {
  List? strokes;
  bool working = false;
  final text = TextEditingController();
  @override
  void initState() {
    super.initState();
    widget.db.pref(widget.record, '[]').then((s) {
      if (mounted) setState(() => strokes = jsonDecode(s));
    });
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> recognize() async {
    setState(() => working = true);
    try {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..drawColor(Colors.white, BlendMode.src);
      StrokePainter(strokes!).paint(canvas, const Size(620, 820));
      final pic = rec.endRecording();
      final image = await pic.toImage(620, 820);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      pic.dispose();
      if (!mounted) return;
      final result = await askModel(
        context,
        widget.db,
        'recognize',
        '',
        '',
        image: base64Encode(bytes!.buffer.asUint8List()),
      );
      if (mounted && result != null) text.text = result.trim();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(context) => Scaffold(
    appBar: AppBar(title: const Text('최종 답안 필기')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: strokes == null
                ? const Center(child: CircularProgressIndicator())
                : InkSheet(
                    original: const SizedBox.shrink(),
                    strokes: strokes!,
                    changed: (s) {
                      strokes = s;
                      widget.db.setPref(widget.record, jsonEncode(s));
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: text,
              decoration: const InputDecoration(
                labelText: '인식 결과 확인 · 직접 수정 가능',
              ),
            ),
          ),
          Wrap(
            children: [
              TextButton(
                onPressed: strokes == null || working ? null : recognize,
                child: Text(working ? '인식 중…' : 'AI 손글씨 인식'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, text.text.trim()),
                child: const Text('확인한 답안 적용'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
