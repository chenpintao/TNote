import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zy_board_editor/cloud_note.dart';

void main() {
  test('reads the pages and stroke samples in a local Cloud Note database', () {
    final input = File(
      '../reports/evidence/board/page_mdb/native-v6-two-pages.mdb',
    ).readAsBytesSync();
    final note = CloudNote.decode(input);
    expect(note.pageCount, 2);
    expect(note.page(0).strokes, isNotEmpty);
    expect(note.page(1).width, greaterThan(0));
  });
}
