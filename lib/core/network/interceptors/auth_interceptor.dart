import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/network/session_coordinator.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';

final class AuthInterceptor extends Interceptor {
  /// [refreshClient] and [retry] enable transparent renewal of the short-lived
  /// access token: [refreshClient] must carry no interceptors (so a failed
  /// refresh can never recurse) and [retry] replays a request on the main
  /// client. Without them a 401 invalidates the session straight away.
  AuthInterceptor(
    this._secureStorage, {
    SessionCoordinator? coordinator,
    Dio? refreshClient,
    Future<Response<dynamic>> Function(RequestOptions options)? retry,
  }) : _coordinator = coordinator,
       _refreshClient = refreshClient,
       _retry = retry;

  final SecureStorageService _secureStorage;
  final SessionCoordinator? _coordinator;
  final Dio? _refreshClient;
  final Future<Response<dynamic>> Function(RequestOptions options)? _retry;

  /// One refresh serves every request that failed with the same expired token.
  final _pendingRefresh = <String, Future<_RefreshResult>>{};

  /// Uses the same single-flight renewal and session identity checks as a 401.
  Future<bool> renewCurrentSession() async {
    final session = await _readSession();
    return await _refreshAccessToken(session) is _RefreshRenewed;
  }

  /// Most endpoints under this prefix (login, register, refresh, password
  /// reset, ...) run before a session exists; their 401 is a normal
  /// sign-in/recovery failure and must never trigger global invalidation.
  static const _authPathPrefix = '/api/v1/auth/';
  static const _refreshPath = '/api/v1/auth/refresh';
  static const _retriedKey = 'authRetriedAfterRefresh';
  static const _sessionKey = 'authRequestSession';

  /// UC-07: the one Bearer-carrying, already-authenticated exception to
  /// [_authPathPrefix] — its 401 means the session credential itself was
  /// rejected and must invalidate the session exactly like any other
  /// authenticated endpoint (spec §5/§6).
  static const _authenticatedAuthPaths = {
    '/api/v1/auth/change-password',
    '/api/v1/auth/web/change-password',
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra['skipAuth'] == true) {
      handler.next(options);
      return;
    }
    if (options.cancelToken?.isCancelled == true) {
      handler.reject(options.cancelToken!.cancelError!);
      return;
    }
    final explicitAuthorization = options.headers['Authorization'];
    final hasExplicit =
        explicitAuthorization is String &&
        explicitAuthorization.trim().isNotEmpty;
    if (hasExplicit &&
        (!explicitAuthorization.startsWith('Bearer ') ||
            (options.path.startsWith(_authPathPrefix) &&
                !_authenticatedAuthPaths.contains(options.path)))) {
      handler.next(options);
      return;
    }
    try {
      final current = await _secureStorage.withSessionLock(_readSession);
      final boundSession = options.extra[_sessionKey];
      if (boundSession is _RequestSession && !boundSession.matches(current)) {
        handler.reject(
          DioException.requestCancelled(
            requestOptions: options,
            reason: 'The request session has ended.',
          ),
        );
        return;
      }
      options.extra[_sessionKey] ??=
          hasExplicit &&
              explicitAuthorization != 'Bearer ${current.accessToken}'
          ? _RequestSession(explicitAuthorization.substring(7), null)
          : current;
      if (!hasExplicit &&
          current.accessToken != null &&
          current.accessToken!.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer ${current.accessToken}';
      }
      handler.next(options);
    } catch (error) {
      handler.reject(DioException(requestOptions: options, error: error));
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // A 401 on an authenticated (non-auth-endpoint) request means the access
    // token is no longer accepted. It is renewed once with the refresh token
    // and the request replayed; when that is impossible the whole local
    // session is invalidated. 403 and other statuses never clear it (403 is a
    // per-operation denial handled by the feature).
    final options = err.requestOptions;
    final status = err.response?.statusCode;
    final authorization = options.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'authorization')
        .map((entry) => entry.value)
        .whereType<String>()
        .firstOrNull;
    final hasBearer =
        authorization != null &&
        authorization.startsWith('Bearer ') &&
        authorization.substring(7).trim().isNotEmpty;
    final path = options.path;
    final isExcludedAuthPath =
        path.startsWith(_authPathPrefix) &&
        !_authenticatedAuthPaths.contains(path);

    if (status != 401 || !hasBearer || isExcludedAuthPath) {
      handler.next(err);
      return;
    }

    final session = options.extra[_sessionKey] is _RequestSession
        ? options.extra[_sessionKey] as _RequestSession
        : _RequestSession(authorization.substring(7), null);
    if (!await _isCurrent(session) ||
        options.cancelToken?.isCancelled == true) {
      handler.next(err);
      return;
    }

