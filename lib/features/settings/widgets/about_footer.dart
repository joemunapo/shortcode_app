import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../core/platform/native_phone_service.dart';
import '../../../core/theme/app_theme.dart';

class AboutFooter extends StatelessWidget {
  const AboutFooter({
    required this.phoneService,
    required this.onError,
    super.key,
  });

  final NativePhoneService phoneService;
  final ValueChanged<String> onError;

  static const playStoreUrl =
      'https://play.google.com/store/apps/details?id=shortcode.fintraqr.com';
  static const _githubUrl = 'https://github.com/joemunapo';
  static const _xUrl = 'https://x.com/joemunapo';
  static const shareText =
      'Shortcode for EcoCash agents\n$playStoreUrl\n\nGitHub · $_githubUrl';

  Future<void> _openUrl(String url) async {
    try {
      await phoneService.openUrl(url);
    } on PlatformException {
      onError('Couldn’t open the link.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.palette.muted;
    final linkStyle = IconButton.styleFrom(
      foregroundColor: context.palette.accent,
      minimumSize: const Size(48, 48),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Built by Joe Munapo',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: muted,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Custom apps, dashboards, websites, and automation.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 11, height: 1.25),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            children: [
              IconButton(
                tooltip: 'GitHub',
                icon: const FaIcon(FontAwesomeIcons.github, size: 18),
                style: linkStyle,
                onPressed: () => _openUrl(_githubUrl),
              ),
              IconButton(
                tooltip: 'X',
                icon: const FaIcon(FontAwesomeIcons.xTwitter, size: 18),
                style: linkStyle,
                onPressed: () => _openUrl(_xUrl),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
