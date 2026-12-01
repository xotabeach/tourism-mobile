import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/route_execution/presentation/mark_confirm_dialog.dart';

/// Whether the person lets the app send their position with a stop mark.
///
/// The map, the "you are here" dot and the distance chip only need the OS
/// permission and keep working without this; the switch controls sending to
/// the server only. [asked] records that the explanation was shown once, so a
/// "Не сейчас" is never asked again until they enable it in settings.
class LocationSharingState {
  const LocationSharingState({this.shareEnabled = true, this.asked = false});

  final bool shareEnabled;
  final bool asked;

  LocationSharingState copyWith({bool? shareEnabled, bool? asked}) =>
      LocationSharingState(
        shareEnabled: shareEnabled ?? this.shareEnabled,
        asked: asked ?? this.asked,
      );
}

class LocationSharingController extends StateNotifier<LocationSharingState> {
  LocationSharingController({this.accountId = 'legacy'})
    : super(const LocationSharingState()) {
    unawaited(_restore());
  }

  final String accountId;
  bool _shareTouched = false;
  bool _askedTouched = false;
  String get _shareKey => 'settings.share_position_with_marks.$accountId';
  String get _askedKey => 'settings.location_explained.$accountId';

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      // Preserve the last signed-in person's explicit opt-out on upgrade.
      // Guest restoration must never claim a legacy account preference.
      if (accountId != 'guest') {
        for (final (legacy, scoped, touched) in [
          ('settings.share_position_with_marks', _shareKey, _shareTouched),
          ('settings.location_explained', _askedKey, _askedTouched),
        ]) {
          final value = prefs.getBool(legacy);
          if (value != null && !touched && !prefs.containsKey(scoped)) {
            await prefs.setBool(scoped, value);
          }
          if (value != null) await prefs.remove(legacy);
        }
      }
      if (!mounted) return;
      state = LocationSharingState(
        shareEnabled: _shareTouched
            ? state.shareEnabled
            : prefs.getBool(_shareKey) ?? true,
        asked: _askedTouched ? state.asked : prefs.getBool(_askedKey) ?? false,
      );
    } on Object {
      // Not critical: fall back to the defaults for this session.
    }
  }

  Future<void> setShareEnabled(bool value) async {
    _shareTouched = true;
    state = state.copyWith(shareEnabled: value);
    await _write(_shareKey, value);
  }

  Future<void> markAsked() async {
    _askedTouched = true;
    state = state.copyWith(asked: true);
    await _write(_askedKey, true);
  }

  Future<void> _write(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) await prefs.setBool(key, value);
    } on Object {
      // Applied for this session even if it could not be saved.
    }
  }
}

Future<void> clearLegacyLocationPreferences() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('settings.share_position_with_marks');
  await prefs.remove('settings.location_explained');
}

final locationSharingProvider =
    StateNotifierProvider<LocationSharingController, LocationSharingState>(
      (ref) => LocationSharingController(
        accountId:
            ref.watch(sessionProvider.select((s) => s.userId)) ?? 'guest',
      ),
    );

Future<bool> osLocationGranted() async {
  try {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  } on Object {
    return false;
  }
}

/// Explains why location helps, once, before the system dialog. Called when
/// the first route is started — from the route card's «Пройти маршрут»
/// (DESIGN-4 draws the card above that button), and again by the run screen
/// for the other ways into a run. Never shown again after "Не сейчас".
Future<void> explainLocationOnce(
  BuildContext context,
  WidgetRef ref, {
  double? actionHeight,
}) async {
  final controller = ref.read(locationSharingProvider.notifier);
  if (ref.read(locationSharingProvider).asked) return;
  if (await osLocationGranted()) {
    await controller.markAsked();
    return;
  }
  final LocationPermission permission;
  try {
    permission = await Geolocator.checkPermission();
  } on Object {
    // No location service to ask about (desktop, a test host): skip quietly.
    return;
  }
  if (permission == LocationPermission.deniedForever) {
    await controller.markAsked();
    return;
  }
  if (!context.mounted) return;
  final allow = await showLocationExplanationDialog(
    context,
    actionHeight: actionHeight,
  );
  await controller.markAsked();
  if (allow) {
    await Geolocator.requestPermission();
  }
}

/// Settings switch: turning it on asks the OS when needed, and sends the
/// person to system settings when the permission was denied for good.
Future<void> setPositionSharing(WidgetRef ref, bool value) async {
  final controller = ref.read(locationSharingProvider.notifier);
  if (!value) {
    await controller.setShareEnabled(false);
    return;
  }
  var granted = await osLocationGranted();
  if (!granted) {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return;
    }
    final requested = await Geolocator.requestPermission();
    granted =
        requested == LocationPermission.whileInUse ||
        requested == LocationPermission.always;
  }
  await controller.markAsked();
  await controller.setShareEnabled(granted);
}
