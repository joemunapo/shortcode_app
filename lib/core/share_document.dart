import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'app_scope.dart';
import 'theme/app_theme.dart';
import 'widgets/app_widgets.dart';

/// One line of an image that leaves the phone.
sealed class DocLine {
  const DocLine();

  /// Every word this line draws, for screen readers and tests.
  Iterable<String> get words;
}

class DocHeading extends DocLine {
  const DocHeading(this.title, this.aside, {this.isLarge = false});

  final String title;
  final String aside;
  final bool isLarge;

  @override
  Iterable<String> get words => [title, aside];
}

class DocAmount extends DocLine {
  const DocAmount(this.currency, this.amount);

  final String currency;
  final String amount;

  @override
  Iterable<String> get words => ['$currency $amount'];
}

class DocRule extends DocLine {
  const DocRule();

  @override
  Iterable<String> get words => const [];
}

class DocSection extends DocLine {
  const DocSection(this.title);

  final String title;

  @override
  Iterable<String> get words => [title];
}

class DocRow extends DocLine {
  const DocRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Iterable<String> get words => ['$label: $value'];
}

class DocText extends DocLine {
  const DocText(this.text);

  final String text;

  @override
  Iterable<String> get words => [text];
}

class DocBrand extends DocLine {
  const DocBrand([this.aside = '']);

  static const name = 'Shortcode';
  static const handle = 'joemunapo';

  final String aside;

  @override
  Iterable<String> get words => [
    name,
    'GitHub: $handle',
    if (aside.isNotEmpty) aside,
  ];
}

/// Everything an image shows. The preview and the PNG are drawn from the same
/// lines, so nothing can be in one and not in the other.
class ShareDocument {
  const ShareDocument(this.lines);

  static const width = 360.0;
  static const _scale = 3.0;

  final List<DocLine> lines;

  String get text => lines.expand((line) => line.words).join('\n');

  double get height => _paint(null);

  /// An opaque white PNG, always in light colours.
  Future<Uint8List> toPng() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_scale);
    final size = Size(width, height.ceilToDouble());
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    _paint(canvas);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * _scale).round(),
      (size.height * _scale).round(),
    );
    picture.dispose();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  /// Draws the lines, or only measures them when [canvas] is null.
  double _paint(Canvas? canvas) {
    const p = AppPalette.light;
    const margin = 24.0;
    const inner = width - margin * 2;
    var y = 26.0;

    TextPainter layout(
      String text, {
      double size = 13,
      FontWeight weight = FontWeight.w400,
      Color? color,
      double maxWidth = inner,
      double spacing = 0,
      TextAlign align = TextAlign.left,
    }) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color ?? p.ink,
          fontFamily: 'Roboto',
          fontSize: size,
          fontWeight: weight,
          letterSpacing: spacing,
          height: 1.35,
          fontFeatures: tabularFigures,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);

    void draw(TextPainter painter, double x, double top) {
      if (canvas != null) painter.paint(canvas, Offset(x, top));
    }

    void pair(TextPainter left, TextPainter right, {double gap = 10}) {
      draw(left, margin, y);
      draw(right, width - margin - right.width, y);
      y += (left.height > right.height ? left.height : right.height) + gap;
    }

    for (final line in lines) {
      switch (line) {
        case DocHeading():
          final aside = layout(
            line.aside,
            size: line.isLarge ? 12 : 13,
            weight: line.isLarge ? FontWeight.w700 : FontWeight.w400,
            color: p.muted,
            maxWidth: inner * 0.45,
            align: TextAlign.right,
          );
          pair(
            layout(
              line.title,
              size: line.isLarge ? 18 : 14,
              weight: FontWeight.w800,
              maxWidth: inner - aside.width - 12,
            ),
            aside,
            gap: 4,
          );
        case DocAmount():
          final code = layout(
            line.currency,
            size: 16,
            weight: FontWeight.w700,
            color: p.muted,
          );
          var size = 42.0;
          TextPainter amount() => layout(
            line.amount,
            size: size,
            weight: FontWeight.w800,
            maxWidth: double.infinity,
            spacing: -1,
          );
          var figure = amount();
          while (figure.width > inner - code.width - 8 && size > 16) {
            size -= 2;
            figure = amount();
          }
          draw(figure, margin + code.width + 8, y);
          draw(
            code,
            margin,
            y +
                figure.computeDistanceToActualBaseline(
                  TextBaseline.alphabetic,
                ) -
                code.computeDistanceToActualBaseline(TextBaseline.alphabetic),
          );
          y += figure.height + 10;
        case DocRule():
          y += 4;
          if (canvas != null) {
            final paint = Paint()
              ..color = p.fieldLine
              ..strokeWidth = 1;
            for (var x = margin; x < width - margin; x += 7) {
              canvas.drawLine(Offset(x, y), Offset(x + 4, y), paint);
            }
          }
          y += 13;
        case DocSection():
          final title = layout(
            line.title.toUpperCase(),
            size: 11,
            weight: FontWeight.w700,
            color: p.muted,
            spacing: 0.8,
          );
          draw(title, margin, y);
          y += title.height + 9;
        case DocRow():
          final value = layout(
            line.value,
            weight: FontWeight.w700,
            maxWidth: inner * 0.58,
            align: TextAlign.right,
          );
          pair(
            layout(
              line.label,
              color: p.muted,
              maxWidth: inner - value.width - 12,
            ),
            value,
          );
        case DocText():
          final text = layout(line.text, size: 12, color: p.muted);
          draw(text, margin, y);
          y += text.height + 8;
        case DocBrand():
          y += 4;
          final name = layout(
            DocBrand.name,
            weight: FontWeight.w700,
            maxWidth: inner - 34,
          );
          if (canvas != null) {
            canvas.drawRRect(
              RRect.fromLTRBR(
                margin,
                y,
                margin + 25,
                y + 25,
                const Radius.circular(7),
              ),
              Paint()..color = p.ink,
            );
            final mark = layout(
              '#',
              size: 16,
              weight: FontWeight.w800,
              color: AppPalette.lime,
            );
            draw(
              mark,
              margin + (25 - mark.width) / 2,
              y + (25 - mark.height) / 2,
            );
          }
          draw(name, margin + 34, y + (25 - name.height) / 2);
          final handle = layout(
            DocBrand.handle,
            size: 12,
            color: p.muted,
            weight: FontWeight.w500,
          );
          const github = FontAwesomeIcons.github;
          final icon = TextPainter(
            text: TextSpan(
              text: String.fromCharCode(github.codePoint),
              style: TextStyle(
                fontFamily: github.fontFamily,
                package: github.fontPackage,
                fontSize: 15,
                height: 1,
                color: p.ink,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final handleX = width - margin - handle.width;
          draw(icon, handleX - icon.width - 5, y + (25 - icon.height) / 2);
          draw(handle, handleX, y + (25 - handle.height) / 2);
          y += 25 + 8;
          if (line.aside.isNotEmpty) {
            final aside = layout(line.aside, size: 12, color: p.muted);
            draw(aside, margin, y);
            y += aside.height + 6;
          }
      }
    }
    return y + 12;
  }
}

/// The image exactly as it will be shared.
class ShareDocumentPreview extends StatelessWidget {
  const ShareDocumentPreview(this.document, {super.key});

  final ShareDocument document;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: document.text,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: context.palette.line),
          borderRadius: BorderRadius.circular(16),
        ),
        child: FittedBox(
          fit: BoxFit.fitWidth,
          child: CustomPaint(
            size: Size(ShareDocument.width, document.height),
            painter: _DocumentPainter(document),
          ),
        ),
      ),
    );
  }
}

