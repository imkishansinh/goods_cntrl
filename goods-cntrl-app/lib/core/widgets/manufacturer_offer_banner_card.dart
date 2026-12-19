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
      margin: EdgeInsets.zero,
      color: colorScheme.tertiaryContainer.withValues(alpha: 0.5),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: colorScheme.tertiary.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 8 : 9,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.local_offer_outlined,
                  size: 15,
                  color: colorScheme.onTertiaryContainer,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    activeOffers.length == 1 && activeOffers.first.minBillAmount > 0
                        ? 'Early Pay Discount • Min ${inrFmt.format(activeOffers.first.minBillAmount)}'
                        : 'Early Pay Discounts',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < activeOffers.length; i++) ...[
              if (i > 0) const Divider(height: 12),
              if (activeOffers.length > 1) ...[
                Text(
                  [
                    activeOffers[i].manufacturerName ?? 'Manufacturer',
                    if (activeOffers[i].minBillAmount > 0)
                      'Min ${inrFmt.format(activeOffers[i].minBillAmount)}',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onTertiaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final slab in activeOffers[i].slabs)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colorScheme.tertiary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        '≤${slab.payWithinDays}d • ${slab.formattedDiscount} off',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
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
