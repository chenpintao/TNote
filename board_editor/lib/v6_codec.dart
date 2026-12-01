import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'generated/board/GraphSnapshot.pb.dart';
import 'generated/board/Header.pb.dart';
import 'generated/board/PageRouter.pb.dart';
import 'generated/board/Source.pb.dart';
import 'generated/board/enums/GraphEnum.pbenum.dart';
import 'generated/board/utils/Matrix.pb.dart';

typedef V6Point = ({double x, double y});
typedef V6Stroke = ({List<V6Point> points, int color, double width});

/// Reads the saved state of a Blackboard V6 notebook, not its replay timeline.
class V6Notebook {
  V6Notebook._(this._archive, this._pages);

  final Archive _archive;
  final List<({String dir, Header header})> _pages;

  int get pageCount => _pages.length;

  factory V6Notebook.decode(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final pages = <({String dir, Header header})>[];
    for (final file in archive.files) {
      if (!file.isFile || file.name.split('/').last != 'page_router.bin') {
        continue;
      }
      final base = file.name.substring(0, file.name.lastIndexOf('/') + 1);
      final router = PageRouter.fromBuffer(_read(archive, file.name));
      final entries = router.pageInfo.toList()
        ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));
      final root = archive.findFile('${base}header.bin')?.readBytes();
      final rootHeader = root == null ? null : Header.fromBuffer(root);
      for (final entry in entries) {
        if (entry.name.isEmpty || entry.name.contains(RegExp(r'[/\\]')) ||
            entry.name == '.' || entry.name == '..') {
          throw const FormatException('无效的 V6 页面目录');
        }
        final dir = '$base${entry.name}/';
        final local = archive.findFile('${dir}header.bin')?.readBytes();
        final localHeader = local == null ? null : Header.fromBuffer(local);
        final header = localHeader?.hasVersion() == true ? localHeader : rootHeader;
        if (header == null || header.version != 6 ||
            archive.findFile('${dir}snapshot.bin') == null) {
          continue;
        }
        pages.add((dir: dir, header: header));
      }
    }
    if (pages.isEmpty) throw const FormatException('ZIP 中没有 Blackboard V6 页面');
    return V6Notebook._(archive, pages);
  }

  V6Page page(int index) {
    final (dir: dir, header: header) = _pages[index];
    final snapshot = PageSnapshot.fromBuffer(_read(_archive, '${dir}snapshot.bin'));
    if (!snapshot.hasGraphSnapshot()) throw const FormatException('V6 快照缺少根图元');
    final root = snapshot.graphSnapshot;
    final camera = snapshot.hasCameraMatrix() ? snapshot.cameraMatrix : null;
    final strokes = <V6Stroke>[];
    final warnings = <String>{};
    final sources = <String, TouchSource>{};

    void visit(PageSnapshot_GraphSnapshot graph) {
      final kind = graph.graphEnum;
      if (kind == GraphEnum.STROKE_GRAPH || kind == GraphEnum.BEELINE_STROKE_GRAPH) {
        final path = dir + graph.sourceFileName;
        final bytes = sources.containsKey(path) ? null : _archive.findFile(path)?.readBytes();
        if (bytes != null) sources[path] = TouchSource.fromBuffer(bytes);
        final items = sources[path]?.touchInfo;
        if (items == null || graph.sourceId < 0 || graph.sourceId >= items.length) {
          warnings.add('部分笔迹缺少有效的数据源');
        } else {
          final item = items[graph.sourceId];
          final matrix = graph.hasMatrix() ? graph.matrix : null;
          final points = <V6Point>[];
          for (final event in item.touchEvent) {
            final point = _project(matrix, (x: event.x, y: event.y));
            final transformed = point == null ? null : _project(camera, point);
            if (transformed != null) points.add(transformed);
          }
          if (points.isNotEmpty) {
            strokes.add((points: List.unmodifiable(points), color: item.paint.color,
                width: item.paint.width));
          }
        }
      } else if (kind != GraphEnum.GROUP_GRAPH && kind != GraphEnum.BOUNDED_CONTAINER_GRAPH) {
        warnings.add('未预览图元：${kind.name}');
      }
      for (final child in graph.childGraph) {
        visit(child);
      }
    }

    for (final child in root.childGraph) {
      visit(child);
    }
    return V6Page(header, snapshot, List.unmodifiable(strokes), List.unmodifiable(warnings));
  }

  static Uint8List _read(Archive archive, String path) =>
      archive.findFile(path)?.readBytes() ?? (throw FormatException('缺少 $path'));
}

class V6Page {
  const V6Page(this.header, this.snapshot, this.strokes, this.warnings);

  final Header header;
  final PageSnapshot snapshot;
  final List<V6Stroke> strokes;
  final List<String> warnings;

  double get width => header.width > 0 ? header.width.toDouble() : 1200;
  double get height => header.height > 0 ? header.height.toDouble() : 900;
  int get background => header.hasLastBackgroundColor()
      ? header.lastBackgroundColor
      : snapshot.graphSnapshot.hasBackgroundColor()
          ? snapshot.graphSnapshot.backgroundColor
          : 0xffffffff;
}

V6Point? _project(Matrix? matrix, V6Point p) {
  if (matrix == null) return p.x.isFinite && p.y.isFinite ? p : null;
  final w = matrix.perSp0 * p.x + matrix.perSp1 * p.y + matrix.perSp2;
  if (!w.isFinite || w.abs() < 1e-10) return null;
  final x = (matrix.scaleX * p.x + matrix.skewX * p.y + matrix.transX) / w;
  final y = (matrix.skewY * p.x + matrix.scaleY * p.y + matrix.transY) / w;
  return x.isFinite && y.isFinite ? (x: x, y: y) : null;
}
