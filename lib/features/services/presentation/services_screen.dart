import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/animations/ewu_staggered.dart';
import '../../../core/widgets/primitives/ewu_section_header.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../advising/advising_routes.dart';

class ServicesScreen extends ConsumerWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.servicesKey,
          steps: OnboardingSteps.services,
        );
      }
    });

    final facultyTools = [
      _ServiceItem(
        title: 'Advising Sniper',
        subtitle: 'Rank sections, register',
        icon: Icons.rocket_launch_rounded,
        route: AdvisingHub.tab(AdvisingHubTab.sniper),
      ),
      _ServiceItem(
        title: 'Faculty Directory',
        subtitle: 'Reviews and contacts',
        icon: Icons.people_alt_rounded,
        route: '/services/faculty-directory',
      ),
      _ServiceItem(
        title: 'Faculty Assignment',
        subtitle: 'Send who teaches',
        icon: Icons.assignment_ind_rounded,
        route: '/services/faculty-assignment',
      ),
      _ServiceItem(
        title: 'Faculty List',
        subtitle: 'Official routines',
        icon: Icons.description_rounded,
        route: '/services/faculty-list',
      ),
    ];

    final docsAndPortal = [
      _ServiceItem(
        title: 'Portal Sync',
        subtitle: 'Schedule and grades',
        icon: Icons.cloud_sync_rounded,
        route: AdvisingHub.tab(AdvisingHubTab.portal),
      ),
      _ServiceItem(
        title: 'Study Materials',
        subtitle: 'Past papers, notes',
        icon: Icons.folder_special_rounded,
        route: '/services/study-vault',
      ),
      _ServiceItem(
        title: 'Cover Page',
        subtitle: 'Make a PDF',
        icon: Icons.picture_as_pdf_rounded,
        route: '/services/cover-page',
      ),
    ];

    return FullGradientScaffold(
      appBar: const EWUmateAppBar(
        title: 'Services',
        showMenu: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(EwuSpace.md, EwuSpace.sm, EwuSpace.md, 108),
        physics: const AlwaysScrollableScrollPhysics(),
        child: EwuStaggeredColumn(
          children: [
            const EwuSectionHeader(title: 'Faculty & Routines'),
            _ServiceGrid(items: facultyTools),
            const SizedBox(height: EwuSpace.lg),
            const EwuSectionHeader(title: 'Documents & Portal'),
            _ServiceGrid(items: docsAndPortal),
          ],
        ),
      ),
    );
  }
}

class _ServiceGrid extends StatelessWidget {
  final List<_ServiceItem> items;

  const _ServiceGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;

    Widget box(_ServiceItem item) => EwuSurfaceCard(
          onTap: () => context.push(item.route),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(item.icon, size: 26, color: colors.accent),
                const SizedBox(height: EwuSpace.lg),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, style: EwuText.body(colors.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                    const SizedBox(height: 2),
                    Text(item.subtitle, style: EwuText.label(colors.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
              ],
            ),
          ),
        );

    return Column(
      children: [
        for (var i = 0; i < items.length; i += 2) ...[
          if (i > 0) const SizedBox(height: EwuSpace.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: box(items[i])),
                const SizedBox(width: EwuSpace.sm),
                Expanded(child: i + 1 < items.length ? box(items[i + 1]) : const SizedBox.shrink()),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ServiceItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;

  const _ServiceItem({required this.title, required this.subtitle, required this.icon, required this.route});
}
