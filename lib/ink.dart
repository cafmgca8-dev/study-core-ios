import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'store.dart';

class InkSheet extends StatefulWidget {
  final Widget original;
  final List strokes;
  final ValueChanged<List> changed;
  final bool readonly, workbookPage;
  const InkSheet({
    super.key,
    required this.original,
    required this.strokes,
    required this.changed,
    this.readonly = false,
    this.workbookPage = false,
  });
  @override
  State<InkSheet> createState() => _InkSheetState();
}

class _InkSheetState extends State<InkSheet> {
  late List strokes = List.of(widget.strokes);
  final undo = <List>[], redo = <List>[];
  bool touch = false;
  String tool = '볼펜';
  int color = 0xff163d85;
  double width = 2;
  int? active;
  RowData? live;
  int lastDraft = 0;
  Set<String> selected = {};
  Offset? drag;
  List clipboard = [];
  Offset xy(List p) => Offset(p[0] + 0.0, p[1] + 0.0);
  void transform({
    Offset delta = Offset.zero,
    double scale = 1,
    double angle = 0,
  }) {
    final points = [
      for (final s in strokes)
        if (selected.contains(s['id']))
          for (final p in s['points']) xy(p),
    ];
    if (points.isEmpty) return;
    final center = points.reduce((a, b) => a + b) / points.length.toDouble();
    List shift(List p) {
      final v = (xy(p) - center) * scale;
      final t =
          center +
          delta +
          Offset(
            v.dx * cos(angle) - v.dy * sin(angle),
            v.dx * sin(angle) + v.dy * cos(angle),
          );
      return [t.dx, t.dy, ...p.skip(2)];
    }

    strokes = [
      for (final s in strokes)
        if (selected.contains(s['id']))
          {
            ...s,
            'points': [for (final p in s['points']) shift(p)],
          }
        else
          s,
    ];
  }

  void transformOnce({double scale = 1, double angle = 0}) {
    checkpoint();
    transform(scale: scale, angle: angle);
    save();
    setState(() {});
  }

  final matrix = TransformationController();
  final fingers = <int, Offset>{};
  Offset? anchor;
  double initialSpan = 1, initialScale = 1;
  void checkpoint() {
    undo.add(List.of(strokes));
    if (undo.length > 60) undo.removeAt(0);
    redo.clear();
  }

  void save() {
    widget.changed(List.of(strokes));
  }

