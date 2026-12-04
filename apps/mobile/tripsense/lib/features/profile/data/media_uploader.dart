import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/error_sanitizer.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/gateway_client.dart';

/// Uploads an image through a server-signed Cloudinary request and returns
/// its https URL (same flow as the web profile editor).
abstract interface class MediaUploader {
  Future<String> uploadImage(Uint8List bytes, {required String filename});
}

final mediaUploaderProvider = Provider<MediaUploader>(
  (ref) => CloudinaryMediaUploader(ref.watch(gatewayClientProvider)),
);

class CloudinaryMediaUploader implements MediaUploader {
  CloudinaryMediaUploader(this._gateway, {Dio? uploadClient})
    : _upload = uploadClient ?? Dio();

  final Dio _gateway;
  final Dio _upload;

  @override
  Future<String> uploadImage(Uint8List bytes, {required String filename}) =>
      guardApi(() async {
        final signed = await _gateway.post<Map<String, dynamic>>(
          '/api/social/media/upload-signature',
          data: {'resourceType': 'image'},
        );
        final sig = asJsonMap(signed.data?['data']);
        final signature = sig['signature'] as String? ?? '';
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: filename),
          'api_key': sig['apiKey'],
          'timestamp': '${sig['timestamp']}',
          'signature': signature,
          if (signature.length == 64) 'signature_algorithm': 'sha256',
          'folder': sig['folder'],
        });
        final response = await _upload.post<Map<String, dynamic>>(
          'https://api.cloudinary.com/v1_1/${sig['cloudName']}/image/upload',
          data: form,
        );
        final url = response.data?['secure_url'] as String?;
        if (url == null || !url.startsWith('https://')) {
          throw AppFailure(
            type: AppFailureType.unknown,
            incidentId: createIncidentReference(),
          );
        }
        return url;
      });
}
