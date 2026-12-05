import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_cubit.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_state.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

/// UC-70 Synchronisation & Result Screen (SRS §3.10.3: Figure 100 & 101).
class OfflineSyncPage extends StatefulWidget {
  const OfflineSyncPage({
    this.cubit,
    this.onViewTrip,
    this.onSignInAgain,
    super.key,
  });

  final OfflineSyncCubit? cubit;
  final ValueChanged<int>? onViewTrip;
  final VoidCallback? onSignInAgain;

  @override
  State<OfflineSyncPage> createState() => _OfflineSyncPageState();
}

class _OfflineSyncPageState extends State<OfflineSyncPage> {
  OfflineSyncCubit? get _cubit =>
      widget.cubit ?? locateOptional<OfflineSyncCubit>();

  @override
  void initState() {
    super.initState();
    final cubit = _cubit;
    if (cubit != null) {
      unawaited(cubit.reload());
    }
  }

  void _handleViewTrip(int itineraryId) {
    final callback = widget.onViewTrip;
    if (callback != null) {
      callback(itineraryId);
      return;
    }
    context.push(AppRoutes.activeTripLive(itineraryId));
  }

  void _handleSignInAgain() {
    final callback = widget.onSignInAgain;
    if (callback != null) {
      callback();
      return;
    }
    context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final cubit = _cubit;
    if (cubit == null) {
      return Scaffold(
        backgroundColor: c.canvas,
        appBar: const AppCoastalAppBar(title: OfflineSyncVi.screenTitle),
        body: const AppEmptyState(
          icon: Icons.sync_disabled_outlined,
          title: OfflineSyncVi.msg128Empty,
        ),
      );
    }

    return BlocConsumer<OfflineSyncCubit, OfflineSyncState>(
      bloc: cubit,
      listenWhen: (prev, curr) =>
          prev.toast != curr.toast && curr.toast != null,
      listener: (context, state) {
        final toast = state.toast!;
        final bg = switch (toast.type) {
          OfflineSyncToastType.success => c.success,
          OfflineSyncToastType.warning => c.warning,
          OfflineSyncToastType.error => c.error,
          OfflineSyncToastType.info => c.textPrimary,
        };
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(toast.message),
              backgroundColor: bg,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              duration: Duration(
                seconds: toast.type == OfflineSyncToastType.error ? 6 : 4,
              ),
            ),
          );
      },
      builder: (context, state) {
        final unacked = state.unacknowledgedConflicts;
        final isEmpty =
            !state.isSyncing &&
            !state.hasPending &&
            unacked.isEmpty &&
            !state.hasRejected &&
            state.lastSummary == null &&
            state.errorMessage == null;

        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppCoastalAppBar(
            title: OfflineSyncVi.screenTitle,
            actions: [
              IconButton(
                tooltip: 'Làm mới',
                onPressed: state.isSyncing
                    ? null
                    : () => unawaited(cubit.reload()),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: RefreshIndicator(
            color: c.brandTeal,
            onRefresh: cubit.reload,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                _StatusHeaderCard(
                  state: state,
                  onSyncNow: () => unawaited(cubit.syncNow()),
                  onLater: cubit.postponeSync,
                  onSignInAgain: _handleSignInAgain,
                ),
                const SizedBox(height: AppSpacing.md),
                if (state.isSyncing) ...[
                  _ProgressCard(state: state),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (state.errorMessage case final error?) ...[
                  _InlineNoticeBox(
                    icon: Icons.error_outline_rounded,
                    message: error,
                    isError: true,
                    actionLabel: state.requiresReAuth
                        ? OfflineSyncVi.signInAgain
                        : state.canRetryFailed
                        ? OfflineSyncVi.retryFailed
                        : null,
                    onAction: state.requiresReAuth
                        ? _handleSignInAgain
                        : state.canRetryFailed
                        ? () => unawaited(cubit.syncNow())
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (state.hasRejected) ...[
                  _InlineNoticeBox(
                    icon: Icons.warning_amber_rounded,
                    message: OfflineSyncVi.msg156Rejected(state.rejectedCount),
                    isError: false,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (state.lastSummary case final summary?) ...[
                  _ResultSummaryCard(
                    summary: summary,
                    syncedAtUtc: state.lastSyncedAtUtc,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: AppEmptyState(
                      icon: Icons.cloud_done_outlined,
                      title: OfflineSyncVi.msg128Empty,
                      message:
                          'Khi bạn ghi nhận điểm dừng hoặc GPS lúc ngoại tuyến, '
                          'bản ghi sẽ xuất hiện tại đây để đồng bộ tự động.',
                    ),
                  ),
                if (unacked.isNotEmpty) ...[
                  _SectionHeader(
                    title: 'Xung đột đã xử lý (${unacked.length})',
                    actionLabel: unacked.length > 1
                        ? OfflineSyncVi.acknowledgeAll
                        : null,
                    onAction: unacked.length > 1
                        ? () => unawaited(cubit.acknowledgeAllConflicts())
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final conflict in unacked) ...[
                    _ConflictCard(
                      conflict: conflict,
                      isAcknowledging: state.acknowledgingConflictIds.contains(
                        conflict.conflictId,
                      ),
                      onAcknowledge: () =>
                          unawaited(cubit.acknowledgeConflict(conflict)),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                ],
                if (state.hasRejected) ...[
                  _SectionHeader(
                    title: 'Bản ghi bị từ chối (${state.rejectedCount})',
                    actionLabel: state.rejectedCount > 1
                        ? OfflineSyncVi.clearAllRejected
                        : null,
                    onAction: state.rejectedCount > 1
                        ? () => unawaited(cubit.clearAllRejectedRecords())
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final rejected in state.rejectedRecords) ...[
                    _RejectedRecordCard(
                      rejected: rejected,
                      onDismiss: () => unawaited(
                        cubit.dismissRejectedRecord(
                          rejected.record.clientRecordId,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                ],
                if (state.hasPending) ...[
                  _PendingQueueCard(records: state.pendingRecords),
                  const SizedBox(height: AppSpacing.md),
                ],
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: c.surfaceCard,
                border: Border(top: BorderSide(color: c.borderSubtle)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (state.canRetryFailed && state.hasPending)
                    FilledButton.icon(
                      onPressed: state.isSyncing
                          ? null
                          : () => unawaited(cubit.syncNow()),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text(OfflineSyncVi.retryFailed),
                    ),
                  if (state.primaryItineraryId case final itineraryId?)
                    OutlinedButton.icon(
                      onPressed: () => _handleViewTrip(itineraryId),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text(OfflineSyncVi.viewTrip),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text(OfflineSyncVi.dismiss),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusHeaderCard extends StatelessWidget {
  const _StatusHeaderCard({
    required this.state,
    required this.onSyncNow,
    required this.onLater,
    required this.onSignInAgain,
  });

  final OfflineSyncState state;
  final VoidCallback onSyncNow;
  final VoidCallback onLater;
  final VoidCallback onSignInAgain;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final budgetText =
        'Bộ nhớ hàng đợi: ${OfflineSyncVi.formatBytes(state.storageBytes)} / '
        '${OfflineSyncVi.formatBytes(OfflineSyncQueueRepository.maxOfflineBudgetBytes)}';
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.tealSoftContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  state.isOnline
                      ? Icons.cloud_sync_outlined
                      : Icons.cloud_off_rounded,
                  color: c.brandTeal,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.hasPending
                          ? '${state.pendingCount} bản ghi đang chờ đồng bộ'
                          : 'Không có bản ghi chờ tải lên',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFont,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      budgetText,
                      style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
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
          if (state.lastSyncedAtUtc case final syncedAt?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Lần đồng bộ gần nhất: ${OfflineSyncVi.formatHoChiMinh(syncedAt)}',
              style: TextStyle(fontSize: 12, color: c.textMuted),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: state.isSyncing || !state.isOnline
                    ? null
                    : onSyncNow,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text(OfflineSyncVi.syncNow),
              ),
              if (state.hasPending)
                OutlinedButton(
                  onPressed: state.isBannerPostponed ? null : onLater,
                  child: const Text(OfflineSyncVi.later),
                ),
              if (state.requiresReAuth)
                FilledButton.tonal(
                  onPressed: onSignInAgain,
                  child: const Text(OfflineSyncVi.signInAgain),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.state});

  final OfflineSyncState state;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final total = state.uploadedCount + state.remainingCount;
    final value = total > 0
        ? (state.uploadedCount / total).clamp(0.0, 1.0)
        : null;
    final mins = state.elapsed.inMinutes.toString().padLeft(2, '0');
    final secs = (state.elapsed.inSeconds % 60).toString().padLeft(2, '0');

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            OfflineSyncVi.syncingLabel,
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 7,
              color: c.brandTeal,
              backgroundColor: c.tealSoftContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text(
                'Đã tải lên: ${state.uploadedCount}',
                style: TextStyle(fontSize: 12.5, color: c.textSecondary),
              ),
              Text(
                'Còn lại: ${state.remainingCount}',
                style: TextStyle(fontSize: 12.5, color: c.textSecondary),
              ),
              Text(
                'Thời gian: $mins:$secs',
                style: TextStyle(fontSize: 12.5, color: c.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResultSummaryCard extends StatelessWidget {
  const _ResultSummaryCard({required this.summary, required this.syncedAtUtc});

  final OfflineSyncSummary summary;
  final DateTime? syncedAtUtc;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kết quả đồng bộ',
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  label: 'Đã đồng bộ',
                  value: '${summary.syncedCount}',
                  color: c.success,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _SummaryMetric(
                  label: 'Xung đột',
                  value: '${summary.conflicts}',
                  color: c.warning,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _SummaryMetric(
                  label: 'Bị từ chối',
                  value: '${summary.rejected}',
                  color: c.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    required this.conflict,
    required this.isAcknowledging,
    required this.onAcknowledge,
  });

  final OfflineSyncConflict conflict;
  final bool isAcknowledging;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final title = conflict.stopName?.isNotEmpty == true
        ? conflict.stopName!
        : conflict.itemId != null
        ? 'Điểm dừng #${conflict.itemId}'
        : OfflineSyncVi.recordTypeLabel(conflict.type, conflict.rawType);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: AppTypography.displayFont,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const StatusBadge(
                label: 'Áp dụng máy chủ',
                type: StatusBadgeType.warning,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Trường xung đột: ${OfflineSyncVi.fieldLabel(conflict.field)}',
            style: TextStyle(fontSize: 12.5, color: c.textSecondary),
          ),
          if (conflict.capturedAtUtc case final capturedAt?) ...[
            const SizedBox(height: 2),
            Text(
              'Ghi nhận lúc: ${OfflineSyncVi.formatHoChiMinh(capturedAt)}',
              style: TextStyle(fontSize: 12, color: c.textMuted),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          _ValueRow(
            label: 'Giá trị cục bộ',
            value: OfflineSyncVi.itemStatusValueLabel(conflict.localValue),
          ),
          _ValueRow(
            label: 'Giá trị máy chủ',
            value: OfflineSyncVi.itemStatusValueLabel(conflict.serverValue),
          ),
          _ValueRow(
            label: 'Giá trị đã áp dụng',
            value: OfflineSyncVi.itemStatusValueLabel(conflict.appliedValue),
            highlight: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: isAcknowledging ? null : onAcknowledge,
              child: isAcknowledging
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(OfflineSyncVi.acknowledge),
            ),
          ),
        ],
      ),
    );
  }
}

class _RejectedRecordCard extends StatelessWidget {
  const _RejectedRecordCard({required this.rejected, required this.onDismiss});

  final RejectedOfflineRecord rejected;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final record = rejected.record;
    final title = record.stopName?.isNotEmpty == true
        ? record.stopName!
        : OfflineSyncVi.recordTypeLabel(record.type);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: AppTypography.displayFont,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const StatusBadge(
                label: 'Bị từ chối',
                type: StatusBadgeType.error,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${OfflineSyncVi.recordTypeLabel(record.type)} · '
            '${OfflineSyncVi.formatHoChiMinh(record.capturedAtUtc)}',
            style: TextStyle(fontSize: 12, color: c.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            OfflineSyncVi.reasonCodeMessage(rejected.reasonCode),
            style: TextStyle(
              fontSize: 13,
              color: c.error,
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onDismiss,
              style: TextButton.styleFrom(foregroundColor: c.textSecondary),
              child: const Text(OfflineSyncVi.clearRejected),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingQueueCard extends StatelessWidget {
  const _PendingQueueCard({required this.records});

  final List<OfflineSyncRecord> records;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final gpsCount = records
        .where((r) => r.type == OfflineSyncRecordType.gpsPoint)
        .length;
    final stateEvents = records
        .where((r) => r.type != OfflineSyncRecordType.gpsPoint)
        .toList(growable: false);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hàng đợi chờ tải lên (${records.length})',
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (gpsCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '• $gpsCount điểm tọa độ GPS ngoại tuyến',
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
            ),
          for (final event in stateEvents.take(10))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• ${OfflineSyncVi.recordTypeLabel(event.type)}'
                '${event.stopName != null ? ': ${event.stopName}' : ''}'
                ' (${OfflineSyncVi.formatHoChiMinh(event.capturedAtUtc)})',
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
            ),
          if (stateEvents.length > 10)
            Text(
              '… và ${stateEvents.length - 10} sự kiện chuyến đi khác',
              style: TextStyle(fontSize: 12.5, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}

class _InlineNoticeBox extends StatelessWidget {
  const _InlineNoticeBox({
    required this.icon,
    required this.message,
    required this.isError,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final bg = isError ? c.errorContainer : c.warningContainer;
    final accent = isError ? c.error : c.warning;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TripMateRadius.lg),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: AppSpacing.xs),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                color: highlight ? c.brandTeal : c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
