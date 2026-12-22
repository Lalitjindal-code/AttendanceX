import '../../../core/widgets/account_widgets.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

class AppLockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;

  const AppLockScreen({super.key, required this.onUnlocked});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _isAuthenticating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _authenticate();
  }

  Future<void> _authenticate() async {
    if (_isAuthenticating) return;

    setState(() {
      _isAuthenticating = true;
      _error = null;
    });

    try {
      final bool canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
      final bool canAuthenticate =
          canAuthenticateWithBiometrics || await _auth.isDeviceSupported();

      if (!mounted) return;
      if (!canAuthenticate) {
        _error = 'Set up a screen lock in device settings, then try again.';
        return;
      }

      final bool didAuthenticate = await _auth.authenticate(
        localizedReason: 'Please authenticate to unlock Attendify',
        persistAcrossBackgrounding: true,
        biometricOnly: false,
      );

      if (mounted && didAuthenticate) {
        widget.onUnlocked();
      } else {
        _error = 'Authentication cancelled. Try again.';
      }
    } catch (_) {
      _error =
          'Could not verify your identity. Check your device lock and try again.';
    } finally {
      if (mounted) {
        setState(() {
          _isAuthenticating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // PopScope prevents back button navigation to bypass the lock
    return PopScope(
        canPop: false,
        child: Scaffold(
            body: SafeArea(
                child: Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const AccountBanner(
                                      scene: CardScene.orbit,
                                      label: 'Attendify',
                                      title: 'App locked',
                                      detail:
                                          'Verify your identity to view your attendance.',
                                      leading: Icon(Icons.lock_outline_rounded,
                                          color: Colors.white)),
                                  const SizedBox(height: 24),
                                  if (_error != null)
                                    Semantics(
                                        liveRegion: true,
                                        child: Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 16),
                                            child: Text(_error!))),
                                  FilledButton.icon(
                                      icon: const Icon(Icons.fingerprint),
                                      onPressed: _isAuthenticating
                                          ? null
                                          : _authenticate,
                                      label: Text(
                                          _isAuthenticating
                                              ? 'Verifying…'
                                              : 'Unlock',
                                          style: const TextStyle(
                                              fontFamily: 'Inter')))
                                ])))))));
  }
}
