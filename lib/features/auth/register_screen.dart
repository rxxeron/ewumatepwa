import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/theme/ewu_theme_extension.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/primitives/ewu_form.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/theme/app_colors.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/academic_data_repository.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/error_utils.dart';
import 'auth_providers.dart';
import '../onboarding/onboarding_routes.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _studentIdController = TextEditingController();

  bool _loading = false;
  bool _passwordVisible = false;

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _loading = true);
    final academicData = ref.read(academicDataRepositoryProvider);
    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        emailRedirectTo: 'ewumate://login-callback',
        data: {
          'displayName': _nicknameController.text.trim(),
          'fullName': _fullNameController.text.trim(),
          'full_name': _fullNameController.text.trim(),
          'nickname': _nicknameController.text.trim(),
          'studentId': _studentIdController.text.trim(),
        },
      );

      if (res.user == null) {
        throw const AuthException("Registration failed");
      }

      if (res.session == null) {
        // Email verification is required and pending
        if (mounted) {
          await _showOtpVerificationDialog(
            context,
            _emailController.text.trim(),
            res.user!.id,
          );
        }
      } else {
        // Verification was bypassed (e.g. email verified by provider like Google)
        await academicData.saveProfileFields({
          'full_name': _fullNameController.text.trim(),
          'nickname': _nicknameController.text.trim(),
          'student_id': _studentIdController.text.trim(),
          'onboarding_status': 'registered',
        }, label: 'Registration');

        if (mounted) {
          context.go(OnboardingRoutes.step(OnboardingStepId.program));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AuthErrorUtils.getFriendlyMessage(e)),
          backgroundColor: AppColors.error,
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _googleLogin() async {
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
      if (kIsWeb || !mounted) return; // Web: the browser is on its way to Google.
      ref.invalidate(profileProvider);
      if (mounted) {
        context.go('/');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AuthErrorUtils.getFriendlyMessage(e)),
          backgroundColor: AppColors.error,
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _showOtpVerificationDialog(
    BuildContext parentContext,
    String email,
    String uid,
  ) async {
    final academicData = ref.read(academicDataRepositoryProvider);
    final otpController = TextEditingController();
    final otpFormKey = GlobalKey<FormState>();
    bool isVerifying = false;
    bool isResending = false;

    await showDialog(
      context: parentContext,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceNavyBlue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: context.ewuColors.textPrimary.withValues(alpha: 0.1)),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryCyan.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.mark_email_unread_rounded,
                      color: AppColors.primaryCyan,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "Enter 6-Digit Code",
                      style: GoogleFonts.sora(
                        color: context.ewuColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ],
              ),
              content: Form(
                key: otpFormKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "We sent a 6-digit verification code to:\n$email",
                      style: GoogleFonts.inter(
                        color: AppColors.secondaryText,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    EwuCodeField(
                      controller: otpController,
                      validator: (v) => (v ?? '').length < EwuCodeField.length ? 'Enter all 6 digits' : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: isResending
                              ? null
                              : () async {
                                  setDialogState(() => isResending = true);
                                  try {
                                    await Supabase.instance.client.auth.resend(
                                      type: OtpType.signup,
                                      email: email,
                                    );
                                    if (dialogContext.mounted) {
                                      ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
                                        content: Text(
                                          "New 6-digit code sent to your email!",
                                          style: GoogleFonts.sora(),
                                        ),
                                        backgroundColor: AppColors.primaryCyan,
                                      ));
                                    }
                                  } catch (e) {
                                    if (dialogContext.mounted) {
                                      ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
                                        content: Text(
                                          AuthErrorUtils.getFriendlyMessage(e),
                                          style: GoogleFonts.sora(),
                                        ),
                                        backgroundColor: AppColors.error,
                                      ));
                                    }
                                  } finally {
                                    setDialogState(() => isResending = false);
                                  }
                                },
                          child: Text(
                            isResending ? "Sending..." : "Resend Code",
                            style: GoogleFonts.inter(
                              color: AppColors.primaryCyan,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(
                            "Change Email",
                            style: GoogleFonts.inter(
                              color: AppColors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: isVerifying
                        ? null
                        : () async {
                            if (!otpFormKey.currentState!.validate()) return;
                            setDialogState(() => isVerifying = true);
                            try {
                              final response = await Supabase.instance.client.auth.verifyOTP(
                                email: email,
                                token: otpController.text.trim(),
                                type: OtpType.signup,
                              );

                              if (response.user != null) {
                                await academicData.saveProfileFields({
                                  'full_name': _fullNameController.text.trim(),
                                  'nickname': _nicknameController.text.trim(),
                                  'student_id': _studentIdController.text.trim(),
                                  'onboarding_status': 'registered',
                                }, label: 'Registration');

                                if (dialogContext.mounted) {
                                  Navigator.pop(dialogContext);
                                }
                                if (parentContext.mounted) {
                                  ScaffoldMessenger.of(parentContext).showSnackBar(SnackBar(
                                    content: Text(
                                      "Email verified successfully! Welcome to EWUmate.",
                                      style: GoogleFonts.sora(),
                                    ),
                                    backgroundColor: AppColors.success,
                                  ));
                                  parentContext.go(OnboardingRoutes.step(OnboardingStepId.program));
                                }
                              }
                            } catch (e) {
                              if (dialogContext.mounted) {
                                ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
                                  content: Text(
                                    AuthErrorUtils.getFriendlyMessage(e),
                                    style: GoogleFonts.sora(),
                                  ),
                                  backgroundColor: AppColors.error,
                                ));
                              }
                            } finally {
                              if (dialogContext.mounted) setDialogState(() => isVerifying = false);
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryCyan,
                      foregroundColor: AppColors.primaryNavy,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: isVerifying
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryNavy,
                            ),
                          )
                        : Text(
                            "Verify & Continue",
                            style: GoogleFonts.sora(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _fullNameController.dispose();
    _nicknameController.dispose();
    _studentIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;
    final eye = EwuPasswordEye(
      visible: _passwordVisible,
      onTap: () => setState(() => _passwordVisible = !_passwordVisible),
    );
    return Form(
      key: _formKey,
      child: EwuFormPage(
        title: 'Create account',
        onBack: () => context.canPop() ? context.pop() : context.go('/login'),
        bottom: [
          EwuPillButton(label: 'Create account', height: 52, isLoading: _loading, onPressed: _loading ? null : _register),
          const SizedBox(height: EwuSpace.sm),
          EwuPillButton(
            label: 'Continue with Google',
            icon: Icons.login_rounded,
            height: 52,
            variant: EwuButtonVariant.secondary,
            onPressed: _loading ? null : _googleLogin,
          ),
          EwuLinkLine(text: 'Already registered?', link: 'Sign in', onTap: () => context.go('/login')),
        ],
        children: [
          EwuField(
            label: 'Full name',
            controller: _fullNameController,
            icon: Icons.person_outline_rounded,
            hint: 'As on your ID card',
            capitalization: TextCapitalization.words,
            action: TextInputAction.next,
            validator: required,
          ),
          EwuField(
            label: 'What should we call you?',
            controller: _nicknameController,
            icon: Icons.badge_outlined,
            hint: 'Your nickname',
            capitalization: TextCapitalization.words,
            action: TextInputAction.next,
            validator: required,
          ),
          EwuField(
            label: 'Student ID',
            controller: _studentIdController,
            icon: Icons.tag_rounded,
            hint: '2025-1-50-000',
            keyboardType: TextInputType.number,
            formatters: [StudentIdFormatter()],
            action: TextInputAction.next,
            validator: studentIdError,
          ),
          EwuField(
            label: 'Email',
            controller: _emailController,
            icon: Icons.mail_outline_rounded,
            hint: 'you@std.ewubd.edu',
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            action: TextInputAction.next,
            validator: (v) => (v ?? '').trim().endsWith('@std.ewubd.edu') ? null : 'Use your @std.ewubd.edu email',
          ),
          EwuField(
            label: 'Password',
            controller: _passwordController,
            icon: Icons.lock_outline_rounded,
            hint: 'At least 6 characters',
            obscure: !_passwordVisible,
            autofillHints: const [AutofillHints.newPassword],
            action: TextInputAction.next,
            suffix: eye,
            validator: (v) => (v ?? '').length < 6 ? 'Use at least 6 characters' : null,
          ),
          EwuField(
            label: 'Confirm password',
            controller: _confirmController,
            icon: Icons.lock_outline_rounded,
            hint: 'Type it again',
            obscure: !_passwordVisible,
            action: TextInputAction.done,
            suffix: eye,
            validator: (v) => v != _passwordController.text ? 'The passwords are different' : null,
          ),
        ],
      ),
    );
  }
}
