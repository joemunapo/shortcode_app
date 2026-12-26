import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';

void main() {
  setUpAll(Shots.loadFonts);

  testWidgets('tablet-portrait-dark', (tester) async {
    await Shots(
      tester,
      'tablet-portrait-dark',
    ).tour(size: const Size(768, 1024), brightness: Brightness.dark);
  });
}
