import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/models/business.dart';

class ManufacturerOfferBannerCard extends StatelessWidget {
  const ManufacturerOfferBannerCard({
    super.key,
    required this.offers,
    this.compact = false,
  });

  final List<ManufacturerOrderOffer> offers;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final activeOffers = offers.where((o) => o.hasActiveOffers).toList();
    if (activeOffers.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final inrFmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );

    return Card(
      color: colorScheme.tertiaryContainer.withValues(alpha: 0.55),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: colorScheme.tertiary.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.local_offer_outlined,
                  size: 18,
                  color: colorScheme.onTertiaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Early Payment Order Discount Offers',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < activeOffers.length; i++) ...[
              if (i > 0) const Divider(height: 16),
              if (activeOffers.length > 1 ||
                  (activeOffers[i].manufacturerName != null &&
                      activeOffers[i].manufacturerName!.isNotEmpty)) ...[
                Text(
                  activeOffers[i].manufacturerName ?? 'Manufacturer',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onTertiaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              if (activeOffers[i].minBillAmount > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Applicable when bill exceeds ${inrFmt.format(activeOffers[i].minBillAmount)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final slab in activeOffers[i].slabs)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: colorScheme.tertiary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        'Pay in ${slab.payWithinDays} days → ${slab.formattedDiscount} off',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
