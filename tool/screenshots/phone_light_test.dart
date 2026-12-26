import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';

void main() {
  setUpAll(Shots.loadFonts);

  testWidgets('phone-light', (tester) async {
    await Shots(
      tester,
      'phone-light',
    ).tour(size: const Size(390, 844), brightness: Brightness.light);
  });
}
