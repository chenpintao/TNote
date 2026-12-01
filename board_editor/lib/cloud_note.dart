import 'dart:typed_data';

import 'cloud_mdb.dart';
import 'generated/board/GraphSnapshot.pb.dart';
import 'generated/board/Header.pb.dart';
import 'v6_codec.dart';

/// Read-only preview of the stroke samples stored in a local Cloud Note MDB.
class CloudNote {
  CloudNote.decode(Uint8List bytes) : _store = CloudMdbStore.read(bytes);

  final CloudMdbStore _store;
  late final _pages = _store.rows['PageEntity']!.values.toList();
  late final _indexed = _indexChunks();

  int get pageCount => _pages.length;

  Map<int, List<MdbRow>> _indexChunks() {
    final chunks = <int, List<MdbRow>>{};
    for (final row in _store.rows['TouchRecordEntity']?.values ?? const <MdbRow>[]) {
      final id = row.long('recordId');
      if (id != 0) (chunks[id] ??= []).add(row);
    }
    return chunks;
  }

  V6Page page(int index) {
    final row = _pages[index];
    final info = _store.rows['HeaderEntity']?[row.long('headerEntityId')];
    final record = row.long('recordEntityId');
    final strokes = <V6Stroke>[];
    for (final chunk in _indexed[record] ?? const <MdbRow>[]) {
      for (final event in _store.children(chunk, 'TouchEventEntity')) {
        final points = <V6Point>[];
        for (final sample in _store.children(event, 'TouchInfoEntity')) {
          final x = sample.real('x'), y = sample.real('y');
          if (x.isFinite && y.isFinite) points.add((x: x, y: y));
        }
        if (points.isNotEmpty) {
          strokes.add((points: List.unmodifiable(points), color: event.int32('color'), width: event.real('width')));
        }
      }
    }
    return V6Page(
      Header(width: info?.int32('width'), height: info?.int32('height'),
          lastBackgroundColor: info?.int32('lastBackgroundColor')),
      PageSnapshot(),
      List.unmodifiable(strokes),
      const ['MDB 仅预览原始采样；未重建图元、变换或删除状态。'],
    );
  }
}
