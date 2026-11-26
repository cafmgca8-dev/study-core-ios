import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'store.dart';
import 'ink.dart';

Future<Uint8List> examPdf(Store db, String id, String mode) async {
  final pages = await db.rows(
    'SELECT qid FROM items WHERE exam=? ORDER BY pos',
    [id],
  );
  final doc = pw.Document();
  for (final (pageIndex, p) in pages.indexed) {
    final row = (await db.rows(
      'SELECT q.*,ink,mark,reply FROM q JOIN items i ON q.id=i.qid WHERE exam=? AND qid=?',
      [id, p['qid']],
    )).single;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 620, 1160),
      Paint()..color = Colors.white,
    );
    final Uint8List? bytes = row['picture'];
    void text(String s, double y, double size) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(color: Colors.black, fontSize: size),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 588);
      tp.paint(canvas, Offset(16, y));
    }

    if (mode == '정답 해설') {
      text("${row['id']}\n\n${row['solution']}", 20, 17);
    } else {
      if (bytes != null) {
        final codec = await ui.instantiateImageCodec(bytes);
        final img = (await codec.getNextFrame()).image;
        final scale = (588 / img.width).clamp(0.0, 788 / img.height);
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromLTWH(
            (620 - img.width * scale) / 2,
            16,
            img.width * scale,
            img.height * scale,
          ),
          Paint(),
        );
        img.dispose();
        codec.dispose();
      } else {
        text(
          "${row['body']}\n${(jsonDecode(row['choices']) as List).asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}",
          16,
          19,
        );
      }
      if (mode != '원본')
        StrokePainter(
          jsonDecode(row['ink']),
        ).paint(canvas, const Size(620, 1160));
      if (mode == '채점 포함')
        text("${row['mark']} · 제출 답안 ${row['reply']}", 1115, 16);
    }
    final pic = recorder.endRecording();
    final img = await pic.toImage(1240, 2320);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final mem = pw.MemoryImage(png!.buffer.asUint8List());
    img.dispose();
    pic.dispose();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (_) => pw.Column(
          children: [
            pw.Expanded(child: pw.Image(mem)),
            pw.Text(
              'STUDY CORE | ${id} | ${p['qid']} | ${pageIndex + 1}',
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