class _DocumentPainter extends CustomPainter {
  _DocumentPainter(this.document);

  final ShareDocument document;

  @override
  void paint(Canvas canvas, Size size) => document._paint(canvas);

  @override
  bool shouldRepaint(_DocumentPainter old) => old.document != document;
}

/// Shares or saves [document]. The other app and the recipient are always
/// chosen in Android's own screens.
class ShareDocumentButtons extends StatefulWidget {
  const ShareDocumentButtons({
    required this.document,
    required this.name,
    required this.title,
    required this.shareLabel,
    this.onShared,
    super.key,
  });

  final ShareDocument document;

  /// File name, without any customer detail.
  final String name;
  final String title;
  final String shareLabel;
  final VoidCallback? onShared;

  @override
  State<ShareDocumentButtons> createState() => _ShareDocumentButtonsState();
}

class _ShareDocumentButtonsState extends State<ShareDocumentButtons> {
  bool _isBusy = false;

  Future<void> _run(Future<void> Function(Uint8List png) action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await action(await widget.document.toPng());
    } on Exception {
      if (mounted) showMessage(context, 'Couldn’t create the image.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = AppScope.read(context).phone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        ElevatedButton.icon(
          onPressed: _isBusy
              ? null
              : () => _run((png) async {
                  await phone.shareImage(
                    png,
                    name: widget.name,
                    title: widget.title,
                  );
                  widget.onShared?.call();
                }),
          icon: const Icon(Icons.ios_share_rounded, size: 21),
          label: Text(widget.shareLabel),
        ),
        OutlinedButton.icon(
          onPressed: _isBusy
              ? null
              : () => _run((png) async {
                  final saved = await phone.saveImage(png, name: widget.name);
                  if (saved && context.mounted) showMessage(context, 'Saved.');
                }),
          icon: const Icon(Icons.download_rounded, size: 20),
          label: const Text('Save image'),
        ),
      ],
    );
  }
}
