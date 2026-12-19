import 'package:flutter_test/flutter_test.dart';
import 'package:goods_cntrl/domain/enums/app_enums.dart';
import 'package:goods_cntrl/domain/models/business.dart';
import 'package:goods_cntrl/domain/models/order.dart';
import 'package:goods_cntrl/domain/models/product.dart';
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

    test('RewardQrInvestigationResult parses QR, product display, and claimant Carpenter', () {
      final result = RewardQrInvestigationResult.fromJson({
        'qr_code_id': 'qr-1',
        'token': 'AbCdEf1234567890XyZz',
        'qr_status': 'ACTIVE',
        'claimed_at': '2026-12-19T10:00:00Z',
        'lot_id': 'lot-1',
        'lot_code': 'LOT-202612-001',
        'lot_points': 40,
        'lot_status': 'ACTIVE',
        'product_id': 'prod-1',
        'product_name': 'Royal Teak',
        'product_sku': '1012',
        'product_finishing_code': 'SF',
        'product_dimension': '8×4',
        'product_thickness': '1.25 mm',
        'claim_id': 'clm-99',
        'claim_status': 'APPROVED',
        'claim_points': 40,
        'carpenter': {
          'id': 'carp-1',
          'first_name': 'Ramesh',
          'last_name': 'Suthar',
          'gender': 'MALE',
          'mobile': '9876543210',
          'user_type': 'CARPENTER',
          'user_status': 'ACTIVE',
          'available_points': 120,
          'lifetime_earned_points': 340,
          'lifetime_redeemed_points': 220,
        },
      });

      expect(result.isClaimed, isTrue);
      expect(
        result.formattedProductDisplayName,
        'Royal Teak • 1012 (SF) • 8×4 • 1.25 mm',
      );
      expect(result.carpenterProfile?.fullName, 'Ramesh Suthar');
      expect(result.carpenterLifetimeEarnedPoints, 340);
      expect(result.carpenterAvailablePoints, 120);
      expect(result.carpenterLifetimeRedeemedPoints, 220);
    });
  });

  group('v2 Product, Offer & 4-tier Order models', () {
    test('Product.formattedDisplayName formats full v2 fields and handles legacy nulls', () {
      const v2Product = Product(
        id: 'p1',
        manufacturerBusinessId: 'm1',
        name: 'Royal Teak',
        sku: '1012',
        finishingCode: 'SF',
        dimension: '8×4',
        thickness: '1.25 mm',
        pdfUrl: 'https://drive.google.com/file/d/xyz/view',
      );
      expect(
        v2Product.formattedDisplayName,
        'Royal Teak • 1012 (SF) • 8×4 • 1.25 mm',
      );

      const legacyProduct = Product(
        id: 'p2',
        manufacturerBusinessId: 'm1',
        name: 'Classic Oak',
        sku: 'OAK-01',
      );
      expect(legacyProduct.formattedDisplayName, 'Classic Oak • OAK-01');
    });

    test('ManufacturerOrderOffer parses multi-slab early payment discounts', () {
      final offer = ManufacturerOrderOffer.fromJson({
        'manufacturer_business_id': 'm1',
        'manufacturer_name': 'LaminateX',
        'is_enabled': true,
        'min_bill_amount': 50000,
        'slabs': [
          {'pay_within_days': 30, 'discount_percent': 10},
          {'pay_within_days': 40, 'discount_percent': 5},
          {'pay_within_days': 60, 'discount_percent': 3},
        ],
      });

      expect(offer.hasActiveOffers, isTrue);
      expect(offer.minBillAmount, 50000);
      expect(offer.slabs.length, 3);
      expect(offer.slabs.first.formattedDiscount, '10%');
    });

    test('OrderModel.canRoleAct enforces 4-tier single-owner actionability', () {
      final now = DateTime.utc(2026, 12, 19);

      final distOrder = OrderModel(
        id: 'o1',
        orderNumber: 'ORD-D-1',
        orderType: OrderType.distributor,
        manufacturerBusinessId: 'm1',
        distributorBusinessId: 'd1',
        placedByUserId: 'u-dist',
        status: OrderStatus.ordered,
        paymentStatus: PaymentStatus.notApplicable,
        createdAt: now,
      );
      expect(distOrder.canRoleAct(UserType.manufacturer), isTrue);
      expect(distOrder.canRoleAct(UserType.distributor), isFalse);
      expect(distOrder.canRoleAct(UserType.dealer), isFalse);

      final dealerOrder = OrderModel(
        id: 'o2',
        orderNumber: 'ORD-DL-1',
        orderType: OrderType.dealer,
        manufacturerBusinessId: 'm1',
        distributorBusinessId: 'd1',
        dealerBusinessId: 'dl1',
        placedByUserId: 'u-dl',
        status: OrderStatus.ordered,
        paymentStatus: PaymentStatus.notApplicable,
        createdAt: now,
      );
      expect(dealerOrder.canRoleAct(UserType.distributor), isTrue);
      expect(dealerOrder.canRoleAct(UserType.manufacturer), isFalse);
      expect(dealerOrder.canRoleAct(UserType.dealer), isFalse);

      final carpViaDealer = OrderModel(
        id: 'o3',
        orderNumber: 'ORD-C-1',
        orderType: OrderType.carpenter,
        manufacturerBusinessId: 'm1',
        distributorBusinessId: 'd1',
        dealerBusinessId: 'dl1',
        carpenterUserId: 'u-carp',
        placedByUserId: 'u-carp',
        status: OrderStatus.ordered,
        paymentStatus: PaymentStatus.notApplicable,
        createdAt: now,
      );
      expect(carpViaDealer.canRoleAct(UserType.dealer), isTrue);
      expect(carpViaDealer.canRoleAct(UserType.distributor), isFalse);
      expect(carpViaDealer.canRoleAct(UserType.manufacturer), isFalse);

      final carpDirect = OrderModel(
        id: 'o4',
        orderNumber: 'ORD-C-2',
        orderType: OrderType.carpenter,
        manufacturerBusinessId: 'm1',
        distributorBusinessId: 'd1',
        carpenterUserId: 'u-carp',
        placedByUserId: 'u-carp',
        status: OrderStatus.ordered,
        paymentStatus: PaymentStatus.notApplicable,
        createdAt: now,
      );
      expect(carpDirect.canRoleAct(UserType.distributor), isTrue);
      expect(carpDirect.canRoleAct(UserType.dealer), isFalse);
      expect(carpDirect.canRoleAct(UserType.manufacturer), isFalse);
    });
  });
}
