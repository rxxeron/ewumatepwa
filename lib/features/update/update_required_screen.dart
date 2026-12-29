import 'package:flutter/material.dart';

import '../../core/services/app_update_service.dart';
import '../../core/theme/ewu_theme_extension.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/widgets/ewu_campus.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';

/// Shown instead of every other screen while this build is below the server's
/// minimum build. It cannot be dismissed; the only action is updating.
class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(EwuSpace.xl),
                    child: Column(
                      children: [
                        const EwuCampus(width: 300),
                        const SizedBox(height: EwuSpace.lg),
                        Text('Update EWUmate to continue',
                            textAlign: TextAlign.center, style: EwuText.display(c.textPrimary)),
                        const SizedBox(height: EwuSpace.xs),
                        Text('Your data is safe and will be here after the update.',
                            textAlign: TextAlign.center, style: EwuText.body(c.textSecondary)),
                      ],
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.lg),
                child: SizedBox(
                  width: double.infinity,
                  child: EwuPillButton(
                    label: 'Update on Google Play',
                    icon: Icons.shop_outlined,
                    height: 52,
                    onPressed: AppUpdateService.openStore,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
