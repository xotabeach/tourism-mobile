import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:tourism_mobile/core/notifications/push_registration_lifecycle.dart';

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test(
    'logout cancels rotation and removes token using A credentials',
    () async {
      PushAccount? account = const PushAccount(
        userId: 'A',
        accessToken: 'a',
        enabled: true,
      );
      final rotations = StreamController<String>.broadcast(sync: true);
      final registrations = <(String, String)>[];
      final removals = <(String, String)>[];
      var deletes = 0;
      final lifecycle = PushRegistrationLifecycle(
        currentAccount: () => account,
        enableAndGetToken: () async => 'token-A',
        currentToken: () async => 'token-A',
        disableAndDeleteToken: () async {
          deletes++;
        },
        tokenRefresh: () => rotations.stream,
        register: (token, access) async {
          registrations.add((token, access));
        },
        unregister: (token, access) async {
          removals.add((token, access));
        },
      );
      addTearDown(rotations.close);
      addTearDown(lifecycle.dispose);
      expect(await lifecycle.enable(), isTrue);
      lifecycle.stop(accessToken: 'a');
      account = const PushAccount(
        userId: 'B',
        accessToken: 'b',
        enabled: false,
      );
      rotations.add('rotated');
      await _settle();
      expect(registrations, [('token-A', 'a')]);
      expect(removals, [('token-A', 'a')]);
      expect(deletes, 1);
      expect(await lifecycle.enable(), isFalse);
    },
  );

  test(
    'server removal of a known token does not wait for Firebase cleanup',
    () async {
      PushAccount? account = const PushAccount(
        userId: 'A',
        accessToken: 'a',
        enabled: true,
      );
      final sdkGate = Completer<void>();
      final removed = <(String, String)>[];
      final lifecycle = PushRegistrationLifecycle(
        currentAccount: () => account,
        enableAndGetToken: () async => 'token-A',
        currentToken: () async => 'token-A',
        disableAndDeleteToken: () => sdkGate.future,
        tokenRefresh: () => const Stream.empty(),
        register: (token, access) async {},
        unregister: (token, access) async {
          removed.add((token, access));
        },
      );
      addTearDown(lifecycle.dispose);
      expect(await lifecycle.enable(), isTrue);
      lifecycle.stop(accessToken: 'a');
      account = null;
      await _settle();
      expect(sdkGate.isCompleted, isFalse);
      expect(removed, [('token-A', 'a')]);
      sdkGate.complete();
      await _settle();
    },
  );

  test('old SDK cleanup runs before B obtains its new token', () async {
    PushAccount? account = const PushAccount(
      userId: 'A',
      accessToken: 'a',
      enabled: true,
    );
    final oldToken = Completer<String?>();
    final sdk = <String>[];
    final registrations = <(String, String)>[];
    var calls = 0;
    final lifecycle = PushRegistrationLifecycle(
      currentAccount: () => account,
      enableAndGetToken: () {
        calls++;
        sdk.add('enable $calls');
        return calls == 1 ? oldToken.future : Future.value('token-B');
      },
      currentToken: () async => 'token-A',
      disableAndDeleteToken: () async {
        sdk.add('delete');
      },
      tokenRefresh: () => const Stream.empty(),
      register: (token, access) async {
        registrations.add((token, access));
      },
      unregister: (token, access) async {},
    );
    addTearDown(lifecycle.dispose);
    final a = lifecycle.enable();
    await _settle();
    lifecycle.stop(accessToken: 'a');
    account = const PushAccount(userId: 'B', accessToken: 'b', enabled: true);
    final b = lifecycle.enable();
    oldToken.complete('token-A');
    expect(await a, isFalse);
    expect(await b, isTrue);
    expect(sdk, ['enable 1', 'delete', 'enable 2']);
    expect(registrations, [('token-B', 'b')]);
  });

  test('late A registration cannot take ownership back from B', () async {
    PushAccount? account = const PushAccount(
      userId: 'A',
      accessToken: 'a',
      enabled: true,
    );
    final gate = Completer<void>();
    final started = Completer<void>();
    String? owner;
    final lifecycle = PushRegistrationLifecycle(
      currentAccount: () => account,
      enableAndGetToken: () async => 'same-token',
      currentToken: () async => 'same-token',
      disableAndDeleteToken: () async {},
      tokenRefresh: () => const Stream.empty(),
      register: (token, access) async {
        if (access == 'a') {
          started.complete();
          await gate.future;
        }
        owner = access;
      },
      unregister: (token, access) async {
        if (owner == access) owner = null;
      },
    );
    addTearDown(lifecycle.dispose);
    final a = lifecycle.enable();
    await started.future;
    lifecycle.stop(accessToken: 'a');
    account = const PushAccount(userId: 'B', accessToken: 'b', enabled: true);
    final b = lifecycle.enable();
    gate.complete();
    expect(await a, isFalse);
    expect(await b, isTrue);
    await _settle();
    expect(owner, 'b');
  });
}
