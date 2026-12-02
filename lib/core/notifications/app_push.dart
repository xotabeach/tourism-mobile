import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:tourism_mobile/core/notifications/push_permission.dart';
import 'package:tourism_mobile/firebase_options.dart';

/// FCM bootstrap. Safe no-op until [DefaultFirebaseOptions.configured] is true
/// (after `flutterfire configure` + platform config files).
abstract final class AppPush {
  static const MethodChannel _settingsChannel = MethodChannel(
    'com.crimeatravel.tourism_mobile/settings',
  );

  static bool get isConfigured => DefaultFirebaseOptions.configured;

  /// True after [bootstrap] completed on a configured mobile platform.
  static bool get isReady => isConfigured && _started;

  static bool _started = false;
  static void Function(RemoteMessage message)? onOpened;
  static void Function(RemoteMessage message)? onForeground;

  static Future<void> bootstrap({
    void Function(RemoteMessage message)? onMessageOpened,
  }) async {
    if (_started || !isConfigured || kIsWeb) {
      return;
    }
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    _started = true;
    onOpened = onMessageOpened;

    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Respect product toggle / OS permission; do not auto-spam the prompt.
    await FirebaseMessaging.instance.setAutoInitEnabled(false);

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      onOpened?.call(message);
    });
    FirebaseMessaging.onMessage.listen((message) {
      onForeground?.call(message);
    });

    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      onOpened?.call(initial);
    }
  }

  /// Current OS authorization, or `null` if Firebase is not ready / unavailable.
  static Future<AuthorizationStatus?> authorizationStatus() async {
    if (!isReady || kIsWeb) {
      return null;
    }
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      return settings.authorizationStatus;
    } on Object {
      return null;
    }
  }

  /// Ask OS permission (iOS / Android 13+) and return the FCM token when ready.
  static Future<String?> enableAndGetToken() async {
    if (!isReady) {
      return null;
    }
    try {
      await FirebaseMessaging.instance.setAutoInitEnabled(true);

      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      if (!isOsPushAuthorized(settings.authorizationStatus)) {
        return null;
      }

      if (Platform.isIOS) {
        // APNs token must exist before getToken on Apple platforms.
        for (var i = 0; i < 10; i++) {
          final apns = await FirebaseMessaging.instance.getAPNSToken();
          if (apns != null) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }

      return FirebaseMessaging.instance.getToken();
    } on Object {
      return null;
    }
  }

  /// Opens the OS screen where the user can allow notifications for this app.
  static Future<void> openSystemNotificationSettings() async {
    if (kIsWeb) {
      return;
    }
    try {
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
    } on Object {
      // Missing platform handler (tests) — ignore.
    }
  }

  static Future<String?> currentToken() async {
    if (!isReady || kIsWeb) return null;
    return FirebaseMessaging.instance.getToken();
  }

  static Future<void> disableAndDeleteToken() async {
    if (!isReady || kIsWeb) return;
    await FirebaseMessaging.instance.setAutoInitEnabled(false);
    await FirebaseMessaging.instance.deleteToken();
  }

  static Stream<String> get onTokenRefresh {
    if (!isReady) {
      return const Stream<String>.empty();
    }
    return FirebaseMessaging.instance.onTokenRefresh;
  }

  static Future<void> disableAutoInit() async {
    if (!isReady) {
      return;
    }
    try {
      await FirebaseMessaging.instance.setAutoInitEnabled(false);
    } on Object {
      // Firebase not available (tests / partial init).
    }
  }
}

/// Background isolate handler — must be a top-level function.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (!DefaultFirebaseOptions.configured) {
    return;
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}
