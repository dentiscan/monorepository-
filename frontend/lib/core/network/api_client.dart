import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/storage/token_storage.dart';

class ApiClient {
  static void Function()? onGlobalMembershipExpired;

  late final Dio dio;
  final TokenStorage tokenStorage;

  void Function()? onSessionExpired;

  ApiClient({TokenStorage? tokenStorage, this.onSessionExpired})
      : tokenStorage = tokenStorage ?? TokenStorage() {
    dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Accept': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await this.tokenStorage.getAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          // Reintento automático alternando entre 10.0.2.2 y 127.0.0.1 si hay error de conexión en Android
          if (Platform.isAndroid &&
              (e.type == DioExceptionType.connectionError ||
               e.type == DioExceptionType.connectionTimeout)) {
            final currentUrl = e.requestOptions.baseUrl;
            final isEmulator = currentUrl.contains('10.0.2.2');
            final alternateUrl = isEmulator ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';

            if (e.requestOptions.extra['retry_alternate_baseurl'] != true) {
              e.requestOptions.extra['retry_alternate_baseurl'] = true;
              try {
                final retryDio = Dio(
                  BaseOptions(
                    baseUrl: alternateUrl,
                    connectTimeout: const Duration(seconds: 5),
                    receiveTimeout: const Duration(seconds: 5),
                    headers: e.requestOptions.headers,
                  ),
                );
                final newPath = e.requestOptions.path.startsWith('http')
                    ? e.requestOptions.path.replaceFirst(currentUrl, alternateUrl)
                    : e.requestOptions.path;

                final response = await retryDio.request(
                  newPath,
                  data: e.requestOptions.data,
                  queryParameters: e.requestOptions.queryParameters,
                  options: Options(method: e.requestOptions.method),
                );

                ApiConfig.setResolvedBaseUrl(alternateUrl);
                return handler.resolve(response);
              } catch (_) {}
            }
          }

          if (e.response?.statusCode == 403) {
            final header = e.response?.headers.value('x-error-code');
            final data = e.response?.data;
            final isExpired = header == 'MEMBERSHIP_EXPIRED' ||
                (data is Map &&
                    (data['error_code'] == 'MEMBERSHIP_EXPIRED' ||
                        data['code'] == 'MEMBERSHIP_EXPIRED' ||
                        data['is_read_only'] == true));
            if (isExpired) {
              onGlobalMembershipExpired?.call();
            }
          }

          if (e.response?.statusCode == 401 &&
              !e.requestOptions.path.contains('/auth/login') &&
              !e.requestOptions.path.contains('/auth/refresh')) {
            final refreshToken = await this.tokenStorage.getRefreshToken();
            if (refreshToken != null &&
                refreshToken.isNotEmpty &&
                e.requestOptions.extra['retry_after_refresh'] != true) {
              e.requestOptions.extra['retry_after_refresh'] = true;
              try {
                final refreshDio = Dio(
                  BaseOptions(
                    baseUrl: ApiConfig.baseUrl,
                    connectTimeout: const Duration(seconds: 10),
                    receiveTimeout: const Duration(seconds: 10),
                    headers: {'Accept': 'application/json'},
                  ),
                );
                final refreshRes = await refreshDio.post(
                  ApiConfig.refreshToken,
                  data: {'refresh_token': refreshToken},
                );

                if (refreshRes.statusCode == 200 && refreshRes.data is Map) {
                  final newAccess = refreshRes.data['access_token']?.toString();
                  final newRefresh = refreshRes.data['refresh_token']?.toString() ?? refreshToken;
                  if (newAccess != null && newAccess.isNotEmpty) {
                    await this.tokenStorage.saveTokens(
                      accessToken: newAccess,
                      refreshToken: newRefresh,
                    );

                    // Reintentar la solicitud si no es un FormData que ya consumió su stream
                    if (e.requestOptions.data is! FormData) {
                      final retryOptions = Options(
                        method: e.requestOptions.method,
                        headers: Map<String, dynamic>.from(e.requestOptions.headers)
                          ..['Authorization'] = 'Bearer $newAccess',
                        responseType: e.requestOptions.responseType,
                        contentType: e.requestOptions.contentType,
                      );
                      final retryResponse = await dio.request(
                        e.requestOptions.path,
                        data: e.requestOptions.data,
                        queryParameters: e.requestOptions.queryParameters,
                        options: retryOptions,
                      );
                      return handler.resolve(retryResponse);
                    }
                  }
                }
              } catch (_) {
                // Si el refresco falla, proceder a limpiar credenciales expiradas
              }
            }

            await this.tokenStorage.clearTokens();
            onSessionExpired?.call();
          }
          return handler.next(e);
        },
      ),
    );
  }
}
