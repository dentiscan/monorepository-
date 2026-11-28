import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/media_headers.dart';
import 'package:frontend/core/storage/token_storage.dart';

void main() {
  test('buildMediaAuthHeaders adjunta Bearer solo al Gateway y nunca a S3 externo', () async {
    final storage = TokenStorage();
    await storage.clearTokens();
    expect(buildMediaAuthHeaders('${ApiConfig.baseUrl}/api/v1/media/radiographs/a.png'), isNull);

    await storage.saveTokens(accessToken: 'jwt-demo-token');
    expect(
      buildMediaAuthHeaders('/api/v1/media/radiographs/a.png'),
      equals({'Authorization': 'Bearer jwt-demo-token'}),
    );
    expect(
      buildMediaAuthHeaders('${ApiConfig.baseUrl}/api/v1/media/radiographs/a.png'),
      equals({'Authorization': 'Bearer jwt-demo-token'}),
    );
    expect(
      buildMediaAuthHeaders('https://dentiscan-v13-media.s3.amazonaws.com/key?X-Amz-Signature=123'),
      isNull,
    );

    await storage.clearTokens();
  });
}
