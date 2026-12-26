import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Phrases that .ai/rules/wording.md keeps out of the app.
const _banned = [
  'please',
  'successfully',
  'seamless',
  'effortless',
  'simply',
  'don’t worry',
  'you can now',
  'in order to',
  'make sure',
  'we’ll',
  'nothing was dialled',
  'nothing is dialled',
  'tap here',
  'oops',
  'note:',
  'transaction failed',
  'payment sent',
  'dialing',
  'canceled',
  'live balance',
];

/// Lines allowed to break a rule, with the reason.
const _allowed = {
  // The cashier's own note, on their report.
  r'Note: ${r.note}',
};

/// Strings a person can see: they have a space and start with a capital.
Iterable<(String, String)> _visibleText() sync* {
  final literal = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
  for (final file in files) {
    for (final line in file.readAsLinesSync()) {
      final code = line.trimLeft();
      if (code.startsWith('//') || code.startsWith('import ')) continue;
      if (code.contains('RegExp(')) continue;
      for (final match in literal.allMatches(line)) {
        final text = match[1]!;
        if (RegExp('^[A-Z].* ').hasMatch(text) && !_allowed.contains(text)) {
          yield (file.path, text);
        }
      }
    }
  }
}

void main() {
  final texts = _visibleText().toList();

  test('the check sees the app’s text', () {
    expect(texts.length, greaterThan(80));
    expect(texts.map((t) => t.$2), contains('Not an official EcoCash app.'));
  });

  test('no banned phrases, long dashes or exclamation marks', () {
    final problems = [
      for (final (path, text) in texts)
        for (final phrase in _banned)
          if (text.toLowerCase().contains(phrase)) '$path: "$text" ($phrase)',
      for (final (path, text) in texts)
        if (text.contains('—') || RegExp(r'!(?:\s|$)').hasMatch(text))
          '$path: "$text"',
    ];
    expect(problems, isEmpty);
  });

  test('no line is over 90 characters', () {
    expect([
      for (final (path, text) in texts)
        if (text.length > 90 && !text.contains('GitHub')) '$path: "$text"',
    ], isEmpty);
  });

  test('titles have at most five words and no full stop', () {
    final title = RegExp(
      r"(?:\btitle:|SectionTitle\(|ScreenTitle\()\s*(?:const )?(?:Text\()?'([^'$\n]+)'",
    );
    final problems = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final match in title.allMatches(file.readAsStringSync())) {
        final text = match[1]!;
        final isLead =
            text.startsWith('Don’t dial') || text.startsWith('This device');
        if (!isLead && (text.split(' ').length > 5 || text.endsWith('.'))) {
          problems.add('${file.path}: "$text"');
        }
      }
    }
    expect(problems, isEmpty);
  });
}
