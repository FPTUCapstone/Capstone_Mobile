import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';

void main() {
  DioException responseError({
    required int statusCode,
    Object? data,
    String path = '/travel-groups',
  }) {
    final request = RequestOptions(path: path);
    return DioException(
      requestOptions: request,
      response: Response<Object?>(
        requestOptions: request,
        statusCode: statusCode,
        data: data,
      ),
      type: DioExceptionType.badResponse,
    );
  }

  test('maps ValidationProblemDetails field errors', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 400,
        data: {
          'title': 'One or more validation errors occurred.',
          'errors': {
            'search': ['Search cannot exceed 200 characters.'],
          },
        },
      ),
    );

    expect(failure, isA<ValidationFailure>());
    expect((failure as ValidationFailure).fieldErrors['search'], [
      'Search cannot exceed 200 characters.',
    ]);
  });

  test('maps HTTP 404 to a generic NotFoundFailure', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 404,
        path: '/api/v1/pois',
        data: {
          'title': 'The requested point of interest was not found.',
          'errorCode': 'Poi.NotFound',
        },
      ),
    );

    expect(failure, isA<NotFoundFailure>());
    expect(failure.message, const NotFoundFailure().message);
  });

  test('maps a missing travel group itinerary to a safe not-found failure', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 404,
        data: {'errorCode': 'travel_group.itinerary_not_found'},
      ),
    );

    expect(failure, isA<NotFoundFailure>());
    expect(
      failure.message,
      'Không tìm thấy lịch trình đã chọn. Vui lòng chọn lịch trình khác.',
    );
  });

  test('maps travel group not found without leaking server details', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 404,
        data: {
          'title': 'Travel group was not found.',
          'detail': 'Internal lookup diagnostics',
          'errorCode': 'travel_group.group_not_found',
        },
      ),
    );

    expect(failure, isA<NotFoundFailure>());
    expect(failure.message, 'Không tìm thấy nội dung yêu cầu.');
  });

  test('maps HTTP 401 to AuthenticationFailure', () {
    final failure = ErrorMapper.toFailure(responseError(statusCode: 401));

    expect(failure, isA<AuthenticationFailure>());
  });

  test('maps HTTP 403 to PermissionFailure', () {
    final failure = ErrorMapper.toFailure(responseError(statusCode: 403));

    expect(failure, isA<PermissionFailure>());
  });

  test(
    'maps validation errors to ValidationFailure with the field message',
    () {
      final failure = ErrorMapper.toFailure(
        responseError(
          statusCode: 400,
          data: {
            'errors': {
              'GroupName': ['Group name is required.'],
            },
          },
        ),
      );

      expect(failure, isA<ValidationFailure>());
      expect(failure.message, 'Group name is required.');
    },
  );

  test('maps an idempotency payload mismatch to a safe validation message', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 400,
        data: {'errorCode': 'travel_group.idempotency_key_payload_mismatch'},
      ),
    );

    expect(failure, isA<ValidationFailure>());
    expect(
      failure.message,
      'Một yêu cầu trùng lặp với dữ liệu khác đang được xử lý. Vui lòng thử lại.',
    );
  });

  test(
    'maps HTTP 400 without a supported message to default ValidationFailure',
    () {
      final failure = ErrorMapper.toFailure(responseError(statusCode: 400));

      expect(failure, isA<ValidationFailure>());
      expect(failure.message, 'Dữ liệu nhập không hợp lệ.');
    },
  );

  test('does not expose an unmapped technical HTTP 400 detail', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 400,
        path: '/travel-groups/join',
        data: {
          'title': 'SqlException: Table not found',
          'detail': 'SqlException: Table not found',
        },
      ),
    );

    expect(failure, isA<ValidationFailure>());
    expect(failure.message, 'Dữ liệu nhập không hợp lệ.');
  });

  test('maps a connection failure to NetworkFailure', () {
    final request = RequestOptions(path: '/travel-groups');
    final failure = ErrorMapper.toFailure(
      DioException.connectionError(
        requestOptions: request,
        reason: 'Connection interrupted.',
      ),
    );

    expect(failure, isA<NetworkFailure>());
  });

  test('maps an active membership conflict with its group id', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 409,
        path: '/travel-groups/join',
        data: {
          'errorCode': 'travel_group.already_active_member',
          'extensions': {'groupId': 42},
        },
      ),
    );

    expect(failure, isA<ConflictFailure>());
    final conflict = failure as ConflictFailure;
    expect(conflict.message, 'Bạn đã là thành viên của nhóm du lịch này.');
    expect(conflict.groupId, 42);
  });

  test('maps an idempotency payload conflict to a safe message', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 409,
        data: {'errorCode': 'travel_group.idempotency_key_payload_mismatch'},
      ),
    );

    expect(failure, isA<ConflictFailure>());
    expect(
      failure.message,
      'Một yêu cầu trùng lặp với dữ liệu khác đang được xử lý. Vui lòng thử lại.',
    );
    expect(
      (failure as ConflictFailure).isIdempotencyKeyPayloadMismatch,
      isTrue,
    );
  });

  test('does not expose an unknown HTTP 409 detail', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 409,
        data: {
          'title': 'Internal SQL violation',
          'detail': 'Deadlock victim process 54',
        },
      ),
    );

    expect(failure, isA<ConflictFailure>());
    expect(failure.message, 'Đã xảy ra xung đột dữ liệu. Vui lòng thử lại.');
  });

  test('maps HTTP >= 500 to ServerFailure', () {
    final failure = ErrorMapper.toFailure(responseError(statusCode: 500));

    expect(failure, isA<ServerFailure>());
  });

  test('maps MSG127 to ServerFailure regardless of HTTP 400', () {
    final failure = ErrorMapper.toFailure(
      responseError(statusCode: 400, data: {'code': 'MSG127'}),
    );

    expect(failure, isA<ServerFailure>());
  });

  test('maps HTTP 429 to RateLimitFailure', () {
    final failure = ErrorMapper.toFailure(responseError(statusCode: 429));

    expect(failure, isA<RateLimitFailure>());
  });

  test('extracts an error code from every supported Backend envelope', () {
    final cases = <Object, String>{
      {'errorCode': 'TOP_LEVEL_ERROR_CODE'}: 'TOP_LEVEL_ERROR_CODE',
      {'code': 'TOP_LEVEL_CODE'}: 'TOP_LEVEL_CODE',
      {
        'extensions': {'errorCode': 'EXTENSION_ERROR_CODE'},
      }: 'EXTENSION_ERROR_CODE',
    };

    for (final entry in cases.entries) {
      expect(ErrorMapper.extractErrorCode(entry.key), entry.value);
    }
  });

  test('maps HTTP 404 to NotFoundFailure', () {
    final failure = ErrorMapper.toFailure(
      DioException(
        requestOptions: RequestOptions(path: '/itineraries/10'),
        response: Response(
          requestOptions: RequestOptions(path: '/itineraries/10'),
          statusCode: 404,
        ),
      ),
    );

    expect(failure, isA<NotFoundFailure>());
    expect(failure.message, 'Không tìm thấy nội dung yêu cầu.');
  });

  test('maps planning HTTP outcomes to safe business failures', () {
    Failure failureFor(int statusCode) => ErrorMapper.toFailure(
      DioException(
        requestOptions: RequestOptions(path: '/scheduling-requests'),
        response: Response(
          requestOptions: RequestOptions(path: '/scheduling-requests'),
          statusCode: statusCode,
        ),
      ),
    );

    expect(failureFor(409), isA<ConflictFailure>());
    expect(failureFor(422), isA<ConstraintFailure>());
    expect(failureFor(429), isA<RateLimitFailure>());
    expect(failureFor(429).message, isNot(contains('routing')));
  });

  // ADR-002 (G2): a CSP timeout without a plan is retryable, not infeasible.
  test('maps a generation timeout to a retryable service failure', () {
    for (final (path, code) in [
      ('/scheduling-requests', 'planning.generation_timeout'),
      ('/api/v1/itineraries/10/regenerate', 'itinerary.generation_timeout'),
    ]) {
      final failure = ErrorMapper.toFailure(
        DioException(
          requestOptions: RequestOptions(path: path),
          response: Response(
            requestOptions: RequestOptions(path: path),
            statusCode: 503,
            data: {
              'title':
                  'The itinerary could not be generated in time. Please try again.',
              'errorCode': code,
            },
          ),
        ),
      );

      expect(failure, isA<ServerFailure>());
      expect(failure.message, contains('Không thể tạo lịch trình kịp'));
      expect(failure.message, contains('thử lại'));
    }
  });

  test('preserves the safe planning reason for an infeasible request', () {
    final failure = ErrorMapper.toFailure(
      DioException(
        requestOptions: RequestOptions(path: '/scheduling-requests'),
        response: Response(
          requestOptions: RequestOptions(path: '/scheduling-requests'),
          statusCode: 422,
          data: {
            'title': 'The selected time is too short for the required stops.',
            'extensions': {'errorCode': 'planning.constraints_infeasible'},
          },
        ),
      ),
    );

    expect(failure, isA<ConstraintFailure>());
    expect(
      failure.message,
      'The selected time is too short for the required stops.',
    );
  });

  test('preserves the UC-11 infeasible itinerary reason', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 422,
        path: '/api/v1/itineraries/10/items',
        data: {
          'title': 'The selected order cannot produce an itinerary.',
          'errorCode': 'itinerary.constraints_infeasible',
        },
      ),
    );

    expect(failure, isA<ConstraintFailure>());
    expect(failure.message, 'The selected order cannot produce an itinerary.');
  });

  test('reads which stop does not fit from the problem details', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 422,
        path: '/api/v1/itineraries/10/items',
        data: {
          'title': 'A selected location does not fit the itinerary.',
          'errorCode': 'itinerary.stop_infeasible',
          'poiId': 88,
          'reason': 'ClosedAtArrival',
          'plannedArrival': '2026-10-18T09:40:00+00:00',
          'closesAt': '16:30',
          'overflowMinutes': 70,
          'overflowVnd': null,
        },
      ),
    );

    expect(failure, isA<StopInfeasibleFailure>());
    final stop = failure as StopInfeasibleFailure;
    expect(stop.poiId, 88);
    expect(stop.reason, 'ClosedAtArrival');
    expect(stop.plannedArrival, DateTime.utc(2026, 10, 18, 9, 40));
    expect(stop.closesAt, '16:30');
    expect(stop.overflowMinutes, 70);
    expect(stop.overflowVnd, isNull);
  });

  test('reads stop details nested under extensions too', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 422,
        data: {
          'extensions': {
            'errorCode': 'itinerary.stop_infeasible',
            'poiId': 12,
            'reason': 'ExceedsBudget',
            'overflowVnd': 50000.0,
          },
        },
      ),
    );

    expect(failure, isA<StopInfeasibleFailure>());
    expect((failure as StopInfeasibleFailure).poiId, 12);
    expect(failure.overflowVnd, 50000);
  });

  test('explains that regenerating found no other option', () {
    final failure = ErrorMapper.toFailure(
      responseError(
        statusCode: 422,
        path: '/api/v1/itineraries/10/regenerate',
        data: {'errorCode': 'itinerary.no_alternative'},
      ),
    );

    expect(failure, isA<ConstraintFailure>());
    expect(failure.message, contains('phương án tối ưu nhất'));
  });

  test(
    'TM-58: explains that a finished itinerary can no longer be adjusted',
    () {
      final failure = ErrorMapper.toFailure(
        responseError(
          statusCode: 422,
          path: '/api/v1/itineraries/10/items',
          data: {'errorCode': 'itinerary.invalid_state'},
        ),
      );

      expect(failure, isA<ConstraintFailure>());
      expect(
        failure.message,
        'Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm.',
      );
    },
  );
}
