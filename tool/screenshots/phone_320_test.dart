import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';

void main() {
  setUpAll(Shots.loadFonts);

  testWidgets('phone-320', (tester) async {
    await Shots(
      tester,
      'phone-320',
    ).tour(size: const Size(320, 640), brightness: Brightness.light);
  });
}
