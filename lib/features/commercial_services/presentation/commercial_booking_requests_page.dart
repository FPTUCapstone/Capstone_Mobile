import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_confirmation_slip.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_followup_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_followup_panel.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';
import 'package:url_launcher/url_launcher.dart';

/// `canLaunchUrl` is unreliable on Android 11+, so the link is opened directly
/// in the browser, then in the in-app browser (as in the tour payment page).
Future<bool> _openInBrowser(Uri url) async =>
    await launchUrl(url, mode: LaunchMode.externalApplication) ||
    await launchUrl(url, mode: LaunchMode.inAppBrowserView);

final class CommercialBookingRequestsPage extends StatefulWidget {
  const CommercialBookingRequestsPage({
    this.itineraryId,
    this.bookingId,
    this.openCheckout = _openInBrowser,
    super.key,
  });

  final int? itineraryId;
  final int? bookingId;
  final Future<bool> Function(Uri url) openCheckout;

  @override
  State<CommercialBookingRequestsPage> createState() =>
      _CommercialBookingRequestsPageState();
}

final class _CommercialBookingRequestsPageState
    extends State<CommercialBookingRequestsPage>
    with WidgetsBindingObserver {
  final _requests = <TravelerServiceRequest>[];
  bool _loading = false;
  int _loadGeneration = 0;
  bool _more = true;
  bool _loadingFailed = false;
  String? _loadError;
  int _revision = 0;
  int? _busyId;

  /// The request whose payOS page was opened; checked when the app comes back.
  int? _awaitingReturn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(reset: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final id = _awaitingReturn;
    if (state != AppLifecycleState.resumed || _busyId != null) return;
    if (id == null) {
      if (ModalRoute.of(context)?.isCurrent == true) _load(reset: true);
      return;
    }
    _awaitingReturn = null;
    _checkPayment(id);
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Runs one action at a time, then reloads: even a refusal usually means the
  /// request moved on.
  Future<void> _run(int id, Future<void> Function() action) async {
    if (_busyId != null) return;
    setState(() => _busyId = id);
    try {
      await action();
    } catch (error) {
      _notify(
        error is Failure ? error.message : 'Có lỗi xảy ra. Vui lòng thử lại.',
      );
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    await _load(reset: true);
  }

  void _notifyOutcome(
    ServicePaymentOutcome outcome,
  ) => _notify(switch (outcome) {
    ServicePaymentOutcome.paid =>
      'Thanh toán thành công. Đặt chỗ của bạn đã được xác nhận.',
    ServicePaymentOutcome.unpaid =>
      'Chưa nhận được xác nhận thanh toán. Nếu bạn đã chuyển tiền, hãy kiểm tra lại sau ít phút.',
    ServicePaymentOutcome.refundPending =>
      'Đã nhận tiền nhưng đặt chỗ không còn hiệu lực. Nhà cung cấp sẽ hoàn tiền cho bạn.',
  });

  Future<void> _checkPayment(int id) => _run(id, () async {
    _notifyOutcome(
      await context.read<CommercialBookingCubit>().syncPayment(id),
    );
  });

  Future<void> _pay(TravelerServiceRequest request) =>
      _run(request.id, () async {
        final cubit = context.read<CommercialBookingCubit>();
        final checkout = await cubit.createPayment(request.id);
        if (checkout.isMock) {
          _notifyOutcome(await cubit.completeMockPayment(request.id));
          return;
        }
        var opened = false;
        try {
          opened = await widget.openCheckout(checkout.url);
        } catch (_) {
          // Reported below, like a launcher that answers false.
        }
        if (opened) {
          _awaitingReturn = request.id;
        } else {
          _notify('Không thể mở trang thanh toán. Vui lòng thử lại.');
        }
      });

  Future<void> _load({required bool reset}) async {
    if ((_loading && !reset) || _busyId != null) return;
    // A payment sync may finish while the pre-checkout read is still pending.
    // A refresh supersedes that read, including any late error or loading flag.
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _loadingFailed = false;
      _loadError = null;
    });
    try {
      final id = widget.bookingId;
      final cubit = context.read<CommercialBookingCubit>();
      final page = id != null
          ? [await cubit.requestById(id)]
          : await cubit.requests(
              beforeId: reset || _requests.isEmpty ? null : _requests.last.id,
              itineraryId: widget.itineraryId,
            );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        if (reset) _requests.clear();
        _requests.addAll(page);
        _more = id == null && page.length == 20;
        _revision++;
      });
    } catch (e) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loadingFailed = true;
          if (reset) _requests.clear();
          if (e is PermissionFailure) _loadError = e.message;
        });
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open(String path) async {
    await context.push<void>(path);
    if (mounted) await _load(reset: true);
  }

  Future<void> _cancel(TravelerServiceRequest request) async {
    if (_busyId != null || _loading) return;
    final revision = _revision;
    final refund = request.cancelRefundAmount > 0
        ? 'Hủy lúc này bạn được hoàn ${formatServiceVnd(request.cancelRefundAmount)}.'
        : 'Hủy lúc này bạn không được hoàn tiền.';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text('Hủy yêu cầu ${request.requestCode}?'),
        content: request.amountPaid > 0
            ? Text(
                'Bạn đã thanh toán ${formatServiceVnd(request.amountPaid)}. '
                '$refund\n\n$serviceRefundPolicyNotice',
              )
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Xác nhận hủy'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    if (revision != _revision || _loading || !_requests.contains(request)) {
      _notify('Đơn đã thay đổi. Hãy xem lại thông tin trước khi hủy.');
      return;
    }
    await _run(request.id, () async {
      final owed = await context.read<CommercialBookingCubit>().cancel(
        request.id,
        expectedRefund: request.cancelRefundAmount,
      );
      _notify(
        owed > 0
            ? 'Đã hủy yêu cầu. Nhà cung cấp sẽ hoàn ${formatServiceVnd(owed)} cho bạn.'
            : 'Đã hủy yêu cầu đặt dịch vụ.',
      );
    });
  }

  /// The payment, cancellation and refund lines of one request.
  List<(String, Color)> _details(
    TravelerServiceRequest request,
    TripMateColors c,
  ) {
    final deadline = request.paymentDeadline;
    final reason = request.cancellationReason;
    final reference = request.refundReference;
    final cancelledBy = switch (request.cancelledBy) {
      'Traveler' => 'bạn',
      'Provider' => 'nhà cung cấp',
      _ => 'hệ thống',
    };
    return [
      if (_isPayable(request))
        (
          'Cần thanh toán ${formatServiceVnd(request.onlineRemaining)}'
              '${deadline == null ? '' : ' trước ${TripFormatters.formatVietnamDateTime(deadline)}'} để giữ chỗ.',
          c.warning,
        ),
      if (request.status == 'Confirmed' &&
          request.amountPaid > 0 &&
          (widget.bookingId == null || request.slip == null))
        (
          'Đã thanh toán ${formatServiceVnd(request.amountPaid)} qua payOS.',
          c.success,
        ),
      if (request.status == 'Cancelled' && request.cancelledBy != null)
        (
          'Đã hủy bởi $cancelledBy.${reason == null ? '' : ' Lý do: $reason'}',
          c.textSecondary,
        ),
      if (request.refundStatus == 'Pending' &&
          (widget.bookingId == null || request.followup == null))
        (
          'Nhà cung cấp đang hoàn ${formatServiceVnd(request.refundAmount)} cho bạn.',
          c.warning,
        ),
      if (request.refundStatus == 'Completed' &&
          (widget.bookingId == null || request.followup == null))
        (
          'Đã hoàn ${formatServiceVnd(request.refundAmount)} cho bạn.'
              '${reference == null ? '' : ' Mã giao dịch: $reference.'}',
          c.success,
        ),
    ];
  }

  bool _isPayable(TravelerServiceRequest request) =>
      request.status == 'AwaitingPayment' && request.onlineRemaining > 0;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppCoastalAppBar(
        title: widget.bookingId == null
            ? 'Yêu cầu đặt dịch vụ'
            : 'Chi tiết đơn dịch vụ',
      ),
      body: RefreshIndicator(
        color: c.brandTeal,
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_loading)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: LinearProgressIndicator(
                  color: c.brandTeal,
                  backgroundColor: c.surfaceElevated,
                ),
              ),
            if (_loadingFailed)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Center(
                  child: TextButton(
                    onPressed: () => _load(reset: true),
                    child: Text(
                      _loadError ?? 'Không tải được yêu cầu · Thử lại',
                    ),
                  ),
                ),
              ),
            if (_requests.isEmpty && !_loading && !_loadingFailed)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: AppEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Bạn chưa có yêu cầu đặt dịch vụ.',
                ),
              ),
            for (final request in _requests)
              Padding(
                key: ValueKey(request.id),
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${request.requestCode} · ${request.serviceName}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      // Below the title: the longest labels do not fit beside
                      // it on a narrow phone with a larger system font.
                      StatusBadge(
                        label: _status(request.status),
                        type: _badgeType(request.status),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_outlined,
                            size: 14,
                            color: c.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${TripFormatters.formatVietnamDateTime(request.startsAt)}${request.endsAt != null ? ' → ${TripFormatters.formatVietnamDateTime(request.endsAt!)}' : ''} · ${request.serviceCategory == 'Vehicle'
                                  ? 'Số xe'
                                  : request.serviceCategory == 'Restaurant'
                                  ? 'Số khách'
                                  : request.serviceCategory == 'Hotel'
                                  ? 'Số phòng'
                                  : 'Số lượng'} ${request.quantity}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (request.rejectionReason != null &&
                          request.rejectionReason!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Lý do từ chối: ${request.rejectionReason}',
                          style: TextStyle(fontSize: 12, color: c.error),
                        ),
                      ],
                      for (final (text, color) in _details(request, c)) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          text,
                          style: TextStyle(fontSize: 12, color: color),
                        ),
                      ],
                      if (widget.bookingId == null)
                        TextButton.icon(
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: Text(
                            request.followup?.slot != null
                                ? 'Xem giờ đề xuất'
                                : request.refundStatus == 'Pending'
                                ? 'Theo dõi hoàn tiền'
                                : 'Xem chi tiết đơn',
                          ),
                          onPressed: _loading || _busyId != null
                              ? null
                              : () =>
                                    _open(AppRoutes.serviceRequest(request.id)),
                        ),
                      if (widget.bookingId != null && request.slip != null)
                        ServiceConfirmationSlip(request: request),
                      if (widget.bookingId != null && request.followup != null)
                        AbsorbPointer(
                          absorbing: _loading || _busyId != null,
                          child: BlocProvider(
                            key: ValueKey(_revision),
                            create: (ctx) => ServiceFollowupCubit(
                              ctx.read<ServiceFollowup>(),
                              request.id,
                              request.followup!,
                            ),
                            child: ServiceFollowupPanel(
                              onChanged: (id) {
                                if (!mounted) return;
                                if (id != null && id > 0 && id != request.id) {
                                  _open(AppRoutes.serviceRequest(id));
                                } else {
                                  _load(reset: true);
                                }
                              },
                            ),
                          ),
                        ),
                      if (request.hasServiceUse &&
                          request.status == 'Confirmed')
                        OutlinedButton.icon(
                          icon: const Icon(Icons.edit_calendar_outlined),
                          label: const Text('Đổi lịch và gia hạn'),
                          onPressed: _loading || _busyId != null
                              ? null
                              : () =>
                                    _open(AppRoutes.serviceChanges(request.id)),
                        ),
                      if (request.hasServiceUse &&
                          const {
                            'Confirmed',
                            'Completed',
                            'NoShow',
                          }.contains(request.status))
                        OutlinedButton.icon(
                          icon: const Icon(Icons.assignment_outlined),
                          label: Text(
                            request.serviceCategory == 'Vehicle'
                                ? 'Xem biên bản thuê xe'
                                : 'Xem biên bản dịch vụ',
                          ),
                          onPressed: _loading || _busyId != null
                              ? null
                              : () =>
                                    _open(AppRoutes.serviceRecord(request.id)),
                        ),
                      if (request.canCancel || _isPayable(request)) ...[
                        Divider(height: 18, color: c.borderSubtle),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.xs,
                            children: [
                              if (request.canCancel)
                                TextButton(
                                  onPressed: _loading || _busyId != null
                                      ? null
                                      : () => _cancel(request),
                                  style: TextButton.styleFrom(
                                    foregroundColor: c.error,
                                  ),
                                  child: const Text('Hủy yêu cầu'),
                                ),
                              if (_isPayable(request)) ...[
                                TextButton(
                                  onPressed: _loading || _busyId != null
                                      ? null
                                      : () => _checkPayment(request.id),
                                  child: const Text('Kiểm tra thanh toán'),
                                ),
                                FilledButton(
                                  onPressed: _loading || _busyId != null
                                      ? null
                                      : () => _pay(request),
                                  child: const Text('Thanh toán ngay'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (_requests.isNotEmpty && _more && !_loading)
              Center(
                child: OutlinedButton(
                  onPressed: () => _load(reset: false),
                  child: const Text('Tải thêm'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  StatusBadgeType _badgeType(String status) => switch (status) {
    'PendingConfirmation' || 'AwaitingPayment' => StatusBadgeType.warning,
    'Confirmed' || 'Completed' => StatusBadgeType.success,
    'Rejected' || 'Cancelled' || 'NoShow' => StatusBadgeType.error,
    _ => StatusBadgeType.neutral,
  };

  String _status(String status) => switch (status) {
    'PendingConfirmation' => 'Chờ xác nhận',
    'AwaitingPayment' => 'Chờ thanh toán',
    'PaymentExpired' => 'Hết hạn thanh toán',
    'Confirmed' => 'Đã xác nhận',
    'Rejected' => 'Đã từ chối',
    'Expired' => 'Đã hết hạn',
    'Cancelled' => 'Đã hủy',
    'Completed' => 'Đã hoàn tất',
    'NoShow' => 'Không đến',
    _ => status,
  };
}
