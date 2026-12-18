import 'package:flutter_test/flutter_test.dart';
import 'package:goods_cntrl/app/router/deep_link_normalizer.dart';
import 'package:goods_cntrl/core/utils/date_buckets.dart';

void main() {
  group('DeepLinkNormalizer.normalizeUri', () {
    test('normalizes primary custom scheme invite links', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodscntrl://invite/gc-8f3k2a'),
        ),
        '/invite/GC-8F3K2A',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodscntrl://invite?code=gc-8f3k2a'),
        ),
        '/invite/GC-8F3K2A',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('goodscntrl://invite')),
        '/invite',
      );
    });

    test('normalizes legacy goodsctrl:// scheme invite links', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodsctrl://invite/GC-TEST01'),
        ),
        '/invite/GC-TEST01',
      );
    });

    test('normalizes custom scheme login-callback preserving query and fragment', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodscntrl://login-callback?code=pkce-123'),
        ),
        '/login-callback?code=pkce-123',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse(
            'goodscntrl://login-callback#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired',
          ),
        ),
        '/login-callback#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodsctrl://login-callback'),
        ),
        '/login-callback',
      );
    });

    test('normalizes custom scheme orders and kyc links', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodscntrl://orders/order-uuid-123'),
        ),
        '/orders/order-uuid-123',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('goodscntrl://orders')),
        '/',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('goodscntrl://kyc')),
        '/kyc',
      );
    });

    test('reconstructs unknown custom scheme paths cleanly', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodscntrl://unknown/path'),
        ),
        '/unknown/path',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('goodscntrl://')),
        '/',
      );
    });

    test('canonicalizes HTTPS invite paths (lowercase, trailing slash, query)', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('https://go.goodscntrl.com/invite/gc-8f3k2a/'),
        ),
        '/invite/GC-8F3K2A',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('https://go.goodscntrl.com/invite?code=gc-8f3k2a'),
        ),
        '/invite/GC-8F3K2A',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('/invite/GC-8F3K2A'),
        ),
        isNull,
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('/invite/connect/gc-8f3k2a'),
        ),
        '/invite/connect/GC-8F3K2A',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('/invite/connect/GC-8F3K2A'),
        ),
        isNull,
      );
    });

    test('canonicalizes legacy /kyc/upload and trailing slashes', () {
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('/kyc/upload')),
        '/kyc',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('/orders/abc-123/')),
        '/orders/abc-123',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(Uri.parse('/orders/abc-123')),
        isNull,
      );
    });
  });

  group('DeepLinkNormalizer.extractInviteCodeFromUri', () {
    test('extracts code from HTTPS, custom scheme, and connect paths', () {
      expect(
        DeepLinkNormalizer.extractInviteCodeFromUri(
          Uri.parse('https://go.goodscntrl.com/invite/gc-abc123'),
        ),
        'GC-ABC123',
      );
      expect(
        DeepLinkNormalizer.extractInviteCodeFromUri(
          Uri.parse('goodscntrl://invite/gc-abc123'),
        ),
        'GC-ABC123',
      );
      expect(
        DeepLinkNormalizer.extractInviteCodeFromUri(
          Uri.parse('/invite/connect/gc-abc123'),
        ),
        'GC-ABC123',
      );
      expect(
        DeepLinkNormalizer.extractInviteCodeFromUri(Uri.parse('/orders/123')),
        isNull,
      );
    });
  });

  group('extractInviteCode', () {
    test('handles raw codes, go.goodscntrl.com HTTPS, goodscntrl://, and goodsctrl://', () {
      expect(extractInviteCode('gc-8f3k2a'), 'GC-8F3K2A');
      expect(
        extractInviteCode('https://go.goodscntrl.com/invite/gc-8f3k2a/'),
        'GC-8F3K2A',
      );
      expect(
        extractInviteCode('goodscntrl://invite/gc-8f3k2a'),
        'GC-8F3K2A',
      );
      expect(
        extractInviteCode('goodscntrl://invite?code=gc-8f3k2a'),
        'GC-8F3K2A',
      );
      expect(
        extractInviteCode('goodsctrl://invite/gc-8f3k2a'),
        'GC-8F3K2A',
      );
      expect(extractInviteCode('   '), '');
    });
  });

  group('Reward QR deep links', () {
    test('normalizes custom scheme and HTTPS reward links', () {
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('goodscntrl://reward/abc123def456'),
        ),
        '/reward/ABC123DEF456',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('https://go.goodscntrl.com/reward/abc123def456/'),
        ),
        '/reward/ABC123DEF456',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('https://go.goodscntrl.com/reward?token=abc123def456'),
        ),
        '/reward/ABC123DEF456',
      );
      expect(
        DeepLinkNormalizer.normalizeUri(
          Uri.parse('/reward/ABC123DEF456'),
        ),
        isNull,
      );
    });

    test('extractRewardTokenFromRaw handles URLs, custom schemes, and raw tokens', () {
      expect(
        DeepLinkNormalizer.extractRewardTokenFromRaw(
          'https://go.goodscntrl.com/reward/4f8a9c2e1b7d0a3e6f12',
        ),
        '4F8A9C2E1B7D0A3E6F12',
      );
      expect(
        DeepLinkNormalizer.extractRewardTokenFromRaw(
          'goodscntrl://reward/4f8a9c2e1b7d0a3e6f12',
        ),
        '4F8A9C2E1B7D0A3E6F12',
      );
      expect(
        DeepLinkNormalizer.extractRewardTokenFromRaw('4f8a9c2e1b7d0a3e6f12'),
        '4F8A9C2E1B7D0A3E6F12',
      );
      expect(DeepLinkNormalizer.extractRewardTokenFromRaw('   '), isNull);
    });
  });
}
