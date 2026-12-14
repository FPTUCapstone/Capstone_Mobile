import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/group_invitation_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/group_member_removal_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/leave_travel_group_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/travel_group_members_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/travel_group_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_invitation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_member_removal.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/leave_travel_group_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group_members.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/leave_travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rename_travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';

/// Concrete implementation of [TravelGroupRepository] that calls the REST API.
final class TravelGroupRepositoryImpl
    implements
        TravelGroupRepository,
        LeaveTravelGroupRepository,
        RenameTravelGroupRepository {
  const TravelGroupRepositoryImpl({required DioClient dioClient})
    : _dioClient = dioClient;

  final DioClient _dioClient;

  static const _path = '/api/v1/travel-groups';
  static const _joinPath = '/api/v1/travel-groups/join';

  @override
  Future<LeaveTravelGroupResult> leaveTravelGroup({
    required int groupId,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        '$_path/$groupId/leave',
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final data = response.data;
      if (data == null) throw const FormatException('Empty leave response.');
      final result = LeaveTravelGroupModel.fromJson(data).toEntity();
      if (result.groupId != groupId) {
        throw const FormatException('Mismatched leave group response.');
      }
      return result;
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<TravelGroup> createTravelGroup({
    required String name,
    required int itineraryId,
    required String idempotencyKey,
    List<int> memberUserIds = const [],
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        _path,
        data: {
          'groupName': name,
          'itineraryId': itineraryId,
          'memberUserIds': memberUserIds,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty travel group response.');
      }
      return TravelGroupModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<TravelGroup> joinTravelGroup({
    required String invitationCode,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        _joinPath,
        data: {'invitationCode': invitationCode.trim().toUpperCase()},
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty travel group response.');
      }
      return TravelGroupModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<GroupInvitation> getOrCreateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) => _sendInvitationRequest(
    path: '$_path/$groupId/invitation',
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<GroupInvitation> regenerateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) => _sendInvitationRequest(
    path: '$_path/$groupId/invitation/regenerate',
    idempotencyKey: idempotencyKey,
  );

  Future<GroupInvitation> _sendInvitationRequest({
    required String path,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        path,
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty group invitation response.');
      }
      return GroupInvitationModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<TravelGroupMembers> getTravelGroupMembers({
    required int groupId,
  }) async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '$_path/$groupId/members',
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty travel group members response.');
      }
      return TravelGroupMembersModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<GroupMemberRemoval> removeGroupMember({
    required int groupId,
    required int memberUserId,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.delete<Map<String, dynamic>>(
        '$_path/$groupId/members/$memberUserId',
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      if (response.statusCode != 200 || response.data == null) {
        throw const FormatException('Invalid member removal response.');
      }
      return GroupMemberRemovalModel.fromJson(response.data!).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<({int groupId, String name})> renameTravelGroup({
    required int groupId,
    required String name,
  }) async {
    try {
      final response = await _dioClient.dio.put<Map<String, dynamic>>(
        '$_path/$groupId/name',
        data: {'name': name},
      );
      final data = response.data;
      if (response.statusCode != 200 || data == null) {
        throw const FormatException('Invalid rename travel group response.');
      }
      final returnedGroupId = data['groupId'];
      final returnedName = data['name'];
      if (returnedGroupId is! int ||
          returnedGroupId != groupId ||
          returnedName is! String ||
          returnedName.trim().isEmpty) {
        throw const FormatException('Mismatched rename travel group response.');
      }
      return (groupId: returnedGroupId, name: returnedName);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }
}
