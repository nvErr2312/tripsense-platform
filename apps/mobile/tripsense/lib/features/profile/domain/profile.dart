/// Traveler profile as served by user-service (`/api/users/profile`).
class UserProfile {
  const UserProfile({
    required this.userId,
    required this.email,
    this.displayName,
    this.avatarUrl,
    this.bio,
    this.location,
    this.coverUrl,
    this.socialLinks = const {},
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    userId: json['userId'] as String? ?? '',
    email: json['email'] as String? ?? '',
    displayName: _text(json['displayName']),
    avatarUrl: _text(json['avatarUrl']),
    bio: _text(json['bio']),
    location: _text(json['location']),
    coverUrl: _text(json['coverUrl']),
    socialLinks: _links(json['socialPorts']),
  );

  final String userId;
  final String email;
  final String? displayName;
  final String? avatarUrl;
  final String? bio;
  final String? location;
  final String? coverUrl;

  /// Network name (facebook, instagram...) to profile URL.
  final Map<String, String> socialLinks;

  static Map<String, String> _links(Object? value) => {
    if (value is Map)
      for (final e in value.entries)
        if (e.key is String && _text(e.value) != null)
          e.key as String: _text(e.value)!,
  };

  static String? _text(Object? value) {
    final text = (value as String?)?.trim();
    return (text == null || text.isEmpty) ? null : text;
  }
}

/// Editable fields; blank values are sent as empty strings so they clear.
class ProfileUpdate {
  const ProfileUpdate({
    required this.displayName,
    required this.bio,
    required this.location,
    this.avatarUrl,
    this.coverUrl,
    this.socialLinks,
  });

  final String displayName;
  final String bio;
  final String location;

  /// Optional: omitted from the request when null (left unchanged).
  final String? avatarUrl;
  final String? coverUrl;
  final Map<String, String>? socialLinks;

  Map<String, Object?> toJson() => {
    'displayName': displayName.trim(),
    'bio': bio.trim(),
    'location': location.trim(),
    'avatarUrl': ?avatarUrl,
    'coverUrl': ?coverUrl,
    'socialPorts': ?socialLinks,
  };
}

/// Only http(s) links are accepted for social profiles.
bool isValidSocialUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.contains('.');
}
