import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'cloud_note.dart';
import 'v6_codec.dart';

void main() => runApp(const MaterialApp(title: 'TNote', home: BoardEditor()));

class BoardEditor extends StatefulWidget {
  const BoardEditor({super.key});

  @override
  State<BoardEditor> createState() => _BoardEditorState();
}

class _BoardEditorState extends State<BoardEditor> {
  V6Page Function(int)? _readPage;
  int _pageCount = 0;
  V6Page? _page;
  int _index = 0;
  int _request = 0;
  String? _error;
  final _ink = <int, List<List<Offset>>>{};
  List<Offset>? _draft;
  int? _pointer;

  void _open() {
    final input = web.HTMLInputElement()..type = 'file';
    input.accept = '.zip,.mdb,application/zip';
    Future<void> loadSelection() async {
      final file = input.files?.item(0);
      if (file == null) return;
      final request = ++_request;
      try {
        if (file.size > 64 * 1024 * 1024) {
          throw const FormatException('文件超过 64 MiB');
        }
        final bytes = (await file.arrayBuffer().toDart).toDart.asUint8List();
        if (!mounted || request != _request) return;
        final name = file.name.toLowerCase();
        if (name == 'lock.mdb') {
          throw const FormatException('请选择 data.mdb，而不是 lock.mdb');
        }
        final (count, readPage) = name.endsWith('.mdb')
            ? switch (CloudNote.decode(bytes)) { final note => (note.pageCount, note.page) }
            : switch (V6Notebook.decode(bytes)) { final note => (note.pageCount, note.page) };
        if (count == 0) throw const FormatException('笔记没有页面');
        final page = readPage(0);
        setState(() {
          _readPage = readPage;
          _pageCount = count;
          _page = page;
          _index = 0;
          _ink.clear();
          _draft = null;
          _pointer = null;
          _error = null;
        });
      } catch (error) {
        if (mounted && request == _request) setState(() => _error = '$error');
      }
    }
    input.onchange = ((web.Event _) {
      loadSelection();
    }).toJS;
    input.click();
  }

  void _select(int index) {
    try {
      final page = _readPage!(index);
      setState(() {
        _page = page;
        _index = index;
        _error = null;
        _draft = null;
        _pointer = null;
      });
    } catch (error) {
      setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final ink = _ink[_index] ?? const <List<Offset>>[];
    return Scaffold(
      appBar: AppBar(title: const Text('TNote')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(onPressed: _open, child: const Text('打开 V6 ZIP / Cloud Note MDB')),
                if (_pageCount > 0)
                  DropdownButton<int>(
                    value: _index,
                    items: [
                      for (var i = 0; i < _pageCount; i++)
                        DropdownMenuItem(value: i, child: Text('第 ${i + 1} 页')),
                    ],
                    onChanged: (i) { if (i != null) _select(i); },
                  ),
                if (page != null)
                  OutlinedButton(
                    onPressed: ink.isEmpty ? null : () => setState(() => ink.removeLast()),
                    child: const Text('撤销临时笔迹'),
                  ),
              ],
            ),
          ),
          if (_error case final error?) Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (page != null && page.warnings.isNotEmpty) Text(page.warnings.join('；')),
          Expanded(
            child: page == null
                ? const Center(child: Text('选择 Blackboard V6 ZIP 或 Cloud Note data.mdb'))
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: page.width / page.height,
                        child: LayoutBuilder(builder: (_, bounds) {
                          final scale = bounds.maxWidth / page.width;
                          Offset point(PointerEvent event) => event.localPosition / scale;
                          return Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (event) {
                              if (_pointer != null || event.buttons != 1) return;
                              setState(() { _pointer = event.pointer; _draft = [point(event)]; });
                            },
                            onPointerMove: (event) {
                              if (_pointer == event.pointer) setState(() => _draft!.add(point(event)));
                            },
                            onPointerUp: (event) {
                              if (_pointer != event.pointer) return;
                              setState(() {
                                (_ink[_index] ??= []).add(_draft!..add(point(event)));
                                _pointer = null;
                                _draft = null;
                              });
                            },
                            onPointerCancel: (event) {
                              if (_pointer == event.pointer) setState(() { _pointer = null; _draft = null; });
                            },
                            child: CustomPaint(painter: _BoardPainter(page, ink, _draft, scale), child: const SizedBox.expand()),
                          );
                        }),
                      ),
                    ),
                  ),
          ),
          if (page != null) const Text('新笔迹仅保留在当前会话，不写回源文件。'),
        ],
      ),
    );
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.page, this.ink, this.draft, this.scale);

  final V6Page page;
  final List<List<Offset>> ink;
  final List<Offset>? draft;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(Color(page.background), BlendMode.srcOver);
    canvas.scale(scale);
    void draw(Iterable<Offset> points, int color, double width) {
      if (points.isEmpty || !width.isFinite || width <= 0) return;
      final paint = Paint()..color = Color(color)..strokeWidth = width
        ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      final first = points.first;
      if (points.every((point) => point == first)) {
        canvas.drawCircle(first, width / 2, paint);
        return;
      }
      final path = Path()..moveTo(first.dx, first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint..style = PaintingStyle.stroke);
    }

    for (final stroke in page.strokes) {
      draw(stroke.points.map((p) => Offset(p.x, p.y)), stroke.color, stroke.width);
    }
    for (final stroke in ink) {
      draw(stroke, 0xff2255aa, 4);
    }
    if (draft case final points?) draw(points, 0xff2255aa, 4);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) => true;
}
