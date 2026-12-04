import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/errors/app_failure.dart';
import 'package:trip/features/profile/data/media_uploader.dart';
import 'package:trip/features/profile/data/profile_repository_impl.dart';
import 'package:trip/features/profile/domain/profile.dart';

import '../../support/fake_http_adapter.dart';

void main() {
  test('profile parses cover and social links, dropping blanks', () {
    final profile = UserProfile.fromJson({
      'userId': 'u1',
      'email': 'a@b.c',
      'coverUrl': 'https://img/cover.jpg',
      'socialPorts': {'facebook': 'https://fb.com/a', 'instagram': ' '},
    });
    expect(profile.coverUrl, 'https://img/cover.jpg');
    expect(profile.socialLinks, {'facebook': 'https://fb.com/a'});
  });

  test('update only sends the optional fields that are set', () async {
    final adapter = FakeHttpAdapter(
      (o) => (
        200,
        {
          'data': {'userId': 'u1', 'email': 'a@b.c'},
        },
      ),
    );
    final repo = ProfileRepositoryImpl(dioWith(adapter));
    await repo.update(
      const ProfileUpdate(
        displayName: 'A',
        bio: '',
        location: '',
        avatarUrl: 'https://img/a.jpg',
        socialLinks: {'facebook': 'https://fb.com/a'},
      ),
    );
    final body = adapter.requests.single.data as Map;
    expect(body['avatarUrl'], 'https://img/a.jpg');
    expect(body['socialPorts'], {'facebook': 'https://fb.com/a'});
    expect(body.containsKey('coverUrl'), isFalse);
  });

  test('social url validation', () {
    expect(isValidSocialUrl('https://facebook.com/me'), isTrue);
    expect(isValidSocialUrl('javascript:alert(1)'), isFalse);
    expect(isValidSocialUrl('facebook'), isFalse);
  });

  test('uploader signs through the gateway then posts to Cloudinary', () async {
    final gateway = FakeHttpAdapter(
      (o) => (
        200,
        {
          'data': {
            'cloudName': 'demo',
            'apiKey': 'k',
            'timestamp': 1,
            'signature': 'sig',
            'folder': 'f',
          },
        },
      ),
    );
    final cloud = FakeHttpAdapter(
      (o) => (200, {'secure_url': 'https://res.cloudinary.com/demo/a.jpg'}),
    );
    final uploader = CloudinaryMediaUploader(
      dioWith(gateway),
      uploadClient: dioWith(cloud),
    );
    final url = await uploader.uploadImage(
      Uint8List.fromList([1, 2, 3]),
      filename: 'a.jpg',
    );
    expect(url, 'https://res.cloudinary.com/demo/a.jpg');
    expect(gateway.requests.single.path, '/api/social/media/upload-signature');
    expect(
      cloud.requests.single.path,
      'https://api.cloudinary.com/v1_1/demo/image/upload',
    );
  });

  test('uploader rejects a response without an https url', () async {
    final gateway = FakeHttpAdapter(
      (o) => (
        200,
        {
          'data': {'cloudName': 'd', 'signature': 's'},
        },
      ),
    );
    final cloud = FakeHttpAdapter((o) => (200, {'secure_url': 'http://x'}));
    final uploader = CloudinaryMediaUploader(
      dioWith(gateway),
      uploadClient: dioWith(cloud),
    );
    expect(
      uploader.uploadImage(Uint8List(1), filename: 'a.jpg'),
      throwsA(isA<AppFailure>()),
    );
  });
}
