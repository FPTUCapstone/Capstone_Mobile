import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/my_post_trip_complaints_cubit.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/resources/post_trip_complaint_strings.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

StatusBadgeType _badgeType(String status) => switch (status) {
  'AwaitingTravelerResponse' ||
  'AwaitingStaffReview' ||
  'AwaitingStaffEvidence' => StatusBadgeType.warning,
  'AwaitingOperatorReconsideration' => StatusBadgeType.info,
  'Approved' || 'Resolved' => StatusBadgeType.success,
  _ => StatusBadgeType.neutral,
};

final class MyPostTripComplaintsPage extends StatelessWidget {
  const MyPostTripComplaintsPage({super.key});

  Future<void> _openProposal(BuildContext context, int complaintId) async {
    final cubit = context.read<MyPostTripComplaintsCubit>();
    await context.push(AppRoutes.partialRefundProposal(complaintId));
    if (context.mounted && !cubit.isClosed) {
      await cubit.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: const AppCoastalAppBar(
        title: PostTripComplaintStrings.myComplaints,
      ),
      body: BlocBuilder<MyPostTripComplaintsCubit, MyPostTripComplaintsState>(
        builder: (context, state) => switch (state.phase) {
          MyPostTripComplaintsPhase.loading => Center(
            child: CircularProgressIndicator(color: c.brandTeal),
          ),
          MyPostTripComplaintsPhase.failure => ErrorView(
            message: state.message ?? PostTripComplaintStrings.systemError,
            retryLabel: PostTripComplaintStrings.retry,
            onRetry: context.read<MyPostTripComplaintsCubit>().load,
          ),
          MyPostTripComplaintsPhase.ready when state.items.isEmpty =>
            const AppEmptyState(
              icon: Icons.assignment_turned_in_outlined,
              title: 'Chưa có khiếu nại nào.',
            ),
          MyPostTripComplaintsPhase.ready => ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: state.items.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              final item = state.items[index];
              final showEntry =
                  PostTripComplaintStrings.hasPartialRefundProposalEntry(
                    item.status,
                  );
              final needsAction =
                  PostTripComplaintStrings.needsTravelerProposalAction(
                    item.status,
                  );
              return AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(TripMateRadius.lg),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.xs,
                          AppSpacing.sm,
                          AppSpacing.xs,
                        ),
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: c.tealSoftContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.report_gmailerrorred_outlined,
                            size: 20,
                            color: c.brandTeal,
                          ),
                        ),
                        title: Text(
                          item.tourTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(
                              item.bookingCode,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            StatusBadge(
                              label: PostTripComplaintStrings.statusLabel(
                                item.status,
                              ),
                              type: _badgeType(item.status),
                            ),
                          ],
                        ),
                        trailing: Icon(Icons.chevron_right, color: c.textMuted),
                        onTap: () => context.push(
                          AppRoutes.postTripComplaint(item.bookingId),
                        ),
                      ),
                    ),
                    if (showEntry) ...[
                      Divider(height: 1, color: c.borderSubtle),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: SizedBox(
                          height: 44,
                          child: needsAction
                              ? FilledButton(
                                  key: Key(
                                    'complaint_proposal_entry_${item.complaintId}',
                                  ),
                                  onPressed: () =>
                                      _openProposal(context, item.complaintId),
                                  child: const Text(
                                    PostTripComplaintStrings
                                        .reviewRefundProposal,
                                  ),
                                )
                              : OutlinedButton(
                                  key: Key(
                                    'complaint_proposal_entry_${item.complaintId}',
                                  ),
                                  onPressed: () =>
                                      _openProposal(context, item.complaintId),
                                  child: const Text(
                                    PostTripComplaintStrings.viewRefundProposal,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        },
      ),
    );
  }
}
