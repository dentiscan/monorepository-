import '../config/api_config.dart';
import '../storage/token_storage.dart';

/// Adjunta el encabezado Bearer únicamente para recursos de media servidos por el API Gateway de DentiScan.
Map<String, String>? buildMediaAuthHeaders(String resolvedOrRelativeUrl) {
  final token = TokenStorage.getAccessTokenSync();
  if (token == null || token.isEmpty) return null;
  if (resolvedOrRelativeUrl.startsWith('/api/') ||
      resolvedOrRelativeUrl.startsWith(ApiConfig.baseUrl)) {
    return {'Authorization': 'Bearer $token'};
  }
  return null;
}
