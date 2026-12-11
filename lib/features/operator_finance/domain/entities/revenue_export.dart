final class RevenueExportItem {
  const RevenueExportItem({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.granularity,
    this.tourId,
    required this.format,
    required this.scope,
    required this.status,
    required this.requestedAtUtc,
    this.completedAtUtc,
    this.expiresAtUtc,
    this.fileName,
    this.downloadUrl,
  });

  factory RevenueExportItem.fromJson(Map<String, dynamic> json) =>
      RevenueExportItem(
        id: (json['id'] as num).toInt(),
        startDate: (json['startDate'] as String?) ?? '',
        endDate: (json['endDate'] as String?) ?? '',
        granularity: (json['granularity'] as String?) ?? 'Month',
        tourId: (json['tourId'] as num?)?.toInt(),
        format: (json['format'] as String?) ?? 'xlsx',
        scope: (json['scope'] as String?) ?? 'summary_and_details',
        status: (json['status'] as String?) ?? 'Queued',
        requestedAtUtc:
            DateTime.tryParse((json['requestedAtUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
        completedAtUtc: json['completedAtUtc'] is String
            ? DateTime.tryParse(json['completedAtUtc'] as String)
            : null,
        expiresAtUtc: json['expiresAtUtc'] is String
            ? DateTime.tryParse(json['expiresAtUtc'] as String)
            : null,
        fileName: json['fileName'] as String?,
        downloadUrl: json['downloadUrl'] as String?,
      );

  final int id;
  final String startDate;
  final String endDate;
  final String granularity;
  final int? tourId;
  final String format;
  final String scope;
  final String status;
  final DateTime requestedAtUtc;
  final DateTime? completedAtUtc;
  final DateTime? expiresAtUtc;
  final String? fileName;
  final String? downloadUrl;

  bool get isReady => status == 'Ready';
}

final class RevenueExportHistory {
  const RevenueExportHistory({
    required this.items,
    required this.totalCount,
    required this.page,
    required this.pageSize,
    required this.totalPages,
  });

  factory RevenueExportHistory.fromJson(Map<String, dynamic> json) {
    final raw = (json['items'] as List<dynamic>? ?? const <dynamic>[])
        .cast<Map<String, dynamic>>();
    return RevenueExportHistory(
      items: raw.map(RevenueExportItem.fromJson).toList(growable: false),
      totalCount: (json['totalCount'] as num?)?.toInt() ?? raw.length,
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['pageSize'] as num?)?.toInt() ?? 20,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 1,
    );
  }

  final List<RevenueExportItem> items;
  final int totalCount;
  final int page;
  final int pageSize;
  final int totalPages;
}

final class RevenueExportDownload {
  const RevenueExportDownload({
    required this.fileName,
    required this.downloadUrl,
  });

  factory RevenueExportDownload.fromJson(Map<String, dynamic> json) =>
      RevenueExportDownload(
        fileName: (json['fileName'] as String?) ?? 'revenue-report.xlsx',
        downloadUrl: (json['downloadUrl'] as String?) ?? '',
      );

  final String fileName;
  final String downloadUrl;
}
