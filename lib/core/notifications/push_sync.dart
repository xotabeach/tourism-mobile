import 'dart:async';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tourism_mobile/core/notifications/app_push.dart';
import 'package:tourism_mobile/core/notifications/device_token_repository.dart';
import 'package:tourism_mobile/core/notifications/notification_target.dart';
import 'package:tourism_mobile/core/notifications/push_registration_lifecycle.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';

final pushRegistrationLifecycleProvider = Provider<PushRegistrationLifecycle>((
  ref,
) {
  final repo = ref.watch(deviceTokenRepositoryProvider);
  final platform = Platform.isIOS ? 'ios' : 'android';
  final lifecycle = PushRegistrationLifecycle(
    currentAccount: () {
      final session = ref.read(sessionProvider);
      final id = session.userId;
      final token = session.accessToken;
      if (!session.isAuthenticated || id == null || token == null) return null;
      return PushAccount(
        userId: id,
        accessToken: token,
        enabled: session.notifyPushEnabled,
      );
    },
    enableAndGetToken: AppPush.enableAndGetToken,
    currentToken: AppPush.currentToken,
    disableAndDeleteToken: AppPush.disableAndDeleteToken,
    tokenRefresh: () => AppPush.onTokenRefresh,
    register: (token, accessToken) => repo.register(
      token: token,
      platform: platform,
      accessToken: accessToken,
    ),
    unregister: (token, accessToken) =>
        repo.unregister(token, accessToken: accessToken),
  );
  ref.onDispose(lifecycle.dispose);
  return lifecycle;
});

/// Registration follows the currently authenticated account and its consent.
Future<bool> syncPushRegistration(
  WidgetRef ref, {
  required bool enabled,
}) async {
  if (!AppPush.isConfigured || kIsWeb) return enabled;
  if (!AppPush.isReady) return false;
  final lifecycle = ref.read(pushRegistrationLifecycleProvider);
  if (!enabled) {
    lifecycle.stop(accessToken: ref.read(sessionProvider).accessToken);
    return true;
  }
  return lifecycle.enable();
}

/// Call after session hydrate / login when push prefs are already on.
///
/// Token registration used to run only on the settings toggle, so users with
/// the default «push on» never posted a device token after Firebase landed.
void ensurePushRegistrationForSession(WidgetRef ref, SessionState session) {
  if (!AppPush.isReady || kIsWeb) {
    return;
  }
  if (!session.isAuthenticated || !session.notifyPushEnabled) {
    return;
  }
  unawaited(syncPushRegistration(ref, enabled: true));
}

void handlePushOpened(GoRouter router, RemoteMessage message) {
  final data = message.data;
  openNotificationTarget(
    router,
    targetType: data['target_type'] as String?,
    targetId: data['target_id'] as String?,
    anchorId: data['anchor_id'] as String?,
  );
}
