import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';

final class ServiceChangesApi implements ServiceChangesRepository {
  const ServiceChangesApi(this._dio);
  final Dio _dio;
  @override
  Future<ChangeView> read(int id) => _send(id);
  @override
  Future<ChangeView> propose(
    ChangeView view,
    ChangeDraft draft,
    ChangeOption? option,
  ) => _send(
    view.id,
    body: {
      'version': view.version,
      'startsAt': draft.start.toUtc().toIso8601String(),
      'endsAt': draft.end?.toUtc().toIso8601String(),
      'quantity': draft.quantity,
      'serviceId': draft.serviceId,
      'guests': ?draft.guests,
      'note': draft.note.trim(),
      'expectedTerms': ?option?.terms?.code,
      if (draft.serviceId != view.current.serviceId && option != null) ...{
        'expectedPriceAmount': option.price,
        'expectedPriceUnit': option.unit,
      },
    },
  );
  @override
  Future<ChangeView> decide(
    ChangeView view,
    int id,
    String decision,
    String reason,
  ) => _send(
    view.id,
    suffix: '/$id',
    body: {
      'version': view.version,
      'decision': decision,
      'reason': reason.isEmpty ? null : reason,
    },
  );

  Future<ChangeView> _send(
    int id, {
    String suffix = '',
    Map<String, dynamic>? body,
  }) async {
    final path = '/api/v1/traveler/service-ops/$id/changes$suffix';
    try {
      final response = body == null
          ? await _dio.get<dynamic>(path)
          : await _dio.post<dynamic>(path, data: body);
      final row = response.data as Map;
      final category = row['category'] as String;
      final version = row['version'] as String;
      if (row['id'] != id ||
          version.trim().isEmpty ||
          !const {'Hotel', 'Vehicle', 'Restaurant'}.contains(category)) {
        throw const FormatException();
      }
      return (
        id: id,
        category: category,
        version: version,
        name: row['serviceName'] as String,
        current: _draft(row, 'startsAt', 'endsAt'),
        total: _money(row['totalPrice']),
        prepaid: _money(row['netPrepaid']),
        mode: row['mode'] as String?,
        options: [
          for (final o in (row['options'] as List).cast<Map>())
            (
              id: o['id'] as int,
              name: o['name'] as String,
              price: _money(o['priceAmount']),
              unit: o['priceUnit'] as String,
              terms: _terms(o['terms'] as Map?),
            ),
        ],
        changes: [
          for (final item in (row['changes'] as List).cast<Map>()) _item(item),
        ],
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 403 || status == 404) {
        throw const PermissionFailure('Không thể truy cập đơn dịch vụ này.');
      }
      if (ErrorMapper.extractErrorCode(e.response?.data) ==
          'ServiceChange.NoCapacity') {
        throw const ConflictFailure(
          'Không còn đủ chỗ. Đơn hiện tại được giữ nguyên.',
        );
      }
      if (status == 409) {
        throw const ConflictFailure(
          'Đơn, giá hoặc điều kiện dịch vụ đã thay đổi. Kiểm tra lại trước khi tiếp tục.',
        );
      }
      throw ErrorMapper.toFailure(e);
    } catch (_) {
      throw const ServerFailure('Không đọc được thông tin thay đổi đơn.');
    }
  }

  static num _money(dynamic value) {
    if (value is! num || !value.isFinite || value < 0) {
      throw const FormatException();
    }
    return value;
  }

  static DateTime _time(dynamic value) {
    final dt = DateTime.parse(value as String);
    if (!dt.isUtc) throw const FormatException();
    return dt;
  }

  static ChangeDraft _draft(
    Map row,
    String from,
    String to, {
    bool old = false,
  }) => (
    start: _time(row[from]),
    end: row[to] == null ? null : _time(row[to]),
    quantity: row[old ? 'oldQuantity' : 'quantity'] as int,
    serviceId: row[old ? 'oldServiceId' : 'serviceId'] as int,
    guests: row[old ? 'oldGuests' : 'guests'] as int?,
    note: old ? '' : row['note'] as String? ?? '',
  );
  static ChangeTerms? _terms(Map? t) {
    if (t == null) return null;
    final p = t['policy'] as Map?;
    return (
      security: _money(t['securityPerUnit']),
      code: t['code'] as String?,
      policy: p == null
          ? null
          : (
              perHour: _money(p['perHour']),
              grace: p['graceMinutes'] as int,
              cap: p['cap'] == null ? null : _money(p['cap']),
            ),
    );
  }

  static ChangeItem _item(Map item) {
    final c = item['change'] as Map;
    final by = c['by'] as String;
    final status = c['status'] as String;
    final allowed = switch (by) {
      'provider' => const {'accept', 'reject'},
      'traveler' => const {'withdraw'},
      _ => const <String>{},
    };
    return (
      id: c['id'] as int,
      by: by,
      status: status,
      name: c['serviceName'] as String,
      expiresAt: _time(c['expiresAt']),
      previous: _draft(c, 'oldStart', 'oldEnd', old: true),
      proposed: _draft(c, 'start', 'end'),
      amount: _money(c['amount']),
      oldAmount: _money(c['oldAmount']),
      refund: _money(c['refund'] ?? 0),
      due: _money(c['due'] ?? 0),
      extension: c['extension'] == true,
      reason: c['reason'] as String?,
      terms: _terms(c['terms'] as Map?),
      actions: status == 'Pending'
          ? (item['actions'] as List)
                .cast<String>()
                .where(allowed.contains)
                .toSet()
          : <String>{},
    );
  }
}
