import 'package:flutter_test/flutter_test.dart';
import 'package:goods_cntrl/domain/models/reward.dart';

void main() {
  group('Reward models', () {
    test('RewardProgramConfig parses JSON and converts points to rupees', () {
      final cfg = RewardProgramConfig.fromJson({
        'manufacturer_business_id': 'biz-1',
        'admin_allowed': true,
        'is_enabled': true,
        'auto_approve_claims': false,
        'min_redeem_points': 200,
        'max_redeem_points': 5000,
        'rupees_per_point': 0.5,
        'businesses': {'business_name': 'Acme Ply'},
      });

      expect(cfg.adminAllowed, isTrue);
      expect(cfg.isEnabled, isTrue);
      expect(cfg.autoApproveClaims, isFalse);
      expect(cfg.minRedeemPoints, 200);
      expect(cfg.maxRedeemPoints, 5000);
      expect(cfg.pointsToRupees(300), 150.0);
      expect(cfg.manufacturerName, 'Acme Ply');
    });

    test('CarpenterRewardBalance computes canRedeem and availableRupees', () {
      const cfg = RewardProgramConfig(
        manufacturerBusinessId: 'biz-1',
        adminAllowed: true,
        isEnabled: true,
        autoApproveClaims: true,
        minRedeemPoints: 100,
        maxRedeemPoints: 1000,
        rupeesPerPoint: 2.0,
      );

      final belowMin = CarpenterRewardBalance.fromJson(
        {
          'carpenter_user_id': 'u-1',
          'manufacturer_business_id': 'biz-1',
          'available_points': 80,
          'lifetime_earned_points': 80,
          'lifetime_redeemed_points': 0,
        },
        config: cfg,
      );
      expect(belowMin.canRedeem, isFalse);
      expect(belowMin.availableRupees, 160.0);

      final aboveMin = CarpenterRewardBalance.fromJson(
        {
          'carpenter_user_id': 'u-1',
          'manufacturer_business_id': 'biz-1',
          'available_points': 150,
          'lifetime_earned_points': 150,
          'lifetime_redeemed_points': 0,
        },
        config: cfg,
      );
      expect(aboveMin.canRedeem, isTrue);
      expect(aboveMin.availableRupees, 300.0);
    });

    test('RewardScanResult parses RPC response', () {
      final res = RewardScanResult.fromJson({
        'claim_id': 'clm-1',
        'status': 'APPROVED',
        'points': 25,
        'lot_code': 'LOT-202612-ABCDEF',
        'product_id': 'prod-1',
        'product_name': 'Marine Ply 18mm',
        'manufacturer_business_id': 'biz-1',
        'manufacturer_name': 'Acme Ply',
        'available_points': 125,
      });

      expect(res.isApproved, isTrue);
      expect(res.points, 25);
      expect(res.availablePoints, 125);
      expect(res.lotCode, 'LOT-202612-ABCDEF');
    });
  });
}
