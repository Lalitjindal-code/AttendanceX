import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'preferences_service.dart';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:attendify/core/providers/firebase_provider.dart';

final fcmServiceProvider = Provider<FCMService?>((ref) {
  if (kIsWeb || Platform.isWindows) {
    return null; // FCM is not supported on Windows, and we don't need it on web for this specific admin feature currently.
  }

  final isInit = ref.watch(firebaseInitProvider).valueOrNull != null;
  if (!isInit) return null;

  final service = FCMService(
    FirebaseAuth.instance,
    FirebaseFirestore.instance,
    FirebaseMessaging.instance,
  );
  ref.onDispose(service.dispose);
  return service;
});

final fcmTokenOrchestratorProvider = Provider<void>((ref) {
  final service = ref.watch(fcmServiceProvider);
  service?.startListening();
});

class FCMService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseMessaging _messaging;

  StreamSubscription<String>? _refresh;
  StreamSubscription<User?>? _authSub;
  bool _closed = false;
  FCMService(this._auth, this._firestore, this._messaging);
  String? _listeningUid;
  void startListening() {
    if (_closed || _authSub != null) return;
    // Late sign-in must register too, not only the user present at build.
    _authSub = _auth.authStateChanges().listen((user) {
      if (_closed || user == null || _listeningUid == user.uid) return;
      _listeningUid = user.uid;
      _setupFCM(user.uid);
    });
  }

  void dispose() {
    _closed = true;
    _refresh?.cancel();
    _refresh = null;
    _authSub?.cancel();
    _authSub = null;
  }

  Future<void> unlink() async {
    dispose();
    final prefs = PreferencesService.instance;
    final id = prefs.getStringNullable('push_device');
    if (id != null) {
      try {
        await _firestore
            .collection('fcm_devices')
            .doc(id)
            .delete()
            .timeout(const Duration(seconds: 4));
        await prefs.remove('push_device');
        await prefs.prefs.remove('push_unlink_pending_global');
      } catch (_) {
        // Retry on a later sign-in; stored un-namespaced so it survives
        // the per-account prefs namespace switch.
        await prefs.prefs.setString('push_unlink_pending_global', id);
        await prefs.remove('push_device');
        debugPrint('Device unlink pending');
      }
    }
    try {
      await _messaging.deleteToken().timeout(const Duration(seconds: 4));
    } catch (_) {
      debugPrint('FCM token removal unavailable');
    }
  }

  Future<void> _setupFCM(String uid) async {
    // Retry a previously failed unlink before registering this device.
    final pending = PreferencesService.instance.prefs.getString(
      'push_unlink_pending_global',
    );
    if (pending != null) {
      try {
        await _firestore
            .collection('fcm_devices')
            .doc(pending)
            .delete()
            .timeout(const Duration(seconds: 4));
        await PreferencesService.instance.prefs.remove(
          'push_unlink_pending_global',
        );
      } catch (_) {
        // Different account or still offline: rules may block deletion.
        // The stale doc's token was deleted at sign-out, so it cannot
        // receive pushes; leave the flag for the owner's next sign-in.
      }
    }
    try {
      // Request permission (Required for iOS)
      final NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        // Get the initial token
        final String? token = await _messaging.getToken();
        if (token != null) {
          await _saveTokenToFirestore(uid, token);
        }

        // Listen for token refreshes
        if (_closed) return;
        await _refresh?.cancel();
        _refresh = _messaging.onTokenRefresh.listen((newToken) {
          final currentUid = _auth.currentUser?.uid;
          if (currentUid != null) _saveTokenToFirestore(currentUid, newToken);
        });
      }
    } catch (e) {
      debugPrint('Error setting up FCM: $e');
    }
  }

  Future<void> _saveTokenToFirestore(String uid, String token) async {
    try {
      final prefs = PreferencesService.instance;
      final random = Random.secure();
      final id =
          prefs.getStringNullable('push_device') ??
          List.generate(
            24,
            (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join();
      await prefs.setString('push_device', id);
      if (_closed || _auth.currentUser?.uid != uid) return;
      // SEC2-02: register through the backend so the per-UID device cap
      // is enforced server-side. Direct Firestore writes are denied by
      // rules once deployed; the fallback below only covers the window
      // before the backend endpoint is live.
      final idToken = await _auth.currentUser?.getIdToken();
      var registered = false;
      if (idToken != null) {
        try {
          final response = await http
              .post(
                Uri.https('attendify-backend-one.vercel.app', '/api/devices'),
                headers: {
                  'Authorization': 'Bearer $idToken',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({'deviceId': id, 'token': token}),
              )
              .timeout(const Duration(seconds: 15));
          registered = response.statusCode == 200;
        } catch (_) {
          registered = false;
        }
      }
      if (!registered) {
        await _firestore.collection('fcm_devices').doc(id).set({
          'uid': uid,
          'token': token,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('Error saving FCM token: $e');
    }
  }
}
