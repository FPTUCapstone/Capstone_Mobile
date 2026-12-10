import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/operator_finance/domain/entities/revenue_query.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/cubit/operator_revenue_cubit.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/widgets/revenue_filter_sheet.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/widgets/revenue_financial_details.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/widgets/revenue_period_chart.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/widgets/revenue_summary_cards.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/widgets/tour_revenue_list.dart';

class OperatorRevenueReportView extends StatefulWidget {
  const OperatorRevenueReportView({required this.cubit, super.key});
  final OperatorRevenueCubit cubit;
  @override
  State<OperatorRevenueReportView> createState() =>
      _OperatorRevenueReportViewState();
}

class _OperatorRevenueReportViewState extends State<OperatorRevenueReportView> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _filters() async {
    unawaited(widget.cubit.loadOptions());
    final query = await showModalBottomSheet<RevenueQuery>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RevenueFilterSheet(cubit: widget.cubit),
    );
    if (query != null && mounted) await widget.cubit.apply(query);
  }

  Future<void> _openExportSheet() async {
    unawaited(widget.cubit.loadExportHistory());
    var scope = 'summary_and_details';
    final selectedScope = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Xuất báo cáo doanh thu (.xlsx)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  scope == 'summary_and_details'
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: const Text('Tổng hợp & chi tiết theo tour'),
                onTap: () =>
                    setModalState(() => scope = 'summary_and_details'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  scope == 'summary'
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: const Text('Chỉ tóm tắt doanh thu'),
                onTap: () => setModalState(() => scope = 'summary'),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Hủy'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(sheetContext).pop(scope),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Xuất tệp Excel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (selectedScope != null && mounted) {
      await widget.cubit.requestExport(format: 'xlsx', scope: selectedScope);
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<OperatorRevenueCubit, OperatorRevenueState>(
    bloc: widget.cubit,
    listenWhen: (oldState, state) =>
        oldState.scrollResetToken != state.scrollResetToken,
    listener: (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    }),
    builder: (context, state) {
      final report = state.report;
      final tour = state.options
          .where((tour) => tour.id == state.query.tourId)
          .firstOrNull;
      return RefreshIndicator(
        onRefresh: widget.cubit.refresh,
        child: ListView(
          key: const PageStorageKey('operator-revenue-report-scroll'),
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Báo cáo doanh thu',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '${financeDay(state.query.startDate)} – ${financeDay(state.query.endDate)} · Giờ Việt Nam',
            ),
            Text(
              state.query.tourId == null
                  ? 'Tất cả tour'
                  : tour?.title ?? 'Tour #${state.query.tourId}',
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: state.loading ? null : _filters,
                  icon: const Icon(Icons.filter_list),
                  label: const Text('Bộ lọc'),
                ),
                TextButton.icon(
                  onPressed: state.loading ? null : widget.cubit.refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Làm mới'),
                ),
                if (widget.cubit.supportsExport)
                  FilledButton.tonalIcon(
                    onPressed: state.loading || state.exporting
                        ? null
                        : _openExportSheet,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(
                      state.exporting ? 'Đang xuất…' : 'Xuất báo cáo',
                    ),
                  ),
              ],
            ),
            if (state.exportMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  state.exportMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (state.exportError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  state.exportError!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            if (state.exports.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Tệp báo cáo đã xuất gần đây',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              for (final item in state.exports.take(3))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(
                    item.fileName ??
                        'Báo cáo ${item.startDate} – ${item.endDate} (.${item.format})',
                  ),
                  subtitle: Text('Trạng thái: ${item.status}'),
                  trailing: item.isReady
                      ? TextButton(
                          onPressed: () async {
                            final download = await widget.cubit
                                .getExportDownload(item.id);
                            if (download != null && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Sẵn sàng tải: ${download.fileName}',
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text('Tải xuống'),
                        )
                      : null,
                ),
            ],
            if (state.error != null) ...[
              Text(state.error!, style: const TextStyle(color: Colors.red)),
              if (!state.forbidden)
                TextButton(
                  onPressed: state.loading ? null : widget.cubit.retry,
                  child: const Text('Thử lại'),
                ),
            ],
            if (state.loading && report != null)
              const LinearProgressIndicator(
                semanticsLabel: 'Đang tải báo cáo mới',
              ),
            if (report == null && (state.loading || state.error == null))
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Đang tải báo cáo',
                  ),
                ),
              )
            else if (report != null && !state.forbidden) ...[
              if (report.summary.totalBookings == 0)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Không có dữ liệu doanh thu trong kỳ đã chọn.'),
                ),
              RevenueSummaryCards(summary: report.summary),
              const SizedBox(height: 16),
              RevenueFinancialDetails(summary: report.summary),
              const SizedBox(height: 16),
              RevenuePeriodChart(periods: report.chartData),
              const SizedBox(height: 16),
              TourRevenueList(
                report: report,
                loading: state.loading,
                onPage: widget.cubit.changePage,
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      );
    },
  );
}