  List point(PointerEvent e) => [
    e.localPosition.dx,
    e.localPosition.dy,
    e.pressure,
    e.tilt,
    e.timeStamp.inMicroseconds,
  ];
  bool pen(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus ||
      e.kind == PointerDeviceKind.invertedStylus;
  void down(PointerDownEvent e) {
    if (widget.readonly || active != null || (!pen(e) && !touch)) return;
    active = e.pointer;
    checkpoint();
    if (pen(e)) fingers.clear();
    if (tool == '선택 이동') {
      drag = e.localPosition;
      return;
    }
    if (tool == '부분 지우개' ||
        tool == '획 지우개' ||
        e.kind == PointerDeviceKind.invertedStylus) {
      erase(e);
      return;
    }
    live = {
      'id': uid(),
      'tool': tool,
      'color': color,
      'width': width,
      'points': [point(e)],
    };
    setState(() {});
  }

  void erase(PointerEvent e) {
    if (tool == '부분 지우개') {
      final remaining = [];
      for (final s in strokes) {
        final pts = s['points'] as List;
        if (!pts.any((p) => (xy(p) - e.localPosition).distance < 14)) {
          remaining.add(s);
          continue;
        }
        var run = [];
        void flush() {
          if (run.isNotEmpty) {
            remaining.add({...s, 'id': uid(), 'points': run});
            run = [];
          }
        }

        for (final p in pts) {
          if ((xy(p) - e.localPosition).distance < 14) {
            flush();
          } else {
            run.add(p);
          }
        }
        flush();
      }
      strokes = remaining;
      setState(() {});
      return;
    }
    strokes = List.of(strokes)
      ..removeWhere(
        (s) => (s['points'] as List).any(
          (p) =>
              (Offset(p[0] + 0.0, p[1] + 0.0) - e.localPosition).distance < 14,
        ),
      );
    setState(() {});
  }

  void move(PointerMoveEvent e) {
    if (active != e.pointer) return;
    if (tool == '선택 이동' && drag != null) {
      transform(delta: e.localPosition - drag!);
      drag = e.localPosition;
      setState(() {});
      return;
    }
    if (live == null) {
      erase(e);
      return;
    }
    final points = live!['points'] as List;
    if (tool == '직선' || tool == '사각형' || tool == '타원') {
      if (points.length > 1) points.removeLast();
    }
    points.add(point(e));
    final now = e.timeStamp.inMilliseconds;
    if (tool != '올가미' && now - lastDraft >= 350) {
      lastDraft = now;
      widget.changed([...strokes, live]);
    }
    setState(() {});
  }

  void finish(PointerEvent e) {
    if (active != e.pointer) return;
    if (live != null && tool == '올가미') {
      final pts = live!['points'] as List;
      final path = Path()..addPolygon([for (final p in pts) xy(p)], true);
      selected = {
        for (final s in strokes)
          if ((s['points'] as List).any((p) => path.contains(xy(p))))
            s['id'] as String,
      };
      if (selected.isNotEmpty) tool = '선택 이동';
    } else if (live != null) {
      strokes = [...strokes, live];
    }
    drag = null;
    active = null;
    live = null;
    save();
    setState(() {});
  }

  Offset get center =>
      fingers.values.reduce((a, b) => a + b) / fingers.length.toDouble();
  double get span => fingers.length < 2
      ? 1
      : (fingers.values.first - fingers.values.last).distance.clamp(
          1,
          double.infinity,
        );
  void rebase() {
    if (fingers.isEmpty) return;
    anchor = matrix.toScene(center);
    initialSpan = span;
    initialScale = matrix.value.getMaxScaleOnAxis();
  }

  @override
  void dispose() {
    matrix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (!widget.readonly)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              DropdownButton<String>(
                value: tool,
                items: [
                  for (final t in [
                    '볼펜',
                    '만년필',
                    '연필',
                    '샤프',
                    '형광펜',
                    '직선',
                    '사각형',
                    '타원',
                    '획 지우개',
                    '부분 지우개',
                    '올가미',
                    '선택 이동',
                  ])
                    DropdownMenuItem(value: t, child: Text(t)),
                ],
                onChanged: (v) => setState(() => tool = v!),
              ),
              for (final c in [0xff163d85, 0xff151c27, 0xffbe284b, 0xffe5ae16])
                IconButton(
                  tooltip: '색상 선택',
                  icon: Icon(
                    color == c ? Icons.check_circle : Icons.circle,
                    color: Color(c),
                  ),
                  onPressed: () => setState(() => color = c),
                ),
              SizedBox(
                width: 90,
                child: Slider(
                  value: width,
                  min: 1,
                  max: 8,
                  onChanged: (v) => setState(() => width = v),
                ),
              ),
              IconButton(
                tooltip: '실행 취소',
                icon: const Icon(Icons.undo),
                onPressed: undo.isEmpty
                    ? null
                    : () {
                        redo.add(List.of(strokes));
                        setState(() => strokes = undo.removeLast());
                        save();
                      },
              ),
              IconButton(
                tooltip: '다시 실행',
                icon: const Icon(Icons.redo),
                onPressed: redo.isEmpty
                    ? null
                    : () {
                        undo.add(List.of(strokes));
                        setState(() => strokes = redo.removeLast());
                        save();
                      },
              ),
              if (selected.isNotEmpty) ...[
                Text('선택 ${selected.length}획'),
                IconButton(
                  tooltip: '선택 복사',
                  onPressed: () => setState(
                    () => clipboard = strokes
                        .where((s) => selected.contains(s['id']))
                        .toList(),
                  ),
                  icon: const Icon(Icons.copy),
                ),
                IconButton(
                  tooltip: '선택 확대',
                  onPressed: () => transformOnce(scale: 1.15),
                  icon: const Icon(Icons.zoom_out_map),
                ),
                IconButton(
                  tooltip: '선택 축소',
                  onPressed: () => transformOnce(scale: 1 / 1.15),
                  icon: const Icon(Icons.zoom_in_map),
                ),
                IconButton(
                  tooltip: '선택 회전',
                  onPressed: () => transformOnce(angle: pi / 12),
                  icon: const Icon(Icons.rotate_right),
                ),
              ],
              if (clipboard.isNotEmpty)
                IconButton(
                  tooltip: '붙여넣기',
                  onPressed: () {
                    checkpoint();
                    final copies = [
                      for (final s in clipboard) {...s, 'id': uid()},
                    ];
                    selected = copies.map((s) => s['id'] as String).toSet();
                    strokes = [...strokes, ...copies];
                    transform(delta: const Offset(16, 16));
                    save();
                    setState(() {});
                  },
                  icon: const Icon(Icons.paste),
                ),
              FilterChip(
                label: const Text('손가락 필기'),
                selected: touch,
                onSelected: (v) => setState(() => touch = v),
              ),
            ],
          ),
        ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, b) {
            final height = widget.workbookPage ? 1160.0 : 820.0;
            final fit = widget.workbookPage
                ? min(b.maxWidth / 620, 1.2)
                : min(b.maxWidth / 620, b.maxHeight / 820);
            return ClipRect(
              child: Listener(
                onPointerDown: (e) {
                  if (active == null &&
                      !pen(e) &&
                      (!touch || widget.readonly)) {
                    fingers[e.pointer] = e.localPosition;
                    rebase();
                  }
                },
                onPointerMove: (e) {
                  if (!fingers.containsKey(e.pointer)) return;
                  fingers[e.pointer] = e.localPosition;
                  final scale = (initialScale * span / initialSpan).clamp(
                    .65,
                    6.0,
                  );
                  final shift = center - anchor! * scale;
                  matrix.value = Matrix4.identity()
                    ..translate(shift.dx, shift.dy)
                    ..scale(scale);
                },
                onPointerUp: (e) {
                  fingers.remove(e.pointer);
                  rebase();
                },
                onPointerCancel: (e) {
                  fingers.remove(e.pointer);
                  rebase();
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedBuilder(
                  animation: matrix,
                  builder: (context, child) => Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left:
                            matrix.value.getTranslation().x +
                            (b.maxWidth - 620 * fit) /
                                2 *
                                matrix.value.getMaxScaleOnAxis(),
                        top:
                            matrix.value.getTranslation().y +
                            (widget.workbookPage
                                    ? 0
                                    : (b.maxHeight - height * fit) / 2) *
                                matrix.value.getMaxScaleOnAxis(),
                        width: 620 * fit * matrix.value.getMaxScaleOnAxis(),
                        height: height * fit * matrix.value.getMaxScaleOnAxis(),
                        child: child!,
                      ),
                    ],
                  ),
                  child: SizedBox.expand(
                    child: FittedBox(
                      child: SizedBox(
                        width: 620,
                        height: height,
                        child: RepaintBoundary(
                          child: ColoredBox(
                            color: Colors.white,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  top: 16,
                                  bottom: 16,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxHeight: 788,
                                        ),
                                        child: Align(
                                          alignment: Alignment.topCenter,
                                          heightFactor: 1,
                                          child: widget.original,
                                        ),
                                      ),
                                      if (widget.workbookPage)
                                        const Padding(
                                          padding: EdgeInsets.only(
                                            top: 12,
                                            bottom: 6,
                                          ),
                                          child: Text(
                                            '풀이 필기',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Color(0xff64748b),
                                            ),
                                          ),
                                        ),
                                      if (widget.workbookPage)
                                        const Divider(
                                          height: 1,
                                          color: Color(0xffdce4ef),
                                        ),
                                    ],
                                  ),
                                ),
                                RepaintBoundary(
                                  child: CustomPaint(
                                    painter: StrokePainter(strokes),
                                  ),
                                ),
                                Listener(
                                  behavior: HitTestBehavior.opaque,
                                  onPointerDown: down,
                                  onPointerMove: move,
                                  onPointerUp: finish,
                                  onPointerCancel: finish,
                                  child: CustomPaint(
                                    painter: StrokePainter([
                                      if (live != null) live,
                                    ]),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class StrokePainter extends CustomPainter {
  final List strokes;
  StrokePainter(this.strokes);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final s in strokes) {
      final pts = s['points'] as List;
      if (pts.isEmpty) continue;
      Offset at(int i) => Offset(pts[i][0] + 0.0, pts[i][1] + 0.0);
      final marker = s['tool'] == '형광펜';
      final paint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..color = Color(s['color']).withAlpha(
          marker
              ? 75
              : s['tool'] == '연필'
              ? 155
              : 255,
        )
        ..strokeWidth = (s['width'] as num).toDouble() * (marker ? 5 : 1);
      final rect = Rect.fromPoints(at(0), at(pts.length - 1));
      if (s['tool'] == '타원') {
        canvas.drawOval(rect, paint);
        continue;
      }
      if (s['tool'] == '사각형') {
        canvas.drawRect(rect, paint);
        continue;
      }
      if (marker) {
        final path = Path()..moveTo(at(0).dx, at(0).dy);
        for (var i = 1; i < pts.length; i++) {
          path.lineTo(at(i).dx, at(i).dy);
        }
        canvas.drawPath(path, paint);
        continue;
      }
      if (pts.length == 1) {
        canvas.drawCircle(
          at(0),
          paint.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        continue;
      }
      for (var i = 1; i < pts.length; i++) {
        paint.strokeWidth = s['tool'] == '샤프'
            ? s['width'] * .55
            : s['width'] *
                  (.35 +
                      (pts[i][2] as num).clamp(0, 1) *
                          (s['tool'] == '만년필' ? 1.8 : .85));
        canvas.drawLine(at(i - 1), at(i), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StrokePainter old) => !identical(old.strokes, strokes);
}
