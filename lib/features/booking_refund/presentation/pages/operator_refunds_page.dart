import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/booking_refund/domain/entities/operator_refund.dart';
import 'package:trip_mate_mobile/features/booking_refund/presentation/cubit/operator_refunds_cubit.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';

/// UC-42 (Screen #90): Tour Operator Booking Refund Confirmation & Partner Return.
final class OperatorRefundsPage extends StatelessWidget {
  const OperatorRefundsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.brandTeal,
        foregroundColor: Colors.white,
        title: const Text('Xác nhận hoàn tiền'),
      ),
      body: BlocBuilder<OperatorRefundsCubit, OperatorRefundsState>(
        builder: (context, state) {
          final cubit = context.read<OperatorRefundsCubit>();
          return RefreshIndicator(
            color: c.brandTeal,
            onRefresh: () => cubit.load(statusFilter: state.statusFilter),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FilterChip(
                      label: 'Tất cả',
                      selected: state.statusFilter == null,
                      onTap: () => cubit.load(),
                    ),
                    _FilterChip(
                      label: 'Chờ xác nhận',
                      selected:
                          state.statusFilter == 'PendingOperatorConfirmation',
                      onTap: () => cubit.load(
                        statusFilter: 'PendingOperatorConfirmation',
                      ),
                    ),
                    _FilterChip(
                      label: 'Chờ chuyển hoàn',
                      selected: state.statusFilter == 'AwaitingPartnerReturn',
                      onTap: () =>
                          cubit.load(statusFilter: 'AwaitingPartnerReturn'),
                    ),
                  ],
                ),
                if (state.feedback != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    state.feedback!,
                    style: TextStyle(
                      color: c.brandTeal,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (state.error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(state.error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: AppSpacing.md),
                if (state.loading)
                  Center(child: CircularProgressIndicator(color: c.brandTeal))
                else if (state.items.isEmpty)
                  const AppEmptyState(
                    icon: Icons.payments_outlined,
                    title: 'Không có yêu cầu hoàn tiền nào.',
                  )
                else
                  for (final item in state.items) ...[
                    _RefundCard(
                      item: item,
                      busy: state.submitting,
                      onOpenDetail: () =>
                          _openDetailSheet(context, cubit, item),
                      onConfirm: () => cubit.confirmRefund(item.refundId),
                      onReportReturn: () =>
                          _openReturnDialog(context, cubit, item.refundId),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openDetailSheet(
    BuildContext context,
    OperatorRefundsCubit cubit,
    OperatorRefundListItem item,
  ) async {
    final detail = await cubit.openDetail(item.refundId);
    if (detail == null || !context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hoàn tiền #${detail.refundId} · ${detail.bookingCode}',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text('Tour: ${detail.tourName} (${detail.departureDate})'),
            Text('Trạng thái: ${detail.status}'),
            Text('Số tiền hoàn: ${detail.refundAmount} ₫'),
            Text('Phần đối tác hoàn lại: ${detail.operatorReturnShare} ₫'),
            Text('Nội dung chuyển khoản: ${detail.referenceCode}'),
            if (detail.returnReference != null)
              Text('Mã giao dịch đã báo: ${detail.returnReference}'),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Đóng'),
                ),
                if (detail.canConfirm)
                  FilledButton(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await cubit.confirmRefund(detail.refundId);
                    },
                    child: const Text('Xác nhận hoàn tiền'),
                  ),
                if (detail.canReportReturn)
                  FilledButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _openReturnDialog(context, cubit, detail.refundId);
                    },
                    child: const Text('Báo đã chuyển hoàn'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReturnDialog(
    BuildContext context,
    OperatorRefundsCubit cubit,
    int refundId,
  ) async {
    final reference = await showDialog<String>(
      context: context,
      builder: (_) => const _ReportReturnDialog(),
    );
    if (reference != null && reference.isNotEmpty) {
      await cubit.reportReturn(refundId, reference);
    }
  }
}

final class _ReportReturnDialog extends StatefulWidget {
  const _ReportReturnDialog();

  @override
  State<_ReportReturnDialog> createState() => _ReportReturnDialogState();
}

final class _ReportReturnDialogState extends State<_ReportReturnDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Báo cáo đã chuyển hoàn'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          labelText: 'Mã giao dịch ngân hàng',
          hintText: 'VD: VCB-20261210-001',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Gửi xác nhận'),
        ),
      ],
    );
  }
}

final class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

final class _RefundCard extends StatelessWidget {
  const _RefundCard({
    required this.item,
    required this.busy,
    required this.onOpenDetail,
    required this.onConfirm,
    required this.onReportReturn,
  });

  final OperatorRefundListItem item;
  final bool busy;
  final VoidCallback onOpenDetail;
  final VoidCallback onConfirm;
  final VoidCallback onReportReturn;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                item.bookingCode,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              Text(
                item.status,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.brandTeal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Số tiền hoàn: ${item.amount} ₫',
            style: TextStyle(fontSize: 13.5, color: c.textSecondary),
          ),
          if (item.operatorReturnShare != null)
            Text(
              'Phần đối tác hoàn lại: ${item.operatorReturnShare} ₫',
              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
            ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: onOpenDetail,
                child: const Text('Chi tiết'),
              ),
              if (item.canConfirm)
                FilledButton(
                  onPressed: busy ? null : onConfirm,
                  child: const Text('Xác nhận hoàn tiền'),
                ),
              if (item.canReportReturn)
                FilledButton(
                  onPressed: busy ? null : onReportReturn,
                  child: const Text('Báo đã chuyển hoàn'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
