import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/entities/partial_refund_proposal.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/cubit/partial_refund_proposal_cubit.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/cubit/partial_refund_proposal_state.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/resources/partial_refund_proposal_en.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_section_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_sticky_action_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/loading_indicator.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

/// Screen #97 Partial Refund Proposal (UC-75).
final class PartialRefundProposalPage extends StatefulWidget {
  const PartialRefundProposalPage({super.key});

  @override
  State<PartialRefundProposalPage> createState() =>
      _PartialRefundProposalPageState();
}

final class _PartialRefundProposalPageState
    extends State<PartialRefundProposalPage> {
  @override
  void initState() {
    super.initState();
    context.read<PartialRefundProposalCubit>().load();
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<PartialRefundProposalCubit, PartialRefundProposalState>(
        listenWhen: (previous, current) =>
            previous.submitStatus != current.submitStatus &&
            current.submitStatus == PartialRefundSubmitStatus.recorded,
        listener: (context, _) {
          final c = context.tmColors;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                margin: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                backgroundColor: c.brandTeal,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                content: Text(
                  PartialRefundProposalStrings.recorded,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.textOnBrand,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            );
        },
        builder: (context, state) {
          final c = context.tmColors;
          return Scaffold(
            backgroundColor: c.canvas,
            appBar: const AppCoastalAppBar(
              title: PartialRefundProposalStrings.title,
            ),
            bottomNavigationBar: _actions(context, state),
            body: switch (state.loadStatus) {
              PartialRefundProposalLoadStatus.initial ||
              PartialRefundProposalLoadStatus.loading => const Center(
                child: LoadingIndicator(),
              ),
              PartialRefundProposalLoadStatus.loaded
                  when state.proposal != null =>
                _Proposal(state: state),
              _ => _Failure(
                message:
                    state.message ?? PartialRefundProposalStrings.systemError,
                onRetry: state.canRetry
                    ? context.read<PartialRefundProposalCubit>().load
                    : null,
              ),
            },
          );
        },
      );

  Widget? _actions(BuildContext context, PartialRefundProposalState state) {
    final proposal = state.proposal;
    if (proposal == null || !proposal.canRespond) return null;
    final c = context.tmColors;
    final busy = state.submitStatus == PartialRefundSubmitStatus.submitting;
    final useCounterOffer = proposal.canCounterOffer;
    final useFinalDecline = proposal.canDeclineFinally || !useCounterOffer;

    return AppStickyActionBar(
      secondaryAction: useCounterOffer
          ? SizedBox(
              height: 46,
              child: OutlinedButton(
                key: const Key('partial_refund_counter_offer'),
                onPressed: busy
                    ? null
                    : () => _openCounterOfferSheet(context, proposal),
                child: const Text(PartialRefundProposalStrings.counterOffer),
              ),
            )
          : useFinalDecline
          ? SizedBox(
              height: 46,
              child: OutlinedButton(
                key: const Key('partial_refund_decline'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.error,
                  side: BorderSide(color: c.error),
                ),
                onPressed: busy ? null : () => _openDeclineDialog(context),
                child: const Text(PartialRefundProposalStrings.decline),
              ),
            )
          : null,
      primaryAction: SizedBox(
        height: 46,
        child: FilledButton(
          key: const Key('partial_refund_accept'),
          onPressed: busy ? null : () => _confirmAccept(context, proposal),
          child: busy
              ? SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.textOnBrand,
                  ),
                )
              : const Text(PartialRefundProposalStrings.accept),
        ),
      ),
    );
  }

  Future<void> _confirmAccept(
    BuildContext context,
    PartialRefundProposal proposal,
  ) async {
    final cubit = context.read<PartialRefundProposalCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(PartialRefundProposalStrings.acceptTitle),
        content: Text(
          PartialRefundProposalStrings.acceptMessage(
            TripFormatters.formatVnd(proposal.proposedAmount),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(PartialRefundProposalStrings.cancel),
          ),
          FilledButton(
            key: const Key('partial_refund_confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(PartialRefundProposalStrings.accept),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await cubit.respond(PartialRefundDecision.accept);
    }
  }

  Future<void> _openCounterOfferSheet(
    BuildContext context,
    PartialRefundProposal proposal,
  ) async {
    final cubit = context.read<PartialRefundProposalCubit>();
    final submission =
        await showModalBottomSheet<({int amount, String reason})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: context.tmColors.surfaceCard,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) => _CounterOfferSheet(
            maxRefundableAmount: proposal.refundableAmount,
          ),
        );
    if (submission != null) {
      await cubit.respond(
        PartialRefundDecision.counterOffer,
        requestedAmount: submission.amount,
        reason: submission.reason,
      );
    }
  }

  Future<void> _openDeclineDialog(BuildContext context) async {
    final cubit = context.read<PartialRefundProposalCubit>();
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _DeclineDialog(),
    );
    if (reason != null) {
      await cubit.respond(PartialRefundDecision.decline, reason: reason);
    }
  }
}

