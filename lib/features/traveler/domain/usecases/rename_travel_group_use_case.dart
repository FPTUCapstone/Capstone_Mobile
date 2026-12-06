import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rename_travel_group_repository.dart';

/// Validates and submits an Active Host rename for an itinerary travel group.
final class RenameTravelGroupUseCase {
  const RenameTravelGroupUseCase(this._repository);

  static const int maxNameLength = 150;

  final RenameTravelGroupRepository _repository;

  Future<({int groupId, String name})> call({
    required int groupId,
    required String name,
  }) async {
    if (groupId <= 0) {
      throw const ValidationFailure('Vui lòng chọn một nhóm du lịch hợp lệ.');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > maxNameLength) {
      throw const ValidationFailure(
        'Group name must be between 1 and 150 characters.',
      );
    }
    return _repository.renameTravelGroup(groupId: groupId, name: trimmed);
  }
}
