import '../../../core/widgets/account_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'login_screen.dart';
import 'package:attendify/features/auth/providers/auth_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _visible = false, _google = false;
  final _form = GlobalKey<FormState>();
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _signup() async {
    if (_isLoading) return;
    if (!_form.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (password != confirmPassword) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Passwords do not match.';
      });
      return;
    }

    setState(() {
      _google = false;
      _isLoading = true;
      _visible = false;
      _errorMessage = null;
    });

    try {
      await ref.read(authProvider).signUpWithEmailPassword(email, password);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = switch (e.code) {
          'weak-password' => 'Choose a stronger password.',
          'email-already-in-use' => 'Try signing in with this email instead.',
          'network-request-failed' => 'Check your internet connection.',
          _ => 'Could not create your account. Please try again.'
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'An unexpected error occurred.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;
    setState(() {
      _google = true;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authProvider).signInWithGoogle();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.code == 'network-request-failed'
            ? 'Check your connection.'
            : 'Could not sign up with Google.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'An unexpected error occurred.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = ref.watch(localLoginDemoProvider);
    final theme = Theme.of(context);
    return Scaffold(
        appBar: AppBar(title: const Text('Sign up')),
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: AutofillGroup(
                            child: Form(
                                key: _form,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      AccountBanner(
                                          scene: CardScene.campus,
                                          label: 'Attendify',
                                          title: 'Create your account',
                                          detail: demo
                                              ? 'Windows demo · Use sample credentials only.'
                                              : 'Use an email you can access to recover your account.',
                                          leading: const Icon(
                                              Icons.person_add_alt_1_rounded,
                                              color: Colors.white)),
                                      const SizedBox(height: 24),
                                      TextFormField(
                                          controller: _emailController,
                                          enabled: !_isLoading,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          textInputAction: TextInputAction.next,
                                          autocorrect: false,
                                          autofillHints: demo
                                              ? null
                                              : const [AutofillHints.email],
                                          decoration: const InputDecoration(
                                              labelText: 'Email',
                                              prefixIcon: Icon(Icons
                                                  .alternate_email_rounded)),
                                          validator: (s) => RegExp(
                                                      r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                                  .hasMatch(s!.trim())
                                              ? null
                                              : 'Enter a valid email address.'),
                                      for (final confirm in [false, true]) ...[
                                        const SizedBox(height: 16),
                                        TextFormField(
                                            controller: confirm
                                                ? _confirmPasswordController
                                                : _passwordController,
                                            enabled: !_isLoading,
                                            autofillHints: demo
                                                ? null
                                                : const [
                                                    AutofillHints.newPassword
                                                  ],
                                            obscureText: !_visible,
                                            autocorrect: false,
                                            enableSuggestions: false,
                                            textInputAction: confirm
                                                ? TextInputAction.done
                                                : TextInputAction.next,
                                            onFieldSubmitted: confirm
                                                ? (_) => _signup()
                                                : null,
                                            decoration: InputDecoration(
                                                labelText: confirm
                                                    ? 'Confirm password'
                                                    : 'Password',
                                                prefixIcon: const Icon(
                                                    Icons.lock_outline),
                                                suffixIcon: confirm
                                                    ? null
                                                    : IconButton(
                                                        tooltip: _visible
                                                            ? 'Hide passwords'
                                                            : 'Show passwords',
                                                        icon: Icon(_visible
                                                            ? Icons
                                                                .visibility_off_outlined
                                                            : Icons
                                                                .visibility_outlined),
                                                        onPressed: () =>
                                                            setState(() =>
                                                                _visible =
                                                                    !_visible))),
                                            validator: (s) => s!.isEmpty
                                                ? 'Enter your password.'
                                                : confirm &&
                                                        s !=
                                                            _passwordController
                                                                .text
                                                    ? 'Passwords do not match.'
                                                    : null)
                                      ],
                                      if (_errorMessage != null)
                                        Semantics(
                                            liveRegion: true,
                                            child: Container(
                                                margin: const EdgeInsets.only(
                                                    top: 14),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 12,
                                                        vertical: 10),
                                                decoration: BoxDecoration(
                                                    color: theme.colorScheme
                                                        .errorContainer,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12)),
                                                child: Row(children: [
                                                  Icon(
                                                      Icons
                                                          .error_outline_rounded,
                                                      size: 18,
                                                      color: theme.colorScheme
                                                          .onErrorContainer),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                      child: Text(_errorMessage!,
                                                          style: theme.textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                                  color: theme
                                                                      .colorScheme
                                                                      .onErrorContainer,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600)))
                                                ]))),
                                      const SizedBox(height: 24),
                                      FilledButton(
                                          style: FilledButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(48)),
                                          onPressed:
                                              _isLoading ? null : _signup,
                                          child: Text(_isLoading && !_google
                                              ? 'Creating account…'
                                              : 'Create account')),
                                      const SizedBox(height: 12),
                                      OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(48)),
                                          onPressed: _isLoading
                                              ? null
                                              : _signInWithGoogle,
                                          icon: Image.asset(
                                              'assets/icons/google_logo.png',
                                              width: 20,
                                              height: 20),
                                          label: Text(_isLoading && _google
                                              ? 'Connecting…'
                                              : 'Sign up with Google')),
                                      TextButton(
                                          onPressed: _isLoading
                                              ? null
                                              : () => context.go('/login'),
                                          child: const Text(
                                              'Already registered? Sign in'))
                                    ]))))))));
  }
}