final class _CounterOfferSheet extends StatefulWidget {
  const _CounterOfferSheet({required this.maxRefundableAmount});
  final int maxRefundableAmount;

  @override
  State<_CounterOfferSheet> createState() => _CounterOfferSheetState();
}

final class _CounterOfferSheetState extends State<_CounterOfferSheet> {
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _applyPreset(int amount) {
    setState(() {
      _amountController.text = amount.toString();
      _error = null;
    });
  }

  void _submit() {
    final amount = int.tryParse(_amountController.text.trim());
    final maxAmount = widget.maxRefundableAmount;
    if (amount == null ||
        amount <= 0 ||
        (maxAmount > 0 && amount > maxAmount)) {
      setState(
        () => _error = PartialRefundProposalStrings.counterAmountInvalid,
      );
      return;
    }
    final reason = _reasonController.text.trim();
    if (reason.isEmpty || reason.length > partialRefundReasonMaxLength) {
      setState(() => _error = PartialRefundProposalStrings.reasonRequired);
      return;
    }
    Navigator.of(context).pop((amount: amount, reason: reason));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final maxAmount = widget.maxRefundableAmount;
    final currentAmount = int.tryParse(_amountController.text.trim());
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.borderStrong,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            PartialRefundProposalStrings.counterOfferTitle,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          if (maxAmount > 0) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              PartialRefundProposalStrings.counterOfferSubtitle(
                TripFormatters.formatVnd(maxAmount),
              ),
              style: TextStyle(
                fontSize: 13,
                color: c.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                for (final percent in const [50, 75, 100]) ...[
                  if (percent != 50) const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final presetAmount = (maxAmount * percent / 100)
                            .round();
                        final selected = currentAmount == presetAmount;
                        return OutlinedButton(
                          key: Key('partial_refund_preset_$percent'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: selected
                                ? c.tealSoftContainer
                                : c.canvas,
                            foregroundColor: c.brandTeal,
                            side: BorderSide(
                              color: selected ? c.brandTeal : c.borderSubtle,
                              width: selected ? 1.5 : 1,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          onPressed: () => _applyPreset(presetAmount),
                          child: Text(
                            '$percent%',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('partial_refund_counter_amount_input'),
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              labelText: PartialRefundProposalStrings.counterAmountLabel,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('partial_refund_reason_input'),
            controller: _reasonController,
            maxLength: partialRefundReasonMaxLength,
            maxLines: 3,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: const InputDecoration(
              labelText: PartialRefundProposalStrings.reasonLabel,
              hintText: PartialRefundProposalStrings.reasonHint,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(_error!, style: TextStyle(color: c.error, fontSize: 12)),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(PartialRefundProposalStrings.cancel),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    key: const Key('partial_refund_confirm'),
                    onPressed: _submit,
                    child: const Text(
                      PartialRefundProposalStrings.submitCounterOffer,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final class _DeclineDialog extends StatefulWidget {
  const _DeclineDialog();

  @override
  State<_DeclineDialog> createState() => _DeclineDialogState();
}

final class _DeclineDialogState extends State<_DeclineDialog> {
  final _reasonController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty || reason.length > partialRefundReasonMaxLength) {
      setState(() => _error = PartialRefundProposalStrings.reasonRequired);
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AlertDialog(
      title: const Text(PartialRefundProposalStrings.declineTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(PartialRefundProposalStrings.declineMessage),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('partial_refund_reason_input'),
              controller: _reasonController,
              maxLength: partialRefundReasonMaxLength,
              maxLines: 3,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: const InputDecoration(
                labelText: PartialRefundProposalStrings.reasonLabel,
                hintText: PartialRefundProposalStrings.reasonHint,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(_error!, style: TextStyle(color: c.error, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(PartialRefundProposalStrings.cancel),
        ),
        FilledButton(
          key: const Key('partial_refund_confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: c.error,
            foregroundColor: c.textOnBrand,
          ),
          onPressed: _submit,
          child: const Text(PartialRefundProposalStrings.decline),
        ),
      ],
    );
  }
}

final class _Proposal extends StatelessWidget {
  const _Proposal({required this.state});
  final PartialRefundProposalState state;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final proposal = state.proposal!;
    final presentation = _presentation(proposal, c);
    final round = proposal.round == 2 ? 2 : 1;
    final maxAmount = proposal.refundableAmount;
    final pct = maxAmount > 0
        ? ((proposal.proposedAmount / maxAmount) * 100).round().clamp(0, 100)
        : null;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (state.submitStatus == PartialRefundSubmitStatus.failed &&
            state.message != null) ...[
          AppAlert(type: AppAlertType.error, message: state.message!),
          const SizedBox(height: AppSpacing.md),
        ],
        // Status Banner Card (bookingCode on its own line so long badge never splits it;
        // surfaceCard keeps StatusBadge tinted pill crisp and flush on the left axis)
        AppCard(
          backgroundColor: c.surfaceCard,
          borderColor: presentation.borderColor,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    PartialRefundProposalStrings.bookingLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: c.textMuted,
                    ),
                  ),
                  Text(
                    PartialRefundProposalStrings.roundBadge(round),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                proposal.bookingCode,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              StatusBadge(
                label: presentation.label,
                type: presentation.badgeType,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                presentation.description,
                style: TextStyle(
                  fontSize: 13,
                  color: c.textPrimary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _NegotiationStepper(
                proposal: proposal,
                stepIndex: presentation.stepIndex,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // Amount Breakdown & Details Card
        AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          PartialRefundProposalStrings.proposedAmount,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          TripFormatters.formatVnd(proposal.proposedAmount),
                          style: AppTypography.price(c.brandTeal, fontSize: 24),
                        ),
                      ],
                    ),
                  ),
                  if (pct != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.tealSoftContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        PartialRefundProposalStrings.maxPercentBadge(pct),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: c.brandTeal,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (pct != null) ...[
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: pct / 100,
                    minHeight: 7,
                    backgroundColor: c.tealSoftContainer,
                    valueColor: AlwaysStoppedAnimation<Color>(c.brandTeal),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '0 VND',
                      style: TextStyle(fontSize: 11.5, color: c.textMuted),
                    ),
                    Flexible(
                      child: Text(
                        '${PartialRefundProposalStrings.refundableAmount}: '
                        '${TripFormatters.formatVnd(maxAmount)}',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Divider(height: 1, color: c.borderSubtle),
              ),
              _AlignedDetailRow(
                label: PartialRefundProposalStrings.responseDeadline,
                value: TripFormatters.formatVietnamDateTime(
                  proposal.responseDeadlineUtc,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _AlignedDetailRow(
                label: PartialRefundProposalStrings.negotiationRound,
                value: _roundDetail(proposal),
              ),
              if (proposal.proposalReason != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: c.canvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        PartialRefundProposalStrings.proposalReason,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: c.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        proposal.proposalReason!,
                        style: TextStyle(
                          fontSize: 13,
                          color: c.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (presentation.showClosedAlert && !state.answeredHere) ...[
          const SizedBox(height: AppSpacing.md),
          const AppAlert(
            type: AppAlertType.info,
            message: PartialRefundProposalStrings.responseClosed,
          ),
        ],
      ],
    );
  }
}

final class _AlignedDetailRow extends StatelessWidget {
  const _AlignedDetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: c.textSecondary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

final class _NegotiationStepper extends StatelessWidget {
  const _NegotiationStepper({required this.proposal, required this.stepIndex});

  final PartialRefundProposal proposal;
  final int stepIndex;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final finalLabel = switch (proposal.status) {
      PartialRefundProposalStatus.approved =>
        PartialRefundProposalStrings.stepRefund,
      PartialRefundProposalStatus.awaitingStaffReview ||
      PartialRefundProposalStatus.awaitingStaffEvidence =>
        PartialRefundProposalStrings.stepStaff,
      _ => PartialRefundProposalStrings.stepDone,
    };
    final labels = [
      PartialRefundProposalStrings.stepRound1,
      PartialRefundProposalStrings.stepReconsider,
      PartialRefundProposalStrings.stepRound2,
      finalLabel,
    ];

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i < stepIndex
                        ? c.brandTeal.withValues(alpha: 0.55)
                        : i == stepIndex
                        ? c.brandTeal
                        : c.borderSubtle,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: i == stepIndex
                        ? c.brandTeal
                        : i < stepIndex
                        ? c.textPrimary
                        : c.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

final class _Failure extends StatelessWidget {
  const _Failure({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppAlert(message: message, type: AppAlertType.error),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text(PartialRefundProposalStrings.retry),
            ),
          ],
        ],
      ),
    ),
  );
}

String _roundDetail(PartialRefundProposal proposal) {
  final round = proposal.round == 2 ? 2 : 1;
  return switch (proposal.status) {
    PartialRefundProposalStatus.awaitingOperatorReconsideration =>
      PartialRefundProposalStrings.roundDetailReconsideration,
    PartialRefundProposalStatus.approved =>
      PartialRefundProposalStrings.roundDetailApproved(round),
    PartialRefundProposalStatus.awaitingStaffReview ||
    PartialRefundProposalStatus.awaitingStaffEvidence =>
      PartialRefundProposalStrings.roundDetailStaff(round),
    PartialRefundProposalStatus.awaitingTravelerResponse
        when !proposal.canRespond =>
      PartialRefundProposalStrings.roundDetailOverdue(round),
    PartialRefundProposalStatus.awaitingTravelerResponse =>
      PartialRefundProposalStrings.roundDetailOpen(round),
    _ => PartialRefundProposalStrings.roundDetailClosed(round),
  };
}

({
  String label,
  String description,
  StatusBadgeType badgeType,
  Color borderColor,
  bool showClosedAlert,
  int stepIndex,
})
_presentation(PartialRefundProposal proposal, TripMateColors c) {
  final round = proposal.round == 2 ? 2 : 1;
  if (proposal.status == PartialRefundProposalStatus.awaitingTravelerResponse &&
      !proposal.canRespond) {
    return (
      label: PartialRefundProposalStrings.statusOverdue,
      description: PartialRefundProposalStrings.descriptionOverdue,
      badgeType: StatusBadgeType.error,
      borderColor: c.warning,
      showClosedAlert: true,
      stepIndex: 3,
    );
  }
  return switch (proposal.status) {
    PartialRefundProposalStatus.awaitingTravelerResponse => (
      label: round == 2
          ? PartialRefundProposalStrings.statusAwaitingTravelerFinal
          : PartialRefundProposalStrings.statusAwaitingTraveler,
      description: round == 2
          ? PartialRefundProposalStrings.descriptionAwaitingTravelerFinal
          : PartialRefundProposalStrings.descriptionAwaitingTraveler,
      badgeType: StatusBadgeType.warning,
      borderColor: c.warning,
      showClosedAlert: false,
      stepIndex: round == 2 ? 2 : 0,
    ),
    PartialRefundProposalStatus.awaitingOperatorReconsideration => (
      label: PartialRefundProposalStrings.statusAwaitingReconsideration,
      description:
          PartialRefundProposalStrings.descriptionAwaitingReconsideration,
      badgeType: StatusBadgeType.info,
      borderColor: c.info,
      showClosedAlert: false,
      stepIndex: 1,
    ),
    PartialRefundProposalStatus.approved => (
      label: PartialRefundProposalStrings.statusApproved,
      description: PartialRefundProposalStrings.descriptionApproved,
      badgeType: StatusBadgeType.success,
      borderColor: c.success,
      showClosedAlert: false,
      stepIndex: 3,
    ),
    PartialRefundProposalStatus.declined => (
      label: PartialRefundProposalStrings.statusDeclined,
      description: PartialRefundProposalStrings.descriptionDeclined,
      badgeType: StatusBadgeType.neutral,
      borderColor: c.borderSubtle,
      showClosedAlert: true,
      stepIndex: 3,
    ),
    PartialRefundProposalStatus.awaitingOperatorResponse => (
      label: PartialRefundProposalStrings.statusAwaitingOperator,
      description: PartialRefundProposalStrings.descriptionAwaitingOperator,
      badgeType: StatusBadgeType.info,
      borderColor: c.info,
      showClosedAlert: false,
      stepIndex: 0,
    ),
    PartialRefundProposalStatus.rejected => (
      label: PartialRefundProposalStrings.statusRejected,
      description: PartialRefundProposalStrings.descriptionRejected,
      badgeType: StatusBadgeType.neutral,
      borderColor: c.borderSubtle,
      showClosedAlert: true,
      stepIndex: 3,
    ),
    PartialRefundProposalStatus.expired => (
      label: PartialRefundProposalStrings.statusExpired,
      description: PartialRefundProposalStrings.descriptionExpired,
      badgeType: StatusBadgeType.neutral,
      borderColor: c.borderSubtle,
      showClosedAlert: true,
      stepIndex: 3,
    ),
    PartialRefundProposalStatus.awaitingStaffReview => (
      label: PartialRefundProposalStrings.statusAwaitingStaffReview,
      description: PartialRefundProposalStrings.descriptionAwaitingStaffReview,
      badgeType: StatusBadgeType.warning,
      borderColor: c.warning,
      showClosedAlert: false,
      stepIndex: 3,
    ),
    PartialRefundProposalStatus.awaitingStaffEvidence => (
      label: PartialRefundProposalStrings.statusAwaitingStaffEvidence,
      description:
          PartialRefundProposalStrings.descriptionAwaitingStaffEvidence,
      badgeType: StatusBadgeType.warning,
      borderColor: c.warning,
      showClosedAlert: false,
      stepIndex: 3,
    ),
  };
}
