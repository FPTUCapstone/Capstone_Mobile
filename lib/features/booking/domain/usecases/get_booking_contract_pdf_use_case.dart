import 'dart:typed_data';

import 'package:trip_mate_mobile/features/booking/domain/repositories/booking_repository.dart';

final class GetBookingContractPdfUseCase {
  const GetBookingContractPdfUseCase(this._repository);

  final BookingRepository _repository;

  Future<Uint8List> call(String id, {String? versionId}) =>
      _repository.getContractPdf(id, versionId: versionId);
}
