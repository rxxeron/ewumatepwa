import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/theme/ewu_theme_extension.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/widgets/primitives/ewu_form.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/theme/app_colors.dart';
import 'auth_providers.dart';
import '../../core/utils/error_utils.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/services/fcm_service.dart';
import '../../core/widgets/ewu_campus.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _passwordVisible = false;

  Future<void> _login() async {
    setState(() => _loading = true);
    // The router can close this screen as soon as sign-in succeeds.
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
        throw const AuthException("Please enter email and password");
      }
      await ref.read(authRepositoryProvider).signIn(
        _emailController.text.trim(),
        _passwordController.text,
      );
      container.invalidate(profileProvider);
      container.read(fcmServiceProvider).syncToken();
      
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

  Future<void> _googleLogin() async {
    setState(() => _loading = true);
    // The router can close this screen as soon as sign-in succeeds.
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
      if (kIsWeb) return; // The browser is on its way to Google.
      container.invalidate(profileProvider);
      container.read(fcmServiceProvider).syncToken();
      if (mounted) {
        context.go('/');
      }
    } catch (e) {
      if (mounted) {
        if (e.toString() == 'account-not-found') {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Account not found. Please sign up first."),
            backgroundColor: AppColors.warning,
          ));
          context.go('/register');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(AuthErrorUtils.getFriendlyMessage(e)),
            backgroundColor: AppColors.error,
          ));
        }
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return AutofillGroup(
      child: EwuFormPage(
        bottom: [
          EwuLinkLine(text: 'New here?', link: 'Create an account', onTap: () => context.push('/register')),
        ],
        children: [
          const Center(child: EwuCampus(width: 290, expandable: true)),
          const SizedBox(height: EwuSpace.sm),
          Text('Sign in to EWUmate', textAlign: TextAlign.center, style: EwuText.display(c.textPrimary)),
          const SizedBox(height: EwuSpace.lg),
          EwuField(
            label: 'Email',
            controller: _emailController,
            icon: Icons.mail_outline_rounded,
            hint: 'you@std.ewubd.edu',
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            action: TextInputAction.next,
          ),
          EwuField(
            label: 'Password',
            controller: _passwordController,
            icon: Icons.lock_outline_rounded,
            hint: 'Enter your password',
            obscure: !_passwordVisible,
            autofillHints: const [AutofillHints.password],
            action: TextInputAction.done,
            onSubmitted: (_) => _loading ? null : _login(),
            suffix: EwuPasswordEye(
              visible: _passwordVisible,
              onTap: () => setState(() => _passwordVisible = !_passwordVisible),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push('/forgot-password'),
              child: Text('Forgot password?', style: EwuText.body(c.accent, weight: FontWeight.w600).copyWith(fontSize: 14)),
            ),
          ),
          const SizedBox(height: EwuSpace.xs),
          EwuPillButton(label: 'Sign in', height: 52, isLoading: _loading, onPressed: _loading ? null : _login),
          const SizedBox(height: EwuSpace.sm),
          EwuPillButton(
            label: 'Continue with Google',
            icon: Icons.login_rounded,
            height: 52,
            variant: EwuButtonVariant.secondary,
            onPressed: _loading ? null : _googleLogin,
          ),
        ],
      ),
    );
  }
}
