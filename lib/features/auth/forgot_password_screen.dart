import 'package:flutter/material.dart';
import '../../core/theme/ewu_theme_extension.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets/primitives/ewu_form.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_utils.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  bool _codeSent = false;
  bool _passwordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _sendResetCode() async {
    if (!_formKey.currentState!.validate()) return;
    await _sendAgain();
  }

  /// Sends the code without checking the form: the code boxes are still empty.
  Future<void> _sendAgain() async {
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        _emailController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            "Recovery code sent! Check your student email.",
            style: GoogleFonts.sora(),
          ),
          backgroundColor: AppColors.primaryCyan.withValues(alpha: 0.8),
        ));
        setState(() => _codeSent = true);
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AuthErrorUtils.getFriendlyMessage(e), style: GoogleFonts.sora()),
          backgroundColor: AppColors.error,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AuthErrorUtils.getFriendlyMessage(e), style: GoogleFonts.sora()),
          backgroundColor: AppColors.error,
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _verifyAndResetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        email: _emailController.text.trim(),
        token: _otpController.text.trim(),
        type: OtpType.recovery,
      );

      if (response.session != null) {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(password: _passwordController.text),
        );
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Password reset successfully!", style: GoogleFonts.sora()),
            backgroundColor: AppColors.success,
          ));
          context.go('/dashboard'); 
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AuthErrorUtils.getFriendlyMessage(e), style: GoogleFonts.sora()),
          backgroundColor: AppColors.error,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AuthErrorUtils.getFriendlyMessage(e), style: GoogleFonts.sora()),
          backgroundColor: AppColors.error,
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final email = _emailController.text.trim();
    return Form(
      key: _formKey,
      child: EwuFormPage(
        title: 'Reset password',
        onBack: () {
          if (_codeSent) return setState(() => _codeSent = false);
          context.canPop() ? context.pop() : context.go('/login');
        },
        bottom: _codeSent
            ? [
                EwuPillButton(
                  label: 'Save new password',
                  height: 52,
                  isLoading: _loading,
                  onPressed: _loading ? null : _verifyAndResetPassword,
                ),
                EwuLinkLine(text: 'No email yet?', link: 'Send it again', onTap: _loading ? null : _sendAgain),
              ]
            : [
                EwuPillButton(
                  label: 'Send the code',
                  height: 52,
                  isLoading: _loading,
                  onPressed: _loading ? null : _sendResetCode,
                ),
                EwuLinkLine(text: 'Remember it?', link: 'Sign in', onTap: () => context.go('/login')),
              ],
        children: [
          Text(_codeSent ? 'Enter the code' : 'Forgot your password?', style: EwuText.display(c.textPrimary)),
          const SizedBox(height: EwuSpace.xs),
          Text(
            _codeSent ? 'We sent 6 digits to $email.' : 'We will email you a 6-digit code to set a new one.',
            style: EwuText.body(c.textSecondary),
          ),
          const SizedBox(height: EwuSpace.lg),
          if (!_codeSent)
            EwuField(
              key: const ValueKey('email'),
              label: 'Email',
              controller: _emailController,
              icon: Icons.mail_outline_rounded,
              hint: 'you@std.ewubd.edu',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email',
            )
          else ...[
            EwuCodeField(
              controller: _otpController,
              validator: (v) => (v ?? '').length < EwuCodeField.length ? 'Enter all 6 digits' : null,
            ),
            const SizedBox(height: EwuSpace.lg),
            EwuField(
              key: const ValueKey('password'),
              label: 'New password',
              controller: _passwordController,
              icon: Icons.lock_outline_rounded,
              hint: 'At least 6 characters',
              obscure: !_passwordVisible,
              autofillHints: const [AutofillHints.newPassword],
              suffix: EwuPasswordEye(
                visible: _passwordVisible,
                onTap: () => setState(() => _passwordVisible = !_passwordVisible),
              ),
              validator: (v) => (v ?? '').length < 6 ? 'Use at least 6 characters' : null,
            ),
          ],
        ],
      ),
    );
  }
}
