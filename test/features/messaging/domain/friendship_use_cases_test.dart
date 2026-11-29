import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/usecases/friendship_use_cases.dart';

void main() {
  test('pending recipient accepts/declines; sender only cancels', () async {
    final repo = FakeFriendships();
    final useCases = FriendshipUseCases(repo);
    for (final sender in [7, 8]) {
      final friendship = Friendship(
        userId: 8,
        displayName: 'An',
        status: FriendshipStatus.pending,
        requestedByUserId: sender,
      );
      for (final action in FriendshipAction.values) {
        final allowed = sender == 7
            ? action == FriendshipAction.cancel
            : action == FriendshipAction.accept ||
                  action == FriendshipAction.decline;
        final result = useCases.update(
          currentUserId: 7,
          otherUserId: 8,
          action: action,
          friendship: friendship,
        );
        if (allowed) {
          await result;
        } else {
          await expectLater(result, throwsA(isA<ValidationFailure>()));
        }
      }
    }
    expect(repo.actions, [
      FriendshipAction.cancel,
      FriendshipAction.accept,
      FriendshipAction.decline,
    ]);
  });
  test(
    'new requests and accepted removals validate identity and state',
    () async {
      final repo = FakeFriendships();
      final useCases = FriendshipUseCases(repo);
      await useCases.update(
        currentUserId: 7,
        otherUserId: 8,
        action: FriendshipAction.request,
      );
      final friend = Friendship(
        userId: 8,
        displayName: 'An',
        status: FriendshipStatus.accepted,
        requestedByUserId: 7,
      );
      await useCases.update(
        currentUserId: 7,
        otherUserId: 8,
        action: FriendshipAction.remove,
        friendship: friend,
      );
      await expectLater(
        useCases.update(
          currentUserId: 7,
          otherUserId: 7,
          action: FriendshipAction.request,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        useCases.update(
          currentUserId: 7,
          otherUserId: 9,
          action: FriendshipAction.remove,
          friendship: friend,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(repo.actions, [FriendshipAction.request, FriendshipAction.remove]);
    },
  );
}

class FakeFriendships implements FriendshipRepository {
  List<Friendship> rows = [];
  final actions = <FriendshipAction>[];
  Future<List<Friendship>>? response;
  Future<void>? updateResponse;
  Object? failure;
  @override
  Future<List<Friendship>> list() async {
    final pending = response;
    return pending == null ? rows : await pending;
  }

  @override
  Future<void> update(int otherUserId, FriendshipAction action) async {
    if (failure case final Object error) throw error;
    actions.add(action);
    await updateResponse;
    if (action == FriendshipAction.remove ||
        action == FriendshipAction.cancel ||
        action == FriendshipAction.decline) {
      rows = rows.where((row) => row.userId != otherUserId).toList();
    }
  }
}
