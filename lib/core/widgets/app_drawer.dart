import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../features/academics/academics_screen.dart';
import 'storage_image.dart';
import '../theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../data/sign_out.dart';
import '../repositories/auth_repository.dart';
import '../repositories/profile_repository.dart';
import 'playstore_review_dialog.dart';
import '../../features/advising/advising_routes.dart';

class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final profileAsync = ref.watch(userProfileProvider);

    return Drawer(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        color: context.ewuColors.surface,
        child: SafeArea(
          child: Column(
            children: [
              // 1. User Profile Header Card
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: profileAsync.when(
                  data: (profile) {
                    final displayName = profile?.nickname ??
                        profile?.fullName ??
                        user?.userMetadata?['full_name']?.toString().split(' ').first ??
                        "Student";
                    final photoURL = profile?.photoUrl ??
                        user?.userMetadata?['avatar_url'] ??
                        user?.userMetadata?['photoURL'];

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          StorageAvatar(
                            source: photoURL?.toString(),
                            radius: 24,
                            backgroundColor: context.ewuColors.accentTint,
                            placeholder: Icon(Icons.person, color: context.ewuColors.accent, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  style: GoogleFonts.sora(
                                    color: context.ewuColors.textPrimary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  user?.email ?? "",
                                  style: GoogleFonts.inter(
                                    color: AppColors.secondaryText,
                                    fontSize: 12,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  loading: () => Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(color: AppColors.primaryCyan),
                    ),
                  ),
                  error: (e, _) => const SizedBox.shrink(),
                ),
              ),

              // 2. Navigation List
              // 2. Navigation List
              Expanded(
                child: Builder(
                  builder: (context) {
                    String currentPath = '';
                    try {
                      currentPath = GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
                    } catch (_) {}

                    return ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      children: [
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.dashboard_rounded,
                          title: "Dashboard",
                          route: '/dashboard',
                          currentPath: currentPath,
                          onTap: () => context.go('/dashboard'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.person_outline_rounded,
                          title: "Profile",
                          route: '/profile',
                          currentPath: currentPath,
                          onTap: () => context.push('/profile'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.notifications_outlined,
                          title: "Notifications",
                          route: '/notifications',
                          currentPath: currentPath,
                          onTap: () => context.push('/notifications'),
                        ),

                        const SizedBox(height: 12),
                        _buildSectionHeader("Academics"),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.search_rounded,
                          title: "Course Browser",
                          route: '/courses',
                          currentPath: currentPath,
                          onTap: () => context.push('/courses'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.event_note_rounded,
                          title: "Advising Sniper",
                          route: AdvisingHub.path,
                          currentPath: currentPath,
                          onTap: () => context.push(AdvisingHub.path),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.bar_chart_rounded,
                          title: "Degree Progress",
                          route: AcademicsRoutes.tab(AcademicsTab.degree),
                          currentPath: currentPath,
                          onTap: () => context.push(AcademicsRoutes.tab(AcademicsTab.degree)),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.insights_rounded,
                          title: "Results & Goals",
                          route: AcademicsRoutes.tab(AcademicsTab.results),
                          currentPath: currentPath,
                          onTap: () => context.push(AcademicsRoutes.tab(AcademicsTab.results)),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.edit_calendar_rounded,
                          title: "Manage Schedule",
                          route: '/schedule-manager',
                          currentPath: currentPath,
                          onTap: () => context.push('/schedule-manager'),
                        ),

                        const SizedBox(height: 12),
                        _buildSectionHeader("Services"),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.cloud_sync_rounded,
                          title: "Portal Sync",
                          currentPath: currentPath,
                          onTap: () => context.push(AdvisingHub.tab(AdvisingHubTab.portal)),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.apps_rounded,
                          title: "App Services",
                          route: '/services',
                          currentPath: currentPath,
                          onTap: () => context.push('/services'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.people_alt_outlined,
                          title: "Faculty Reviews",
                          route: '/services/faculty-directory',
                          currentPath: currentPath,
                          onTap: () => context.push('/services/faculty-directory'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.assignment_ind_outlined,
                          title: "Faculty Assignment",
                          route: '/services/faculty-assignment',
                          currentPath: currentPath,
                          onTap: () => context.push('/services/faculty-assignment'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.description_outlined,
                          title: "Faculty List",
                          route: '/services/faculty-list',
                          currentPath: currentPath,
                          onTap: () => context.push('/services/faculty-list'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.play_circle_outline_rounded,
                          title: "Help & Tutorials",
                          route: '/tutorials',
                          currentPath: currentPath,
                          onTap: () => context.push('/tutorials'),
                        ),
                        _buildDrawerItem(
                          context: context,
                          icon: Icons.feedback_outlined,
                          title: "Feedback & Support",
                          route: '/feedback',
                          currentPath: currentPath,
                          onTap: () => context.push('/feedback'),
                        ),
                        if (!kIsWeb) _buildDrawerItem(
                          context: context,
                          icon: Icons.star_rate_rounded,
                          title: "Rate on Google Play",
                          route: '',
                          currentPath: currentPath,
                          onTap: () {
                            Navigator.pop(context);
                            PlayStoreReviewDialog.openPlayStore(context);
                          },
                        ),

                        const SizedBox(height: 16),
                        Divider(color: context.ewuColors.textPrimary.withValues(alpha: 0.08)),
                        const SizedBox(height: 8),

                        // Logout Action
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                          // Material (not a coloured DecoratedBox) so the ListTile's
                          // ink splash is visible and Flutter's assertion doesn't fire.
                          color: context.ewuColors.errorTint,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            leading: Icon(Icons.logout_rounded, color: context.ewuColors.error, size: 20),
                            title: Text(
                              "Logout",
                              style: GoogleFonts.inter(
                                color: context.ewuColors.error,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            onTap: () async {
                              if (await signOutSafely(context, ref) && context.mounted) {
                                context.go('/login');
                              }
                            },
                          ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // 3. App Version Footer
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'EWUmate 1.3 · Built for EWU students',
                  style: GoogleFonts.inter(
                    color: context.ewuColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.mutedText,
        ),
      ),
    );
  }

  Widget _buildDrawerItem({
    required BuildContext context,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    String? route,
    String? currentPath,
    String? badge,
  }) {
    final bool isActive = route != null &&
        currentPath != null &&
        currentPath.isNotEmpty &&
        (currentPath == route || (route != '/dashboard' && currentPath.startsWith(route)));

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: isActive
            ? context.ewuColors.accentTint
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          hoverColor: AppColors.surfaceNavyBlue,
          splashColor: AppColors.primaryCyan.withValues(alpha: 0.12),
          onTap: () {
            if (context.mounted) {
              Navigator.pop(context);
            }
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.primaryCyan.withValues(alpha: 0.20)
                        : AppColors.primaryCyan.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isActive
                          ? AppColors.primaryCyan.withValues(alpha: 0.40)
                          : AppColors.primaryCyan.withValues(alpha: 0.14),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    icon,
                    color: AppColors.primaryCyan,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.inter(
                      color: isActive ? context.ewuColors.textPrimary : context.ewuColors.textPrimary.withValues(alpha: 0.88),
                      fontSize: 13,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (badge != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryCyan.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge,
                      style: GoogleFonts.inter(
                        color: AppColors.primaryCyan,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Icon(
                  Icons.chevron_right_rounded,
                  color: isActive
                      ? AppColors.primaryCyan
                      : context.ewuColors.textPrimary.withValues(alpha: 0.18),
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

