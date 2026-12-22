import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_terms.dart';

/// TM-253 (D2, D3): TripMate's table is the cancellation policy the traveler
/// relies on. The provider's own text is only a note and never changes the refund.
class ServiceCancellationTerms extends StatelessWidget {
  const ServiceCancellationTerms({
    required this.rule,
    this.providerNote,
    super.key,
  });

  final ServiceCancellationRule rule;
  final String? providerNote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = providerNote?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Chính sách hủy của TripMate', style: theme.textTheme.titleSmall),
        for (final line in cancellationRuleLines(rule))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('• $line'),
          ),
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Lưu ý từ đối tác', style: theme.textTheme.titleSmall),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(note),
          ),
          Text(
            'Lưu ý này không thay đổi mức hoàn tiền ở trên.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
