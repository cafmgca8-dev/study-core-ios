import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'editor.dart';
import 'store.dart';

class ExtractPage extends StatefulWidget {
  final Store db;
  final String path, name;
  const ExtractPage({
    super.key,
    required this.db,
    required this.path,
    required this.name,
  });
  @override
  State<ExtractPage> createState() => _ExtractPageState();
}

class _ExtractPageState extends State<ExtractPage> {
  int page = 0, count = 1;
  ui.Image? image;
  String error = '';
  Offset? start, end;
  bool loading = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
      start = end = null;
    });
    try {
      final data = await const MethodChannel('study_core/document')
          .invokeMapMethod<String, dynamic>('page', {
            'path': widget.path,
            'index': page,
          });
      final codec = await ui.instantiateImageCodec(data!['bytes']);
      final next = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        next.dispose();
        return;
      }
      image?.dispose();
      image = next;
      count = data['count'];
    } catch (e) {
      error = '$e';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  Rect? get region => start == null || end == null
      ? null
      : Rect.fromPoints(start!, end!).intersect(
          Rect.fromLTWH(
            0,
            0,
            image!.width.toDouble(),
            image!.height.toDouble(),
          ),
        );
  Future<void> crop() async {
    final rect = region!;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawImageRect(image!, rect, Offset.zero & rect.size, Paint());
    final pic = recorder.endRecording();
    final slice = await pic.toImage(rect.width.ceil(), rect.height.ceil());
    final png = await slice.toByteData(format: ui.ImageByteFormat.png);
    slice.dispose();
    pic.dispose();
    if (mounted)
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Editor(
            db: widget.db,
            image: png!.buffer.asUint8List(),
            source: '${widget.name} p.${page + 1}',
          ),
        ),
      );
  }

  @override
  Widget build(context) => Scaffold(
    appBar: AppBar(title: const Text('PDF 문제 영역 선택')),
    body: SafeArea(
      child: Column(
        children: [
          const Text('문제를 감싸도록 드래그한 다음 등록하세요.'),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error.isNotEmpty
                ? Center(child: Text(error))
                : LayoutBuilder(
                    builder: (context, b) {
                      final im = image!;
                      final s = min(
                        b.maxWidth / im.width,
                        b.maxHeight / im.height,
                      );
                      return Center(
                        child: GestureDetector(
                          onPanStart: (d) =>
                              setState(() => start = end = d.localPosition / s),
                          onPanUpdate: (d) =>
                              setState(() => end = d.localPosition / s),
                          child: SizedBox(
                            width: im.width * s,
                            height: im.height * s,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: RawImage(image: im, fit: BoxFit.fill),
                                ),
                                if (region != null && !region!.isEmpty)
                                  Positioned.fromRect(
                                    rect: Rect.fromLTRB(
                                      region!.left * s,
                                      region!.top * s,
                                      region!.right * s,
                                      region!.bottom * s,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Colors.blue.withAlpha(45),
                                        border: Border.all(color: Colors.blue),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                onPressed: loading || page == 0
                    ? null
                    : () {
                        page--;
                        load();
                      },
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${page + 1}/$count'),
              IconButton(
                onPressed: loading || page + 1 >= count
                    ? null
                    : () {
                        page++;
                        load();
                      },
                icon: const Icon(Icons.chevron_right),
              ),
              FilledButton(
                onPressed:
                    loading ||
                        region == null ||
                        region!.width < 8 ||
                        region!.height < 8
                    ? null
                    : crop,
                child: const Text('선택 영역 등록'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
