import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';

final class ServiceOperationsApi implements ServiceOperationsRepository {
  const ServiceOperationsApi(this._dio);
  final Dio _dio;
  @override
  Future<ServiceRecord?> read(int id) => _send(id);
  @override
  Future<ServiceRecord> apply(
    int id,
    String version,
    String action,
    String note,
  ) async {
    // Traveler actions report a decision. Only the provider can record money.
    final result = await _send(id, {
      'version': version,
      'action': action,
      'note': note,
      'amount': 0,
    });
    if (result == null) throw const ServerFailure();
    return result;
  }

  Future<ServiceRecord?> _send(int id, [Map<String, dynamic>? body]) async {
    final path = '/api/v1/traveler/service-ops/$id';
    try {
      final response = body == null
          ? await _dio.get<dynamic>(path)
          : await _dio.post<dynamic>(path, data: body);
      final rows = response.data as List;
      if (rows.isEmpty) return null;
      final row = rows.single as Map;
      final category = row['category'] as String;
      if (row['id'] != id ||
          !const {'Hotel', 'Vehicle', 'Restaurant'}.contains(category)) {
        throw const ServerFailure();
      }
      final s = row['state'] as Map?;
      if (s == null) return null;
      final version = row['version'] as String;
      final stage = s['stage'] as String;
      final security = s['security'] as num;
      if ((s['vehicle'] != null && s['vehicle'] != (category == 'Vehicle')) ||
          (s['restaurant'] != null &&
              s['restaurant'] != (category == 'Restaurant')) ||
          (category == 'Restaurant' && security != 0) ||
          (stage == 'Bill' &&
              (category != 'Restaurant' ||
                  s['bill'] is! num ||
                  row['amountPaid'] is! num ||
                  row['refundAmount'] is! num))) {
        throw const ServerFailure();
      }
      final policy = s['latePolicy'] as Map?;
      final paid = row['amountPaid'] as num? ?? 0;
      final refund = row['refundAmount'] as num? ?? 0;
      final settled = row['refundSettled'] as num? ?? 0;
      if (paid < 0 ||
          refund < 0 ||
          settled < 0 ||
          settled > refund ||
          refund > paid ||
          (s['bill'] as num? ?? 0) < 0) {
        throw const ServerFailure();
      }
      if (const {
            'Condition',
            'Payment',
            'Refund',
            'Repay',
            'Closed',
            'Resolved',
          }.contains(stage) &&
          s['deduction'] is! num) {
        throw const ServerFailure();
      }
      if (stage == 'Condition' && (s['bill'] is! num || s['added'] is! num)) {
        throw const ServerFailure();
      }
      if (stage == 'Receipt' && s['collected'] is! num) {
        throw const ServerFailure();
      }
      if (stage == 'Payment' && (s['due'] is! num || (s['due'] as num) <= 0)) {
        throw const ServerFailure();
      }
      final deduction = s['deduction'] as num? ?? 0;
      if (version.trim().isEmpty ||
          stage.isEmpty ||
          security < 0 ||
          deduction < 0 ||
          deduction > security) {
        throw const ServerFailure();
      }
      DateTime? time(String key) =>
          row[key] == null ? null : DateTime.parse(row[key] as String);
      return ServiceRecord(
        id: id,
        version: version,
        name: row['name'] as String,
        stage: stage,
        category: category,
        guests: s['guests'] as int?,
        holdMinutes: s['holdMinutes'] as int?,
        policy: policy == null
            ? null
            : (
                perHour: policy['perHour'] as num,
                graceMinutes: policy['graceMinutes'] as int,
                cap: policy['cap'] as num?,
              ),
        actions: (row['actions'] as List)
            .cast<String>()
            .where((action) => supportsTravelerAction(category, action))
            .toSet(),
        security: security,
        deduction: deduction,
        balance: s['balance'] as num? ?? 0,
        bill: s['bill'] as num? ?? 0,
        paid: paid,
        refundAmount: refund,
        refundSettled: settled,
        total: row['totalPrice'] as num? ?? 0,
        due: s['due'] as num? ?? 0,
        collected: s['collected'] as num? ?? 0,
        reported: s['reported'] as bool? ?? false,
        lateFee: s['lateFee'] as num? ?? 0,
        preview: row['lateFeePreview'] as num? ?? 0,
        added: s['added'] as num? ?? 0,
        outstanding: s['outstanding'] as num? ?? 0,
        startsAt: time('startsAt'),
        endsAt: time('endsAt'),
        issue: s['issue'] as String?,
        entries: [
          for (final e in (s['entries'] as List).cast<Map>())
            (
              action: e['action'] as String,
              role: e['role'] as String,
              at: DateTime.parse(e['at'] as String),
              note: e['note'] as String? ?? '',
              amount: e['amount'] as num? ?? 0,
            ),
        ],
        lines: [
          for (final line in (s['lines'] as List? ?? []).cast<Map>())
            (
              name: line['name'] as String,
              quantity: line['quantity'] as num,
              total: line['total'] as num,
            ),
        ],
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 403 || e.response?.statusCode == 404) {
        throw const PermissionFailure(
          'Biên bản không còn khả dụng hoặc bạn không có quyền xem.',
        );
      }
      if (e.response?.statusCode == 409) {
        throw const ConflictFailure(
          'Biên bản đã thay đổi. Hãy kiểm tra lại trước khi xác nhận.',
        );
      }
      throw ErrorMapper.toFailure(e);
    } catch (_) {
      throw const ServerFailure('Không đọc được biên bản dịch vụ.');
    }
  }
}
