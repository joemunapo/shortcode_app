import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';

void main() {
  setUpAll(Shots.loadFonts);

  testWidgets('tablet-light', (tester) async {
    await Shots(
      tester,
      'tablet-light',
    ).tour(size: const Size(1280, 800), brightness: Brightness.light);
  });
}
