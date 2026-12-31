import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/security/screens/app_lock_screen.dart';

class AppLockWrapper extends ConsumerStatefulWidget {
  final Widget child;

  const AppLockWrapper({super.key, required this.child});

  @override
  ConsumerState<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends ConsumerState<AppLockWrapper>
    with WidgetsBindingObserver {
  bool _isLocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isLocked = ref.read(settingsProvider).isAppLockEnabled;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    final isLockEnabled = ref.read(settingsProvider).isAppLockEnabled;
    if (!isLockEnabled) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Cover content before app-switcher snapshots / backgrounding.
      // Inactive is intentionally excluded: system prompts (biometric,
      // permission, picker) use it and must not relock in a loop.
      if (!_isLocked) setState(() => _isLocked = true);
    }
  }

  void _handleUnlock() {
    setState(() {
      _isLocked = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(settingsProvider.select((s) => s.isAppLockEnabled), (
      _,
      enabled,
    ) {
      // Clear stale locked state so re-enabling later does not lock the
      // already-foreground app without a background transition.
      if (!enabled && _isLocked) setState(() => _isLocked = false);
    });
    // Turning app lock off takes effect immediately.
    final lockEnabled = ref.watch(
      settingsProvider.select((s) => s.isAppLockEnabled),
    );
    final locked = _isLocked && lockEnabled;
    return Stack(
      children: [
        ExcludeFocus(
          excluding: locked,
          child: ExcludeSemantics(
            excluding: locked,
            child: IgnorePointer(ignoring: locked, child: widget.child),
          ),
        ),
        if (locked)
          Positioned.fill(child: AppLockScreen(onUnlocked: _handleUnlock)),
      ],
    );
  }
}
