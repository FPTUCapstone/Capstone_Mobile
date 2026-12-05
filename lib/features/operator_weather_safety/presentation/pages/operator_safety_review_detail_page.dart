import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/features/emergency_tour/resources/emergency_copy_vi.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/domain/entities/emergency_decision.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/domain/entities/weather_safety_review.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/operator_safety_review_detail_cubit.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/operator_safety_review_detail_state.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/widgets/safety_review_status_badge.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/resources/operator_weather_safety_vi.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/app_section_card.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';
import 'package:trip_mate_mobile/shared/widgets/loading_indicator.dart';

typedef _Strings = OperatorWeatherSafetyStringsVi;

class OperatorSafetyReviewDetailPage extends StatefulWidget {
  const OperatorSafetyReviewDetailPage({this.onChanged, super.key});

  /// The server state changed here, so the shared inbox should refresh.
  final VoidCallback? onChanged;

  @override
  State<OperatorSafetyReviewDetailPage> createState() =>
      _OperatorSafetyReviewDetailPageState();
}

class _OperatorSafetyReviewDetailPageState
    extends State<OperatorSafetyReviewDetailPage>
    with WidgetsBindingObserver {
  final _instructions = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(context.read<OperatorSafetyReviewDetailCubit>().load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _openDecision(WeatherSafetyReview review) async {
    final cubit = context.read<OperatorSafetyReviewDetailCubit>();
    await context.push(
      AppRoutes.operatorEmergencyDecisionPath(
        tourId: review.tourId,
        scheduleId: review.tourScheduleId,
      ),
    );
    if (!mounted) return;
    await cubit.load();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: const AppCoastalAppBar(title: _Strings.reviewTitle),
      body:
          BlocConsumer<
            OperatorSafetyReviewDetailCubit,
            OperatorSafetyReviewDetailState
          >(
            listenWhen: (previous, current) =>
                previous.isAcknowledging && !current.isAcknowledging,
            listener: (_, state) {
              if (state.actionFailure == null) widget.onChanged?.call();
            },
            builder: (context, state) => switch (state.status) {
              OperatorSafetyReviewDetailStatus.loading =>
                const LoadingIndicator(),
              OperatorSafetyReviewDetailStatus.notFound => const AppEmptyState(
                title: _Strings.reviewNotFound,
                message: _Strings.reviewNotFoundMessage,
                icon: Icons.search_off_rounded,
              ),
              OperatorSafetyReviewDetailStatus.failure => ErrorView(
                retryLabel: _Strings.retry,
                message: state.failure?.viMessage ?? _Strings.loadFailed,
                onRetry: context.read<OperatorSafetyReviewDetailCubit>().load,
              ),
              OperatorSafetyReviewDetailStatus.ready => _content(
                context,
                state,
              ),
            },
          ),
    );
  }

  Widget _content(BuildContext context, OperatorSafetyReviewDetailState state) {
    final c = context.tmColors;
    final review = state.review!;
    final cubit = context.read<OperatorSafetyReviewDetailCubit>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              borderRadius: 16,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.tealSoftContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.borderSubtle),
                        ),
                        child: Text(
                          '#${review.id} · Lịch #${review.tourScheduleId}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                            color: c.brandTeal,
                          ),
                        ),
                      ),
                      SafetyReviewStatusBadge(status: review.status),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    review.tourTitle,
                    style: TextStyle(
                      fontFamily: AppTypography.displayFont,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${departureStatusLabel(review.scheduleStatus)} · ${TripFormatters.formatVietnamDateTime(review.scheduleStartAtUtc)}',
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                ],
              ),
            ),
            if (state.isStale) ...[
              const SizedBox(height: AppSpacing.sm),
              const AppAlert(
                message: _Strings.staleReview,
                type: AppAlertType.warning,
              ),
            ],
            if (review.isWithdrawn) ...[
              const SizedBox(height: AppSpacing.sm),
              const AppAlert(message: _Strings.withdrawn),
            ],
            const SizedBox(height: AppSpacing.md),
            _Section(
              icon: Icons.thunderstorm_outlined,
              title: _Strings.sectionWeather,
              rows: {
                _Strings.eventType: _Strings.eventTypeLabel(review.eventType),
                _Strings.severity: severityLabel(review.severity),
                _Strings.description: review.description,
                _Strings.authority: review.originalAuthority,
                _Strings.riskLevel: review.officialRiskLevel != null
                    ? 'Cấp ${review.officialRiskLevel}'
                    : null,
                _Strings.directive: _Strings.directiveLabel(
                  review.verifiedDirective,
                ),
                _Strings.affectedArea: review.affectedAreaSummary,
                _Strings.validFrom: _date(review.validFromUtc),
                _Strings.validTo: _date(review.validToUtc),
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            _Section(
              icon: Icons.event_outlined,
              title: _Strings.sectionDeparture,
              rows: {
                _Strings.scheduleStart: _date(review.scheduleStartAtUtc),
                _Strings.scheduleEnd: _date(review.scheduleEndAtUtc),
                _Strings.scheduleStatus: departureStatusLabel(
                  review.scheduleStatus,
                ),
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            _Section(
              icon: Icons.fact_check_outlined,
              title: _Strings.sectionResponse,
              rows: {
                _Strings.noticeSent: _date(review.urgentNoticeSentAtUtc),
                _Strings.deadline: _date(review.acknowledgementDeadlineUtc),
                if (review.acknowledgedAtUtc != null)
                  _Strings.acknowledgedAt: _date(review.acknowledgedAtUtc),
                if (review.escalatedAtUtc != null)
                  _Strings.escalatedAt: _date(review.escalatedAtUtc),
                if (review.escalationContact != null)
                  _Strings.escalationContact: review.escalationContact,
                if (review.acknowledgedAtUtc != null &&
                    review.immediateInstructions != null)
                  _Strings.acknowledgementNote: review.immediateInstructions,
              },
            ),
            if (state.actionFailure case final failure?) ...[
              const SizedBox(height: AppSpacing.md),
              AppAlert(message: failure.viMessage, type: AppAlertType.error),
            ],
            if (review.canAcknowledge) ...[
              const SizedBox(height: AppSpacing.md),
              AppSectionCard(
                title: _Strings.acknowledge,
                icon: Icons.assignment_turned_in_outlined,
                borderRadius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _Strings.acknowledgeExplanation,
                      style: TextStyle(color: c.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _instructions,
                      maxLength: EmergencyDecision.instructionsMaxLength,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: _Strings.instructionsOptional,
                        filled: true,
                        fillColor: c.canvas,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton.icon(
                      key: const Key('safety-acknowledge'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        backgroundColor: c.brandTeal,
                        foregroundColor: c.textOnBrand,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: state.isAcknowledging || state.isOffline
                          ? null
                          : () => cubit.acknowledgeReview(
                              immediateInstructions: _instructions.text,
                            ),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text(
                        _Strings.acknowledge,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (review.scheduleStatus == 'Scheduled') ...[
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                key: const Key('safety-open-decision'),
                onPressed: () => _openDecision(review),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  foregroundColor: c.warning,
                  backgroundColor: c.warningContainer.withValues(alpha: 0.45),
                  side: BorderSide(color: c.warning.withValues(alpha: 0.55)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.warning_amber_rounded),
                label: const Text(
                  _Strings.reviewDecision,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
            if (review.hasTerminalDecision) ...[
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                key: const Key('safety-manage-evidence'),
                onPressed: () => _openDecision(review),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  foregroundColor: c.brandTeal,
                  side: BorderSide(color: c.borderStrong),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text(
                  _Strings.manageEvidence,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String? _date(DateTime? value) =>
      value == null ? null : TripFormatters.formatVietnamDateTime(value);
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.rows});

  final IconData icon;
  final String title;
  final Map<String, String?> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppSectionCard(
      title: title,
      icon: icon,
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in rows.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.key,
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    entry.value ?? _Strings.notProvided,
                    style: TextStyle(color: c.textPrimary, height: 1.4),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
