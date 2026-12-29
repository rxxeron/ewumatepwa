import 'package:ewumate/core/academics/academic_stats_providers.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/widgets/storage_image.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/data/sign_out.dart';
import '../../../core/repositories/profile_repository.dart';
import '../../../core/repositories/progress_repository.dart';
import '../../../core/models/profile.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/refresh_utils.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../../core/widgets/animations/skeleton_loader.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import 'feedback_sheet.dart';
import 'widgets/profile_sections.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/theme/theme_mode.dart';
import '../../../core/theme/ewu_tokens.dart';
import 'package:flutter/services.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/utils/formatters.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  /// 'new' or 'history' opens the feedback sheet on that tab (old /feedback links).
  final String? openFeedback;
  const ProfileScreen({super.key, this.openFeedback});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // No polling: this screen's data is local and updates when the sync engine pulls a change.

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.openFeedback != null) {
        showFeedbackSheet(context, openHistory: widget.openFeedback == 'history');
        return;
      }
      OnboardingOverlay.show(
        context: context,
        featureKey: OnboardingSteps.profileKey,
        steps: OnboardingSteps.profile,
      );
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceNavyBlue,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
        ),
        title: Text(
          'Sign Out',
          style: GoogleFonts.sora(color: context.ewuColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Are you sure you want to sign out from EWUmate?',
          style: GoogleFonts.inter(color: AppColors.secondaryText, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: GoogleFonts.sora(color: AppColors.secondaryText)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Sign Out', style: GoogleFonts.sora(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      if (await signOutSafely(context, ref) && mounted) {
        context.go('/login');
      }
    }
  }

  Future<void> _editField(
    String title,
    String currentValue,
    Future<void> Function(String) onSave, {
    String? Function(String?)? validator,
    TextInputFormatter? formatter,
    TextInputType? keyboardType,
  }) async {
    final controller = TextEditingController(text: currentValue);
    final formKey = GlobalKey<FormState>();
    final newValue = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceNavyBlue,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
        ),
        title: Text(
          'Edit $title',
          style: GoogleFonts.sora(color: context.ewuColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
          controller: controller,
          validator: validator,
          keyboardType: keyboardType,
          inputFormatters: [if (formatter != null) formatter],
          style: GoogleFonts.inter(color: context.ewuColors.textPrimary, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Enter new $title',
            hintStyle: GoogleFonts.inter(color: context.ewuColors.borderSubtle, fontSize: 13),
            filled: true,
            fillColor: AppColors.primaryNavy.withValues(alpha: 0.5),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.primaryCyan),
            ),
          ),
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: GoogleFonts.sora(color: AppColors.secondaryText)),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.of(context).pop(controller.text.trim());
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryCyan,
              foregroundColor: AppColors.primaryNavy,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Save', style: GoogleFonts.sora(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (newValue != null &&
        newValue.isNotEmpty &&
        newValue != currentValue &&
        mounted) {
      try {
        await onSave(newValue);
        if (mounted) {
          setState(() {});
          showAppSnackBar(context, '$title updated successfully!', kind: AppSnackKind.success);
        }
      } catch (e) {
        if (mounted) {
          showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
        }
      }
    }
  }

  void _pickAppearance() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in ThemeMode.values)
              ListTile(
                title: Text(mode.label, style: EwuText.body(sheet.ewuColors.textPrimary)),
                trailing: ref.read(themeModeProvider) == mode
                    ? Icon(Icons.check_rounded, color: sheet.ewuColors.accent)
                    : null,
                onTap: () {
                  Navigator.pop(sheet);
                  ref.read(themeModeProvider.notifier).set(mode);
                },
              ),
            const SizedBox(height: EwuSpace.xs),
          ],
        ),
      ),
    );
  }

  Future<void> _editPassword() async {
    final currentController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: AppColors.surfaceNavyBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
          ),
          title: Text(
            'Change Password',
            style: GoogleFonts.sora(color: context.ewuColors.textPrimary, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FutureBuilder<List<UserIdentity>>(
                    future: Supabase.instance.client.auth.getUserIdentities(),
                    builder: (context, snapshot) {
                      final hasPassword = snapshot.data?.any((id) => id.provider == 'email') ?? true;
                      
                      return Column(
                        children: [
                          if (hasPassword) ...[
                            TextFormField(
                              controller: currentController,
                              obscureText: obscureCurrent,
                              style: GoogleFonts.inter(color: context.ewuColors.textPrimary, fontSize: 13),
                              decoration: InputDecoration(
                                labelText: 'Current Password',
                                labelStyle: GoogleFonts.inter(color: AppColors.secondaryText, fontSize: 12),
                                filled: true,
                                fillColor: AppColors.primaryNavy.withValues(alpha: 0.5),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: AppColors.primaryCyan),
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    obscureCurrent ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                    color: AppColors.secondaryText,
                                    size: 18,
                                  ),
                                  onPressed: () =>
                                      setState(() => obscureCurrent = !obscureCurrent),
                                ),
                              ),
                              validator: (val) =>
                                  val == null || val.isEmpty ? 'Required' : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: newController,
                            obscureText: obscureNew,
                            style: GoogleFonts.inter(color: context.ewuColors.textPrimary, fontSize: 13),
                            decoration: InputDecoration(
                              labelText: hasPassword ? 'New Password' : 'Set Password',
                              labelStyle: GoogleFonts.inter(color: AppColors.secondaryText, fontSize: 12),
                              filled: true,
                              fillColor: AppColors.primaryNavy.withValues(alpha: 0.5),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: AppColors.primaryCyan),
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  obscureNew ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                  color: AppColors.secondaryText,
                                  size: 18,
                                ),
                                onPressed: () =>
                                    setState(() => obscureNew = !obscureNew),
                              ),
                            ),
                            validator: (val) =>
                                val == null || val.length < 6 ? 'Min 6 chars' : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: confirmController,
                            obscureText: obscureConfirm,
                            style: GoogleFonts.inter(color: context.ewuColors.textPrimary, fontSize: 13),
                            decoration: InputDecoration(
                              labelText: 'Confirm Password',
                              labelStyle: GoogleFonts.inter(color: AppColors.secondaryText, fontSize: 12),
                              filled: true,
                              fillColor: AppColors.primaryNavy.withValues(alpha: 0.5),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: AppColors.primaryCyan),
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  obscureConfirm ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                  color: AppColors.secondaryText,
                                  size: 18,
                                ),
                                onPressed: () =>
                                    setState(() => obscureConfirm = !obscureConfirm),
                              ),
                            ),
                            validator: (val) {
                              if (val == null || val.isEmpty) return 'Required';
                              if (val != newController.text) {
                                return 'Passwords do not match';
                              }
                              return null;
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: GoogleFonts.sora(color: AppColors.secondaryText)),
            ),
            FilledButton(
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final supabase = Supabase.instance.client;
                  final user = supabase.auth.currentUser;
                  
                  if (user?.email == null) return;

                  final identities = await supabase.auth.getUserIdentities();
                  final hasPassword = identities.any((id) => id.provider == 'email');

                  if (hasPassword) {
                    try {
                      await supabase.auth.signInWithPassword(
                        email: user!.email!,
                        password: currentController.text,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        showAppSnackBar(context, 'Current password incorrect.', kind: AppSnackKind.error);
                      }
                      return;
                    }
                  }

                  try {
                    await Supabase.instance.client.auth.updateUser(
                      UserAttributes(password: newController.text),
                    );
                    if (context.mounted) {
                      Navigator.of(context).pop();
                      showAppSnackBar(context, 'Password updated successfully!', kind: AppSnackKind.success);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
                    }
                  }
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryCyan,
                foregroundColor: AppColors.primaryNavy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Save', style: GoogleFonts.sora(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadProfileImage(Profile profile) async {
    try {
      final picker = ImagePicker();
      final xFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 60,
        maxWidth: 800,
      );
      
      if (xFile == null) return;

      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      if (mounted) {
        showAppSnackBar(context, 'Updating profile picture...', kind: AppSnackKind.info);
      }

      final photoRef = await StorageService().uploadProfileImage(xFile, user.id);
      if (photoRef == null) throw Exception('Could not upload the picture');

      await ref
          .read(profileRepositoryProvider)
          .updateProfile(profile.copyWith(photoUrl: photoRef));

      if (mounted) {
        showAppSnackBar(context, 'Profile picture updated!', kind: AppSnackKind.success);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[ProfileImage] Upload Error: $e');
      if (mounted) {
        String errorMsg = AuthErrorUtils.getFriendlyMessage(e);
        if (errorMsg.contains('403') || errorMsg.contains('Permission denied')) {
          errorMsg = 'Permission denied. Please contact admin to check Storage RLS.';
        }
        showAppSnackBar(context, errorMsg, kind: AppSnackKind.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final userId = user?.id;

    if (userId == null) {
      return FullGradientScaffold(
        body: Center(
          child: Text('User not found.', style: GoogleFonts.sora(color: context.ewuColors.textPrimary)),
        ),
      );
    }

    final profileStream = ref
        .watch(profileRepositoryProvider)
        .streamProfile(userId);
    final semesterSummariesAsync = ref.watch(allSemesterSummariesProvider);

    int coursesDone = 0;
    if (semesterSummariesAsync is AsyncData) {
      for (final summary in semesterSummariesAsync.value ?? []) {
        coursesDone += (summary.courses.length as int);
      }
    }

    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'My Profile', showBack: true),
      body: SafeArea(
        child: EwuRefresh(
          onRefresh: () async {
            RefreshUtils.refreshAcademicData(ref);
            await Future.delayed(const Duration(milliseconds: 500));
          },
          child: StreamBuilder<Profile?>(
            stream: profileStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return const ListViewSkeleton(itemCount: 6, itemHeight: 64);
              }

              final profile = snapshot.data;
              if (profile == null) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 120),
                    EwuEmptyState(
                      icon: Icons.person_off_outlined,
                      title: 'Profile not found',
                      subtitle: 'Pull down to try again once you are online.',
                    ),
                  ],
                );
              }

              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Avatar & Identity
                    _buildHeader(profile, user?.email),
                    const SizedBox(height: EwuSpace.lg),
                    ProfileStatsGrid(
                      profile: profile,
                      coursesDone: coursesDone,
                      totals: ref.watch(academicTotalsProvider).value,
                    ),

                    ProfileSection(title: 'Personal info', children: [
                      ProfileInfoTile(
                        label: 'Full name',
                        value: profile.fullName ?? 'Not set',
                        onTap: () => _editField(
                          'Full Name',
                          profile.fullName ?? '',
                          (val) => ref.read(profileRepositoryProvider).updateProfile(profile.copyWith(fullName: val)),
                        ),
                      ),
                      ProfileInfoTile(
                        label: 'Nickname',
                        value: profile.nickname ?? 'Not set',
                        onTap: () => _editField(
                          'Nickname',
                          profile.nickname ?? '',
                          (val) => ref.read(profileRepositoryProvider).updateProfile(profile.copyWith(nickname: val)),
                        ),
                      ),
                      ProfileInfoTile(
                        label: 'Student ID',
                        value: profile.studentId ?? 'Not set',
                        onTap: () => _editField(
                          'Student ID',
                          profile.studentId ?? '',
                          (val) => ref.read(profileRepositoryProvider).updateProfile(profile.copyWith(studentId: val)),
                          validator: studentIdError,
                          formatter: StudentIdFormatter(),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      ProfileInfoTile(
                        label: 'First semester',
                        value: (profile.admittedSemester ?? '').isEmpty
                            ? 'Not set'
                            : semesterLabel(profile.admittedSemester),
                      ),
                    ]),

                    ProfileSection(title: 'Preferences', children: [
                      ProfileActionTile(
                        icon: Icons.notifications_active_outlined,
                        title: 'Class reminders',
                        onTap: () => context.push('/notifications/settings'),
                      ),
                      ProfileActionTile(
                        icon: Icons.dark_mode_outlined,
                        title: 'Appearance',
                        subtitle: ref.watch(themeModeProvider).label,
                        onTap: _pickAppearance,
                      ),
                    ]),

                    ProfileSection(title: 'Help and feedback', children: [
                      ProfileActionTile(
                        icon: Icons.support_agent_rounded,
                        title: 'Report an issue or idea',
                        subtitle: 'Goes straight to the developer',
                        onTap: () => showFeedbackSheet(context),
                      ),
                      ProfileActionTile(
                        icon: Icons.forum_outlined,
                        title: 'My feedback and replies',
                        onTap: () => showFeedbackSheet(context, openHistory: true),
                      ),
                    ]),

                    ProfileSection(title: 'Security', children: [
                      ProfileActionTile(
                        icon: Icons.lock_outline_rounded,
                        title: 'Change password',
                        onTap: _editPassword,
                      ),
                    ]),
                    EwuPillButton(
                      label: 'Sign out',
                      height: 52,
                      variant: EwuButtonVariant.danger,
                      onPressed: _logout,
                    ),
                    const SizedBox(height: 36),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Profile profile, String? email) {
    final c = context.ewuColors;
    final program = profile.programName ?? '';
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Change your picture',
          child: GestureDetector(
            onTap: () => _uploadProfileImage(profile),
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                ClipOval(
                  child: Container(
                    width: 96,
                    height: 96,
                    color: c.accentTint,
                    child: StorageImage(
                      profile.photoUrl,
                      placeholder: const SizedBox.shrink(),
                      fallback: Center(child: Text(_initials(profile.fullName), style: EwuText.title(c.accent))),
                    ),
                  ),
                ),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  child: Icon(Icons.photo_camera_rounded, color: c.onAccent, size: 16),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: EwuSpace.sm),
        Text(profile.fullName ?? 'Not set', textAlign: TextAlign.center, style: EwuText.title(c.textPrimary)),
        const SizedBox(height: EwuSpace.xxs),
        if (program.isNotEmpty)
          Text(program, textAlign: TextAlign.center, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
        if (email != null) Text(email, style: EwuText.label(c.textMuted, weight: FontWeight.w400)),
      ],
    );
  }

  static String _initials(String? name) {
    final parts = (name ?? '').split(RegExp(r'\s+')).where((p) => p.isNotEmpty && !p.endsWith('.')).toList();
    if (parts.isEmpty) return '?';
    return (parts.length == 1 ? parts.first[0] : parts.first[0] + parts.last[0]).toUpperCase();
  }
}