    final retry = _retry;
    if (retry != null && options.extra[_retriedKey] != true) {
      final current = await _readCurrentMatchingSession(session);
      if (current == null || options.cancelToken?.isCancelled == true) {
        handler.next(err);
        return;
      }
      final alreadyRenewedToken = current.accessToken;
      if (alreadyRenewedToken != null &&
          alreadyRenewedToken.isNotEmpty &&
          alreadyRenewedToken != session.accessToken) {
        final renewed = options.copyWith(
          headers: {
            ...options.headers,
            'Authorization': 'Bearer $alreadyRenewedToken',
          },
          extra: {...options.extra, _retriedKey: true},
        );
        try {
          handler.resolve(await retry(renewed));
        } on DioException catch (retryError) {
          // A second 401 already invalidated the session on its own pass.
          handler.next(retryError);
        }
        return;
      }
      final refreshResult = await _refreshAccessToken(session);
      if (!await _isCurrent(session) ||
          options.cancelToken?.isCancelled == true) {
        handler.next(err);
        return;
      }
      switch (refreshResult) {
        case _RefreshRenewed(:final accessToken):
          final renewed = options.copyWith(
            headers: {
              ...options.headers,
              'Authorization': 'Bearer $accessToken',
            },
            extra: {...options.extra, _retriedKey: true},
          );
          try {
            handler.resolve(await retry(renewed));
          } on DioException catch (retryError) {
            // A second 401 already invalidated the session on its own pass.
            handler.next(retryError);
          }
          return;
        case _RefreshTransientFailure(:final error):
          // A transient network/timeout/5xx failure during refresh must not
          // invalidate a valid session or force logout; surface the transient
          // error so the caller can retry safely.
          handler.next(error.copyWith(requestOptions: options));
          return;
        case _RefreshRejected():
          break;
      }
    }

    if (_coordinator != null) {
      try {
        await _coordinator.invalidate(
          isCurrent: () async =>
              session.matches(await _readSession()) &&
              options.cancelToken?.isCancelled != true,
        );
      } catch (_) {
        // Invalidation is best-effort; the original HTTP 401 must continue.
      }
    }
    handler.next(err);
  }

  Future<_RequestSession> _readSession() async => _RequestSession(
    await _secureStorage.read(AppConstants.accessTokenKey),
    await _secureStorage.read(AppConstants.refreshTokenKey),
  );

  Future<_RequestSession?> _readCurrentMatchingSession(
    _RequestSession session,
  ) async {
    try {
      return await _secureStorage.withSessionLock(() async {
        final current = await _readSession();
        return session.matches(current) ? current : null;
      });
    } catch (_) {
      return null;
    }
  }

  Future<bool> _isCurrent(_RequestSession session) async =>
      await _readCurrentMatchingSession(session) != null;

  Future<_RefreshResult> _refreshAccessToken(_RequestSession session) {
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      return Future.value(const _RefreshRejected());
    }
    return _pendingRefresh.putIfAbsent(
      refreshToken,
      () => _requestAccessToken(session).whenComplete(() {
        _pendingRefresh.remove(refreshToken);
      }),
    );
  }

  Future<_RefreshResult> _requestAccessToken(_RequestSession session) async {
    final client = _refreshClient;
    final refreshToken = session.refreshToken;
    if (client == null || refreshToken == null || refreshToken.isEmpty) {
      return const _RefreshRejected();
    }
    try {
      final response = await client.post<Map<String, dynamic>>(
        _refreshPath,
        data: {'refreshToken': refreshToken},
      );
      final data = response.data?['data'];
      final accessToken = data is Map<String, dynamic>
          ? data['accessToken']
          : null;
      if (accessToken is! String || accessToken.isEmpty) {
        return const _RefreshRejected();
      }
      final persisted = await _secureStorage.withSessionLock(() async {
        if (!session.matches(await _readSession())) return null;
        if (data is Map<String, dynamic> &&
            (data['role'] == 'TourOperator' || data['role'] == 2)) {
          for (final entry in {
            AppConstants.sessionOnboardingStateKey: data['onboardingState'],
            AppConstants.sessionContractStatusKey: data['contractStatus'],
            AppConstants.sessionCurrentContractIdKey: data['currentContractId'],
          }.entries) {
            if (entry.value is String) {
              await _secureStorage.write(entry.key, entry.value as String);
            } else if (entry.key == AppConstants.sessionOnboardingStateKey &&
                data.containsKey('onboardingState')) {
              await _secureStorage.write(entry.key, 'Unresolved');
            } else {
              await _secureStorage.delete(entry.key);
            }
          }
          if (data['applicationStatus'] is String) {
            final value = data['applicationStatus'] as String;
            await _secureStorage.write(
              AppConstants.sessionApplicationStatusKey,
              value.isEmpty
                  ? 'unresolved'
                  : '${value[0].toLowerCase()}${value.substring(1)}',
            );
          }
        }
        await _secureStorage.write(AppConstants.accessTokenKey, accessToken);
        return accessToken;
      });
      return persisted == null
          ? const _RefreshRejected()
          : _RefreshRenewed(persisted);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      // Only explicit auth rejection (401/403) proves the refresh session is
      // expired, revoked, or ineligible. Network/timeout/5xx/429 failures are
      // transient and must not force logout.
      if (status == 401 || status == 403) {
        return const _RefreshRejected();
      }
      return _RefreshTransientFailure(error);
    } catch (_) {
      return const _RefreshRejected();
    }
  }
}

sealed class _RefreshResult {
  const _RefreshResult();
}

final class _RefreshRenewed extends _RefreshResult {
  const _RefreshRenewed(this.accessToken);

  final String accessToken;
}

final class _RefreshRejected extends _RefreshResult {
  const _RefreshRejected();
}

final class _RefreshTransientFailure extends _RefreshResult {
  const _RefreshTransientFailure(this.error);

  final DioException error;
}

/// Kept as an opaque object so request logging cannot stringify credentials.
final class _RequestSession {
  const _RequestSession(this.accessToken, this.refreshToken);

  final String? accessToken;
  final String? refreshToken;

  bool matches(_RequestSession current) =>
      current.accessToken != null &&
      current.accessToken!.isNotEmpty &&
      (refreshToken == null
          ? current.accessToken == accessToken
          : current.refreshToken == refreshToken);
}
