import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/operator_post_trip_complaint.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/operator_post_trip_complaints_cubit.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';

/// UC-69: Tour Operator Post-Trip Complaint Review & Response screen.
final class OperatorPostTripComplaintsPage extends StatelessWidget {
  const OperatorPostTripComplaintsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.brandTeal,
        foregroundColor: Colors.white,
        title: const Text('Khiếu nại sau chuyến đi'),
      ),
      body:
          BlocBuilder<
            OperatorPostTripComplaintsCubit,
            OperatorPostTripComplaintsState
          >(
            builder: (context, state) {
              final cubit = context.read<OperatorPostTripComplaintsCubit>();
              return RefreshIndicator(
                color: c.brandTeal,
                onRefresh: () => cubit.load(statusFilter: state.statusFilter),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    if (state.feedback != null) ...[
                      Text(
                        state.feedback!,
                        style: TextStyle(
                          color: c.brandTeal,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (state.error != null) ...[
                      Text(
                        state.error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (state.loading)
                      Center(
                        child: CircularProgressIndicator(color: c.brandTeal),
                      )
                    else if (state.items.isEmpty)
                      const AppEmptyState(
                        icon: Icons.support_agent_outlined,
                        title: 'Không có khiếu nại sau chuyến đi nào.',
                      )
                    else
                      for (final item in state.items) ...[
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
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
                              const SizedBox(height: 4),
                              Text(
                                item.tourTitle,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: c.textPrimary,
                                ),
                              ),
                              Text(
                                'Lý do: ${item.reasonCategory} · Tối đa hoàn: ${item.refundableAmount} ₫',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: c.textSecondary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              FilledButton.tonal(
                                onPressed: state.submitting
                                    ? null
                                    : () => _openDetailSheet(
                                        context,
                                        cubit,
                                        item,
                                      ),
                                child: const Text('Xem & Phản hồi'),
                              ),
                            ],
                          ),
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
    OperatorPostTripComplaintsCubit cubit,
    OperatorPostTripComplaintItem item,
  ) async {
    final detail = await cubit.openDetail(item.complaintId);
    if (detail == null || !context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Khiếu nại #${detail.complaintId} · ${detail.bookingCode}',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text('Tour: ${detail.tourTitle}'),
            Text('Trạng thái: ${detail.status}'),
            Text('Nhóm lý do: ${detail.reasonCategory}'),
            const SizedBox(height: 6),
            Text(detail.reasonDetail),
            const SizedBox(height: 6),
            Text('Mức hoàn tối đa: ${detail.refundableAmount} ₫'),
            Text('Bằng chứng đính kèm: ${detail.evidence.length} tệp'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (detail.canPerform(
                  OperatorComplaintResponseAction.acceptFullRefund,
                ))
                  FilledButton(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await cubit.respond(
                        complaintId: detail.complaintId,
                        action:
                            OperatorComplaintResponseAction.acceptFullRefund,
                      );
                    },
                    child: const Text('Chấp nhận hoàn 100%'),
                  ),
                if (detail.canPerform(
                  OperatorComplaintResponseAction.proposePartialRefund,
                ))
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _openPartialRefundDialog(context, cubit, detail);
                    },
                    child: const Text('Đề xuất hoàn một phần'),
                  ),
                if (detail.canPerform(OperatorComplaintResponseAction.reject))
                  TextButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _openRejectDialog(context, cubit, detail);
                    },
                    child: const Text('Từ chối khiếu nại'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPartialRefundDialog(
    BuildContext context,
    OperatorPostTripComplaintsCubit cubit,
    OperatorPostTripComplaintDetail detail,
  ) async {
    final amountController = TextEditingController();
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đề xuất hoàn một phần'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText:
                    'Số tiền đề xuất (tối đa ${detail.refundableAmount})',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(labelText: 'Lý do đề xuất'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Gửi đề xuất'),
          ),
        ],
      ),
    );
    final amount = num.tryParse(amountController.text.trim());
    final reason = reasonController.text.trim();
    amountController.dispose();
    reasonController.dispose();
    if (confirmed == true && amount != null && amount > 0) {
      await cubit.respond(
        complaintId: detail.complaintId,
        action: OperatorComplaintResponseAction.proposePartialRefund,
        proposedRefundAmount: amount,
        proposalReason: reason,
      );
    }
  }

  Future<void> _openRejectDialog(
    BuildContext context,
    OperatorPostTripComplaintsCubit cubit,
    OperatorPostTripComplaintDetail detail,
  ) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Từ chối khiếu nại'),
        content: TextField(
          controller: reasonController,
          decoration: const InputDecoration(labelText: 'Lý do từ chối'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(reasonController.text.trim()),
            child: const Text('Xác nhận từ chối'),
          ),
        ],
      ),
    );
    reasonController.dispose();
    if (reason != null && reason.isNotEmpty) {
      await cubit.respond(
        complaintId: detail.complaintId,
        action: OperatorComplaintResponseAction.reject,
        rejectionReason: reason,
      );
    }
  }
}
