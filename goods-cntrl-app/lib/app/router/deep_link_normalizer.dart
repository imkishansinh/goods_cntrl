/// Normalizes incoming OS deep links (HTTPS App/Universal links and custom
/// `goodscntrl://` / legacy `goodsctrl://` schemes) into canonical GoRouter
/// app paths.
///
/// Why this is needed:
/// When Android or iOS opens a custom-scheme URI such as
/// `goodscntrl://invite/GC-8F3K2A` or `goodscntrl://login-callback?code=abc`,
/// Flutter's deep-link parser treats the first segment (`invite`,
/// `login-callback`, `orders`, `kyc`) as `uri.host` rather than `uri.path`.
/// Without normalization, GoRouter only inspects `uri.path` (`/GC-8F3K2A` or
/// `/`) and fails with a 404 route error.
abstract final class DeepLinkNormalizer {
  static const Set<String> _customSchemes = {'goodscntrl', 'goodsctrl'};

  /// Normalizes [uri] into an internal GoRouter path (including query string
  /// if present), or returns `null` if [uri] is already in canonical form and
  /// needs no rewriting.
  static String? normalizeUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final segments =
        uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();

    // 1. Custom scheme links: goodscntrl://<host>/<segments>
    if (_customSchemes.contains(scheme)) {
      if (host == 'invite') {
        final code = _extractCodeFromSegmentsOrQuery(segments, uri.queryParameters);
        return code != null ? '/invite/$code' : '/invite';
      }
      if (host == 'login-callback') {
        return _appendQueryAndFragment('/login-callback', uri.query, uri.fragment);
      }
      if (host == 'orders') {
        if (segments.isNotEmpty) {
          return _appendQuery('/orders/${segments.first}', uri.query);
        }
        return '/';
      }
      if (host == 'kyc') {
        return _appendQuery('/kyc', uri.query);
      }
      if (host == 'reward' || host == 'rewards') {
        final token = _extractTokenFromSegmentsOrQuery(
          segments,
          uri.queryParameters,
        );
        return token != null ? '/reward/$token' : '/reward';
      }
      if (host.isEmpty && segments.isEmpty) {
        return '/';
      }
      // Reconstruct `/<host>/<path>` for any other custom-scheme path so it
      // routes cleanly or hits GoRouter's errorBuilder cleanly.
      final rebuilt = '/${[if (host.isNotEmpty) host, ...segments].join('/')}';
      return _appendQuery(rebuilt, uri.query);
    }

    // 2. Canonicalize `/invite/...` paths (handle lowercase, trailing slash,
    //    or `?code=GC-XXXX` query param).
    if (segments.isNotEmpty && segments.first.toLowerCase() == 'invite') {
      // Preserve `/invite/connect/:code` as-is (just uppercase code).
      if (segments.length >= 3 && segments[1].toLowerCase() == 'connect') {
        final normalizedCode = segments[2].trim().toUpperCase();
        final target = '/invite/connect/$normalizedCode';
        return uri.path == target ? null : target;
      }
      final remaining = segments.sublist(1);
      final code = _extractCodeFromSegmentsOrQuery(remaining, uri.queryParameters);
      if (code != null) {
        final target = '/invite/$code';
        return uri.path == target && uri.query.isEmpty ? null : target;
      }
    }

    // 2b. Canonicalize `/reward/...` or `/rewards/...` paths.
    if (segments.isNotEmpty &&
        (segments.first.toLowerCase() == 'reward' ||
            segments.first.toLowerCase() == 'rewards')) {
      final remaining = segments.sublist(1);
      final token = _extractTokenFromSegmentsOrQuery(
        remaining,
        uri.queryParameters,
      );
      if (token != null) {
        final target = '/reward/$token';
        return uri.path == target && uri.query.isEmpty ? null : target;
      }
      if (uri.path != '/reward') return '/reward';
    }

    // 3. Canonicalize `/kyc/upload` legacy path -> `/kyc`.
    if (uri.path == '/kyc/upload') {
      return '/kyc';
    }

    // 4. Trim trailing slashes on non-root paths (e.g. `/orders/abc/` -> `/orders/abc`).
    if (uri.path.length > 1 && uri.path.endsWith('/')) {
      final trimmed = uri.path.replaceFirst(RegExp(r'/+$'), '');
      return _appendQuery(trimmed.isEmpty ? '/' : trimmed, uri.query);
    }

    return null;
  }

  /// Extracts a normalized uppercase invite code from an incoming [uri],
  /// returning `null` if [uri] is not an invite link or has no code.
  static String? extractInviteCodeFromUri(Uri uri) {
    final normalizedPath = normalizeUri(uri) ?? uri.path;
    final parsed = Uri.tryParse(normalizedPath);
    if (parsed == null) return null;
    final segments =
        parsed.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.length >= 2 && segments[0] == 'invite') {
      if (segments[1] == 'connect' && segments.length >= 3) {
        return segments[2].trim().toUpperCase();
      }
      if (segments[1] != 'connect') {
        return segments[1].trim().toUpperCase();
      }
    }
    return null;
  }

  /// Extracts a normalized uppercase reward QR token from a scanned string or
  /// incoming deep-link [raw] (supports URLs, custom schemes, and raw tokens).
  static String? extractRewardTokenFromRaw(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && (uri.hasScheme || trimmed.contains('/'))) {
      final normalized = normalizeUri(uri) ?? uri.path;
      final parsed = Uri.tryParse(normalized);
      if (parsed != null) {
        final segments =
            parsed.pathSegments.where((s) => s.trim().isNotEmpty).toList();
        if (segments.length >= 2 && segments[0].toLowerCase() == 'reward') {
          return segments[1].trim().toUpperCase();
        }
      }
    }
    if (RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(trimmed)) {
      return trimmed.toUpperCase();
    }
    return null;
  }

  static String? _extractTokenFromSegmentsOrQuery(
    List<String> segments,
    Map<String, String> queryParams,
  ) {
    if (segments.isNotEmpty) {
      final candidate = segments.first.trim();
      if (candidate.isNotEmpty) return candidate.toUpperCase();
    }
    final queryToken =
        queryParams['token']?.trim() ?? queryParams['code']?.trim();
    if (queryToken != null && queryToken.isNotEmpty) {
      return queryToken.toUpperCase();
    }
    return null;
  }

  static String? _extractCodeFromSegmentsOrQuery(
    List<String> segments,
    Map<String, String> queryParams,
  ) {
    if (segments.isNotEmpty) {
      final candidate = segments.first.trim();
      if (candidate.isNotEmpty) return candidate.toUpperCase();
    }
    final queryCode = queryParams['code']?.trim() ?? queryParams['invite']?.trim();
    if (queryCode != null && queryCode.isNotEmpty) {
      return queryCode.toUpperCase();
    }
    return null;
  }

  static String _appendQuery(String path, String query) {
    if (query.isEmpty) return path;
    return '$path?$query';
  }

  static String _appendQueryAndFragment(
    String path,
    String query,
    String fragment,
  ) {
    var result = _appendQuery(path, query);
    if (fragment.isNotEmpty) {
      result = '$result#$fragment';
    }
    return result;
  }
}
