import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/ads/app_open_ad_manager.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/account_widgets.dart';
import '../../../navigation/app_routes.dart';
import '../providers/auth_provider.dart';

final localLoginDemoProvider =
    Provider<bool>((ref) => !kIsWeb && Platform.isWindows);

enum _Action { email, google, reset }

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final emailKey = GlobalKey<FormFieldState<String>>();
  final passwordKey = GlobalKey<FormFieldState<String>>();
  _Action? busy;
  String? error;
  bool visible = false;
  bool get demo => ref.read(localLoginDemoProvider);

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(_Action action) async {
    if (busy != null) return;
    if (action != _Action.google && !emailKey.currentState!.validate()) return;
    if (action == _Action.email && !passwordKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final address = email.text.trim();
    if (action == _Action.reset) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  title: appDialogTitle(c,
                      icon: Icons.lock_reset_rounded, title: 'Reset password?'),
                  content: Text('Send a password reset link to $address?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Send link'))
                  ]));
      if (!mounted || confirmed != true || busy != null) return;
    }
    setState(() {
      busy = action;
      error = null;
      visible = false;
    });
    final wasPaused = AppOpenAdManager.instance.isPaused;
    AppOpenAdManager.instance.isPaused = true;
    try {
      if (action == _Action.reset) {
        try {
          await ref
              .read(firebaseAuthProvider)
              .sendPasswordResetEmail(email: address);
        } on FirebaseAuthException catch (e) {
          if (e.code != 'user-not-found') rethrow;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'If this email has an account, check your inbox for a reset link.')));
        }
      } else if (action == _Action.google) {
        await ref.read(authProvider).signInWithGoogle();
      } else {
        await ref
            .read(authProvider)
            .signInWithEmailPassword(address, password.text);
        if (mounted && !demo) {
          TextInput.finishAutofillContext();
        }
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => error = switch (e.code) {
              'network-request-failed' =>
                'Check your connection and try again.',
              'too-many-requests' =>
                'Too many attempts. Please try again later.',
              'invalid-credential' ||
              'user-not-found' ||
              'wrong-password' when action == _Action.email =>
                'Check your email and password.',
              _ => action == _Action.reset
                  ? 'Could not send a reset email. Try again.'
                  : 'Sign-in failed. Please try again.'
            });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not connect. Please try again.');
      }
    } finally {
      AppOpenAdManager.instance.isPaused = wasPaused;
      if (mounted) {
        setState(() => busy = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (demo && !kDebugMode) {
      return const Scaffold(
          body:
              Center(child: Text('Sign-in is available on Android and iOS.')));
    }
    final t = Theme.of(context);
    final ready = busy == null;
    const spinner = SizedBox.square(
        dimension: 20, child: CircularProgressIndicator(strokeWidth: 2));
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: AutofillGroup(
                            onDisposeAction: AutofillContextAction.cancel,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AccountBanner(
                                      label: 'Attendify',
                                      leading: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: Image.asset(
                                              'assets/images/app_logo.png',
                                              width: 48,
                                              height: 48,
                                              cacheWidth: 144)),
                                      title: 'Welcome back',
                                      detail: demo
                                          ? 'Windows demo · Use sample credentials only.'
                                          : 'Sign in to check your classes and attendance.'),
                                  const SizedBox(height: 26),
                                  TextFormField(
                                      key: emailKey,
                                      controller: email,
                                      enabled: ready,
                                      keyboardType: TextInputType.emailAddress,
                                      autofillHints: demo
                                          ? null
                                          : const [
                                              AutofillHints.username,
                                              AutofillHints.email
                                            ],
                                      textInputAction: TextInputAction.next,
                                      autocorrect: false,
                                      decoration: const InputDecoration(
                                          labelText: 'Email',
                                          prefixIcon: Icon(
                                              Icons.alternate_email_rounded)),
                                      validator: (v) =>
                                          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                                  .hasMatch(v?.trim() ?? '')
                                              ? null
                                              : 'Enter a valid email address.'),
                                  const SizedBox(height: 16),
                                  TextFormField(
                                      key: passwordKey,
                                      controller: password,
                                      enabled: ready,
                                      obscureText: !visible,
                                      autocorrect: false,
                                      enableSuggestions: false,
                                      autofillHints: demo
                                          ? null
                                          : const [AutofillHints.password],
                                      onFieldSubmitted: (_) =>
                                          run(_Action.email),
                                      decoration: InputDecoration(
                                          labelText: 'Password',
                                          prefixIcon:
                                              const Icon(Icons.lock_outline),
                                          suffixIcon: IconButton(
                                              tooltip: visible
                                                  ? 'Hide password'
                                                  : 'Show password',
                                              onPressed: ready
                                                  ? () => setState(
                                                      () => visible = !visible)
                                                  : null,
                                              icon: Icon(visible
                                                  ? Icons
                                                      .visibility_off_outlined
                                                  : Icons
                                                      .visibility_outlined))),
                                      validator: (v) => v == null || v.isEmpty
                                          ? 'Enter your password.'
                                          : null),
                                  if (!demo)
                                    Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                            onPressed: ready
                                                ? () => run(_Action.reset)
                                                : null,
                                            child: Text(
                                                busy == _Action.reset
                                                    ? 'Sending…'
                                                    : 'Forgot password?',
                                                style: t.textTheme.labelLarge
                                                    ?.copyWith(
                                                        color: t.colorScheme
                                                            .primary))))
                                  else
                                    const SizedBox(height: 18),
                                  if (error != null)
                                    Semantics(
                                        liveRegion: true,
                                        child: Container(
                                            margin: const EdgeInsets.only(
                                                bottom: 12),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                                color: t
                                                    .colorScheme.errorContainer,
                                                borderRadius:
                                                    BorderRadius.circular(12)),
                                            child: Row(children: [
                                              Icon(Icons.error_outline_rounded,
                                                  size: 18,
                                                  color: t.colorScheme
                                                      .onErrorContainer),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                  child: Text(error!,
                                                      style: t
                                                          .textTheme.bodySmall
                                                          ?.copyWith(
                                                              color: t
                                                                  .colorScheme
                                                                  .onErrorContainer,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600)))
                                            ]))),
                                  FilledButton(
                                      style: FilledButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(48)),
                                      onPressed: ready
                                          ? () => run(_Action.email)
                                          : null,
                                      child: busy == _Action.email
                                          ? spinner
                                          : const Text('Sign in')),
                                  const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 20),
                                      child: Row(children: [
                                        Expanded(child: Divider()),
                                        Text('   or   '),
                                        Expanded(child: Divider())
                                      ])),
                                  OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(48)),
                                      onPressed: ready
                                          ? () => run(_Action.google)
                                          : null,
                                      icon: busy == _Action.google
                                          ? spinner
                                          : Image.asset(
                                              'assets/icons/google_logo.png',
                                              width: 20,
                                              height: 20),
                                      label:
                                          const Text('Continue with Google')),
                                  const SizedBox(height: 12),
                                  TextButton(
                                      onPressed: ready
                                          ? () => context.push(AppRoutes.signup)
                                          : null,
                                      child: const Text('Create an account'))
                                ])))))));
  }
}
