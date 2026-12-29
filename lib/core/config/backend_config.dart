import 'dart:convert';

class BackendConfig {
  const BackendConfig(this.url, this.clientKey);

  factory BackendConfig.fromEnvironment() => BackendConfig.parse(
    const String.fromEnvironment('SUPABASE_URL'),
    const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  factory BackendConfig.parse(
    String url,
    String publishableKey,
    String anonKey,
  ) {
    final uri = Uri.tryParse(url.trim());
    const localHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};
    if (uri == null ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.host == 'your-project.supabase.co' ||
        (uri.scheme != 'https' &&
            !(uri.scheme == 'http' && localHosts.contains(uri.host)))) {
      throw const FormatException(
        'Isi SUPABASE_URL dengan URL proyek yang valid.',
      );
    }

    final key = publishableKey.trim().isEmpty
        ? anonKey.trim()
        : publishableKey.trim();
    final isPublishable =
        RegExp(r'^sb_publishable_[A-Za-z0-9_-]{16,}$').hasMatch(key) &&
        key != 'sb_publishable_replace_me';
    if (!isPublishable && !_isAnonKey(key)) {
      throw const FormatException(
        'Isi SUPABASE_PUBLISHABLE_KEY atau SUPABASE_ANON_KEY dengan kunci client publik.',
      );
    }
    return BackendConfig(uri.origin, key);
  }

  final String url;
  final String clientKey;

  static bool _isAnonKey(String key) {
    final parts = key.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return false;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return claims is Map && claims['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }
}
