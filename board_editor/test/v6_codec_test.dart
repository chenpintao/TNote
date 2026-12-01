import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zy_board_editor/v6_codec.dart';

void main() {
  test('reads the native V6 snapshot and its stroke sources', () {
    final file = File('../reports/evidence/board/native-v6-recording.zip');
    final notebook = V6Notebook.decode(file.readAsBytesSync());
    expect(notebook.pageCount, 1);
    final page = notebook.page(0);
    expect(page.header.version, 6);
    expect(page.width, 640);
    expect(page.height, 480);
    expect(page.strokes.map((stroke) => stroke.points.length), [5, 4]);
  });

  test('rejects a legacy Sketch ZIP', () {
    final file = File('../reports/evidence/board/sketch-recording.zip');
    expect(() => V6Notebook.decode(file.readAsBytesSync()), throwsFormatException);
  });
}
