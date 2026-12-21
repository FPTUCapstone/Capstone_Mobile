import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:uuid/uuid.dart';

final class ServiceFollowupApi implements ServiceFollowupRepository {
  const ServiceFollowupApi(this._dio);
  final Dio _dio;
  static const _path = '/api/v1/traveler/service-booking-requests';

  static ServiceFollowupData? parse(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int || id <= 0) return null;
    DateTime? time(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    final start = time('startsAt');
    final proposed = time('suggestedStartAtUtc');
    final amount = json['estimatedAmount'];
    SuggestedSlot? slot;
    if (json['status'] == 'Rejected' &&
        start != null &&
        proposed != null &&
        amount is num) {
      slot = (
        start: start,
        end: time('endsAt'),
        proposed: proposed,
        until: time('suggestionValidUntilUtc'),
        original: amount,
        quote: json['suggestedAmount'] as num?,
      );
    }
    BookingRefund? refund;
    final total = json['refundAmount'];
    if ((json['refundStatus'] == 'Pending' ||
            json['refundStatus'] == 'Completed') &&
        total is num) {
      refund = (
        pending: json['refundStatus'] == 'Pending',
        total: total,
        settled: json['refundSettled'] as num? ?? 0,
        reported: json['refundReported'] as num? ?? 0,
        reference: json['refundReference'] as String?,
        version: json['refundVersion'] as String?,
        disputed: json['refundDisputedAt'] != null,
      );
    }
    if (slot == null && refund == null) return null;
    return ServiceFollowupData(id, slot: slot, refund: refund);
  }

  @override
  Future<int?> answer(int id, bool accept, num? quote) async {
    final path = '$_path/$id/suggestion/${accept ? 'accept' : 'decline'}';
    // The backend keys a single suggestion by original booking and answer.
    // Keep the UUID on retries even if refreshing the screen recreated the Cubit.
    final key = const Uuid().v5(Namespace.url.value, 'tripmate:$path');
    final result = await _post(
      path,
      options: Options(headers: {'Idempotency-Key': key}),
      query: accept ? {'expectedAmount': quote} : null,
    );
    final next = result is Map ? result['id'] : null;
    if (next is! int || next <= 0 || (accept ? next == id : next != id)) {
      throw const ServerFailure();
    }
    return accept ? next : null;
  }

  @override
  Future<void> review(int id, bool received, String version) async {
    final result = await _post(
      '$_path/$id/refund-review',
      body: {'decision': received ? 'received' : 'dispute', 'version': version},
    );
    if (result != true) throw const ServerFailure();
  }

  Future<dynamic> _post(
    String path, {
    Options? options,
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
  }) async {
    try {
      return (await _dio.post<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: options,
      )).data;
    } on DioException catch (e) {
      switch (e.response?.statusCode) {
        case 403:
        case 404:
          throw const PermissionFailure('Bạn không thể thao tác với đơn này.');
        case 409:
          throw const ConflictFailure(
            'Thông tin đơn đã thay đổi. Vui lòng kiểm tra lại.',
          );
        default:
          throw ErrorMapper.toFailure(e);
      }
    }
  }
}
