import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tourism_mobile/core/config/app_config.dart';
import 'package:tourism_mobile/core/network/app_version_headers.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';

/// Dio without auth interceptors (used by auth repository itself).
final rawDioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: const {'Accept': 'application/json'},
    ),
  );
  dio.interceptors.add(
    appVersionInterceptor(ref.read(appVersionHeadersLoaderProvider)),
  );
  return dio;
});

final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: const {'Accept': 'application/json'},
    ),
  );

  // Capture identity before the asynchronous version-header loader runs.
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        options.extra.putIfAbsent(
          'ct_session_generation',
          () => ref.read(sessionProvider.notifier).generation,
        );
        handler.next(options);
      },
    ),
  );
  bool isCurrent(RequestOptions request) =>
      request.extra['ct_session_generation'] ==
      ref.read(sessionProvider.notifier).generation;
  DioException accountChanged(RequestOptions request) => DioException(
    requestOptions: request,
    type: DioExceptionType.cancel,
    message: 'Сессия изменена',
  );
  dio.interceptors.add(
    appVersionInterceptor(ref.read(appVersionHeadersLoaderProvider)),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (!isCurrent(options)) {
          handler.reject(accountChanged(options));
          return;
        }
        var token = ref.read(sessionProvider).accessToken;
        final path = options.path;
        final isAuthPath =
            path.contains('/auth/otp/') ||
            path.contains('/auth/refresh') ||
            path.contains('/auth/logout');
        if ((token == null || token.isEmpty) &&
            !isAuthPath &&
            ref.read(sessionProvider).isProvisional) {
          // The session is shown from the cache while the start-up refresh is
          // still running: join it instead of sending a request without a
          // token (and racing a second refresh after the 401).
          token = await ref.read(sessionProvider.notifier).refreshAccessToken();
        }
        if (!isCurrent(options)) {
          handler.reject(accountChanged(options));
          return;
        }
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onResponse: (response, handler) {
        if (!isCurrent(response.requestOptions)) {
          handler.reject(accountChanged(response.requestOptions));
          return;
        }
        handler.next(response);
      },
      onError: (error, handler) async {
        if (!isCurrent(error.requestOptions)) {
          handler.next(accountChanged(error.requestOptions));
          return;
        }
        final status = error.response?.statusCode;
        final path = error.requestOptions.path;
        final isAuthPath =
            path.contains('/auth/otp/') ||
            path.contains('/auth/refresh') ||
            path.contains('/auth/logout');
        if (status != 401 ||
            isAuthPath ||
            error.requestOptions.extra['ct_auth_retried'] == true) {
          handler.next(error);
          return;
        }
        final fresh = await ref
            .read(sessionProvider.notifier)
            .refreshAccessToken();
        if (fresh == null || !isCurrent(error.requestOptions)) {
          handler.next(error);
          return;
        }
        final request = error.requestOptions;
        request.extra['ct_auth_retried'] = true;
        request.headers['Authorization'] = 'Bearer $fresh';
        try {
          final response = await dio.fetch<dynamic>(request);
          handler.resolve(response);
        } on DioException catch (retryError) {
          handler.next(retryError);
        }
      },
    ),
  );
  return dio;
});
