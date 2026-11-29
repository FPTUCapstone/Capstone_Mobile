import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_cubit.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_state.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

/// UC-70 Synchronisation banner shown in [TravelerShellPage] and
/// [ActiveTripPage] whenever offline trip records, sync progress, conflicts, or
/// rejected records require the Traveler's visibility.
class OfflineSyncBanner extends StatelessWidget {
  const OfflineSyncBanner({
    required this.cubit,
    required this.onOpenDetails,
    this.margin = const EdgeInsets.fromLTRB(
      AppSpacing.sm,
      AppSpacing.xs,
      AppSpacing.sm,
      AppSpacing.xs,
    ),
    super.key,
  });

  final OfflineSyncCubit cubit;
  final VoidCallback onOpenDetails;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OfflineSyncCubit, OfflineSyncState>(
      bloc: cubit,
      builder: (context, state) {
        if (!state.shouldShowBanner) return const SizedBox.shrink();
        final c = context.tmColors;
        final isError =
            state.requiresReAuth ||
            (state.status == OfflineSyncStatus.error && state.canRetryFailed);
        final isWarning =
            !isError &&
            (state.hasUnacknowledgedConflicts ||
                state.hasRejected ||
                !state.isOnline);
        final bgColor = isError
            ? c.errorContainer
            : isWarning
            ? c.warningContainer
            : c.tealSoftContainer;
        final accentColor = isError
            ? c.error
            : isWarning
            ? c.warning
            : c.brandTeal;

        final total = state.uploadedCount + state.remainingCount;
        final progressValue = state.isSyncing && total > 0
            ? (state.uploadedCount / total).clamp(0.0, 1.0)
            : null;

        return Padding(
          padding: margin,
          child: Material(
            color: bgColor,
            borderRadius: BorderRadius.circular(TripMateRadius.lg),
            child: InkWell(
              key: const Key('offline_sync_banner_card'),
              borderRadius: BorderRadius.circular(TripMateRadius.lg),
              onTap: onOpenDetails,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(TripMateRadius.lg),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          state.isSyncing
                              ? Icons.sync_rounded
                              : state.isOnline
                              ? Icons.cloud_upload_outlined
                              : Icons.cloud_off_rounded,
                          size: 20,
                          color: accentColor,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            _headline(state),
                            style: TextStyle(
                              fontFamily: AppTypography.displayFont,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        StatusBadge(
                          label: state.isOnline
                              ? OfflineSyncVi.onlineLabel
                              : OfflineSyncVi.offlineLabel,
                          type: state.isOnline
                              ? StatusBadgeType.success
                              : StatusBadgeType.warning,
                        ),
                      ],
                    ),
                    if (state.isSyncing) ...[
                      const SizedBox(height: AppSpacing.xs),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progressValue,
                          minHeight: 5,
                          color: c.brandTeal,
                          backgroundColor: c.surfaceCard,
                        ),
                      ),
                    ],
                    if (_subtitle(state) case final subtitle?) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (state.hasPending && !state.isSyncing)
                          FilledButton.tonal(
                            onPressed: state.isOnline
                                ? () => unawaited(cubit.syncNow())
                                : null,
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            child: Text(
                              state.canRetryFailed
                                  ? OfflineSyncVi.retryFailed
                                  : OfflineSyncVi.syncNow,
                            ),
                          ),
                        if (state.hasPending && !state.isBannerPostponed)
                          TextButton(
                            onPressed: cubit.postponeSync,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: c.textSecondary,
                            ),
                            child: const Text(OfflineSyncVi.later),
                          ),
                        TextButton(
                          onPressed: onOpenDetails,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: accentColor,
                          ),
                          child: const Text('Xem chi tiết'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static String _headline(OfflineSyncState state) {
    if (state.isSyncing) return OfflineSyncVi.syncingLabel;
    if (state.requiresReAuth) return 'Cần đăng nhập lại để đồng bộ';
    if (state.hasPending) {
      return state.isOnline
          ? OfflineSyncVi.bannerPendingOnline(state.pendingCount)
          : OfflineSyncVi.bannerPendingOffline(state.pendingCount);
    }
    if (state.hasUnacknowledgedConflicts) {
      return OfflineSyncVi.bannerConflictsOnly(
        state.unacknowledgedConflicts.length,
      );
    }
    if (state.hasRejected) {
      return OfflineSyncVi.bannerRejectedOnly(state.rejectedCount);
    }
    return OfflineSyncVi.screenTitle;
  }

  static String? _subtitle(OfflineSyncState state) {
    if (state.isSyncing) {
      return 'Đã tải ${state.uploadedCount} · Còn lại ${state.remainingCount} bản ghi';
    }
    if (state.errorMessage != null) return state.errorMessage;
    if (state.isBannerPostponed && state.hasPending) {
      return OfflineSyncVi.postponedHint;
    }
    if (state.hasUnacknowledgedConflicts && state.hasPending) {
      return '${state.unacknowledgedConflicts.length} xung đột đang chờ bạn xác nhận.';
    }
    return null;
  }
}
