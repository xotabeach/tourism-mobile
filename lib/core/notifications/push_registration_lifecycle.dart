import 'dart:async';

class PushAccount {
  const PushAccount({
    required this.userId,
    required this.accessToken,
    required this.enabled,
  });
  final String userId;
  final String accessToken;
  final bool enabled;
}

/// Coordinates the device token with one account and its current preference.
class PushRegistrationLifecycle {
  PushRegistrationLifecycle({
    required this.currentAccount,
    required this.enableAndGetToken,
    required this.currentToken,
    required this.disableAndDeleteToken,
    required this.tokenRefresh,
    required this.register,
    required this.unregister,
  });

  final PushAccount? Function() currentAccount;
  final Future<String?> Function() enableAndGetToken;
  final Future<String?> Function() currentToken;
  final Future<void> Function() disableAndDeleteToken;
  final Stream<String> Function() tokenRefresh;
  final Future<void> Function(String token, String accessToken) register;
  final Future<void> Function(String token, String accessToken) unregister;
  StreamSubscription<String>? _subscription;
  int _generation = 0;
  String? _lastToken;
  String? _sdkToken;
  String? _boundUser;
  String? _enablingUser;
  Future<bool>? _enabling;
  Future<void> _sdkQueue = Future<void>.value();
  Future<void> _networkQueue = Future<void>.value();

  bool _isCurrent(int generation, PushAccount account) {
    final current = currentAccount();
    return generation == _generation &&
        current?.userId == account.userId &&
        current!.enabled;
  }

  Future<T> _sdk<T>(Future<T> Function() action) {
    final result = _sdkQueue.then((_) => action());
    _sdkQueue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _network(Future<void> Function() action) {
    final result = _networkQueue.then((_) => action());
    _networkQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<bool> enable() {
    final account = currentAccount();
    if (account == null || !account.enabled) return Future.value(false);
    if (_enabling != null && _enablingUser == account.userId) return _enabling!;
    if (_subscription != null &&
        _boundUser == account.userId &&
        _lastToken != null) {
      return Future.value(true);
    }
    final generation = ++_generation;
    _enablingUser = account.userId;
    final future = _enable(generation, account);
    _enabling = future;
    return future.whenComplete(() {
      if (identical(_enabling, future)) {
        _enabling = null;
        _enablingUser = null;
      }
    });
  }

  Future<bool> _enable(int generation, PushAccount account) async {
    await _subscription?.cancel();
    _subscription = null;
    try {
      // The SDK queue prevents an old sign-out from deleting B's new token.
      final token = await _sdk(
        enableAndGetToken,
      ).timeout(const Duration(seconds: 10));
      if (token == null || token.isEmpty || !_isCurrent(generation, account)) {
        return false;
      }
      _sdkToken = token;
      if (!await _register(token, generation, account)) return false;
      if (!_isCurrent(generation, account)) return false;
      _boundUser = account.userId;
      _subscription = tokenRefresh().listen((next) {
        if (_isCurrent(generation, account)) {
          unawaited(_register(next, generation, account));
        }
      });
      return true;
    } on Object {
      return false;
    }
  }

  Future<bool> _register(
    String token,
    int generation,
    PushAccount account,
  ) async {
    if (token.isEmpty || !_isCurrent(generation, account)) return false;
    final authorized = currentAccount()!;
    try {
      await _network(() async {
        if (_isCurrent(generation, account)) {
          await register(token, authorized.accessToken);
        }
      });
      if (!_isCurrent(generation, account)) {
        await _revoke(token, authorized.accessToken);
        return false;
      }
      _lastToken = token;
      return true;
    } on Object {
      return false;
    }
  }

  /// Cancel listeners immediately; neither SDK nor API cleanup blocks logout.
  void stop({String? accessToken}) {
    ++_generation;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _boundUser = null;
    _enabling = null;
    _enablingUser = null;
    final knownToken = _lastToken ?? _sdkToken;
    _lastToken = null;
    _sdkToken = null;
    if (knownToken != null && accessToken != null) {
      unawaited(_revoke(knownToken, accessToken));
    }
    unawaited(_stopLocallyAndRevoke(knownToken, accessToken));
  }

  Future<void> _stopLocallyAndRevoke(
    String? knownToken,
    String? accessToken,
  ) async {
    var token = knownToken;
    try {
      await _sdk(() async {
        try {
          token ??= await currentToken();
        } on Object {
          /* Firebase may be unavailable. */
        }
        await disableAndDeleteToken();
      });
    } on Object {
      /* Still attempt server cleanup with captured credentials. */
    }
    if (knownToken == null && token != null && accessToken != null) {
      await _revoke(token!, accessToken);
    }
  }

  Future<void> _revoke(String token, String accessToken) async {
    try {
      await _network(() => unregister(token, accessToken));
    } on Object {
      /* Cleanup cannot prevent sign-out. */
    }
  }

  void dispose() {
    ++_generation;
    unawaited(_subscription?.cancel());
  }
}
