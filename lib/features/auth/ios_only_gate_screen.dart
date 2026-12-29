import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/ewu_theme_extension.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/widgets/ewu_campus.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';

/// The website is for iPhone and iPad; everyone else is sent to Google Play.
/// The router moves on by itself once access is granted.
class IosOnlyGateScreen extends StatelessWidget {
  const IosOnlyGateScreen({super.key});

  static final playStore = Uri.parse('https://play.google.com/store/apps/details?id=com.rxxeron.ewumate');

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(EwuSpace.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  const EwuCampus(width: 300),
                  const SizedBox(height: EwuSpace.lg),
                  Text('This website is for iPhone and iPad',
                      textAlign: TextAlign.center, style: EwuText.display(c.textPrimary)),
                  const SizedBox(height: EwuSpace.xs),
                  Text('On Android, get the EWUmate app. It adds class reminders and works offline.',
                      textAlign: TextAlign.center, style: EwuText.body(c.textSecondary)),
                  const SizedBox(height: EwuSpace.lg),
                  SizedBox(
                    width: double.infinity,
                    child: EwuPillButton(
                      label: 'Get it on Google Play',
                      icon: Icons.shop_outlined,
                      height: 52,
                      onPressed: () => launchUrl(playStore, mode: LaunchMode.externalApplication),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
