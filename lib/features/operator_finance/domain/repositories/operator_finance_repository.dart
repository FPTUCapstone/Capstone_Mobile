import 'package:trip_mate_mobile/features/operator_finance/domain/entities/payout_settlement_history.dart';
import 'package:trip_mate_mobile/features/operator_finance/domain/entities/revenue_export.dart';
import 'package:trip_mate_mobile/features/operator_finance/domain/entities/revenue_query.dart';
import 'package:trip_mate_mobile/features/operator_finance/domain/entities/revenue_report.dart';

abstract interface class OperatorFinanceRepository {
  Future<RevenueReport> loadReport(RevenueQuery query);
  Future<List<RevenueTourOption>> loadTourOptions();
  Future<SettlementHistory> loadSettlementHistory({
    int page = 1,
    int pageSize = 10,
  });
}

/// UC-45: Revenue export capability (implemented alongside [OperatorFinanceRepository]).
abstract interface class OperatorRevenueExportRepository {
  Future<RevenueExportItem> createExport(
    RevenueQuery query, {
    String format = 'xlsx',
    String scope = 'summary_and_details',
  });
  Future<RevenueExportHistory> loadExportHistory({
    int page = 1,
    int pageSize = 20,
  });
  Future<RevenueExportDownload> getExportDownload(int exportId);
}
