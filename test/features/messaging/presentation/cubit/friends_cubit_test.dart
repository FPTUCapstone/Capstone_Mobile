import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/usecases/friendship_use_cases.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/friends_cubit.dart';

import '../../domain/friendship_use_cases_test.dart' show FakeFriendships;
import 'messenger_cubit_test.dart' show TestRepository;

class SearchRepository extends TestRepository {
  final searches = <String, Completer<List<ChatUser>>>{};
  @override
  Future<List<ChatUser>> searchUsers(String query) =>
      (searches[query] = Completer<List<ChatUser>>()).future;
}

void main() {
  test(
    'latest list wins and a mutation completing after close is ignored',
    () async {
      final first = Completer<List<Friendship>>();
      final second = Completer<List<Friendship>>();
      final repo = FakeFriendships()..response = first.future;
      final cubit = FriendsCubit(
        FriendshipUseCases(repo),
        MessagingUseCases(TestRepository()),
        7,
      );
      final oldLoad = cubit.load();
      repo.response = second.future;
      final newLoad = cubit.load();
      const incoming = Friendship(
        userId: 8,
        displayName: 'An',
        status: FriendshipStatus.pending,
        requestedByUserId: 8,
      );
      second.complete([incoming]);
      await newLoad;
      first.complete([]);
      await oldLoad;
      expect(cubit.state.friendships, [incoming]);
      final saved = Completer<void>();
      repo.updateResponse = saved.future;
      final mutation = cubit.update(
        const ChatUser(userId: 8, displayName: 'An'),
        FriendshipAction.accept,
      );
      await cubit.close();
      saved.complete();
      await mutation;
    },
  );

  test(
    'crossed request reload preserves the authoritative requester',
    () async {
      final repo = FakeFriendships();
      final cubit = FriendsCubit(
        FriendshipUseCases(repo),
        MessagingUseCases(TestRepository()),
        7,
      );
      addTearDown(cubit.close);
      await cubit.load();
      repo.rows = [
        const Friendship(
          userId: 8,
          displayName: 'An',
          status: FriendshipStatus.pending,
          requestedByUserId: 8,
        ),
      ];
      await cubit.update(
        const ChatUser(userId: 8, displayName: 'An'),
        FriendshipAction.request,
      );
      expect(cubit.state.friendships.single.requestedByUserId, 8);
      expect(cubit.state.friendships.single.actionsFor(7), [
        FriendshipAction.accept,
        FriendshipAction.decline,
      ]);
    },
  );

  test('latest search wins and self is excluded', () async {
    final search = SearchRepository();
    final cubit = FriendsCubit(
      FriendshipUseCases(FakeFriendships()),
      MessagingUseCases(search),
      7,
    );
    addTearDown(cubit.close);
    final first = cubit.search('0999000048');
    final second = cubit.search('0999000049');
    search.searches['0999000049']!.complete(const [
      ChatUser(userId: 7, displayName: 'Me'),
      ChatUser(userId: 8, displayName: 'Anh'),
    ]);
    await second;
    search.searches['0999000048']!.complete(const [
      ChatUser(userId: 9, displayName: 'An'),
    ]);
    await first;
    expect(cubit.state.results.single.userId, 8);
  });
  test('close ignores pending load and search completions', () async {
    final response = Completer<List<Friendship>>();
    final repo = FakeFriendships()..response = response.future;
    final search = SearchRepository();
    final cubit = FriendsCubit(
      FriendshipUseCases(repo),
      MessagingUseCases(search),
      7,
    );
    final load = cubit.load();
    final lookup = cubit.search('0999000048');
    await cubit.close();
    response.complete([]);
    search.searches['0999000048']!.complete([]);
    await Future.wait([load, lookup]);
  });
  test(
    'failed load blocks mutations until explicit successful retry',
    () async {
      final response = Completer<List<Friendship>>();
      final repo = FakeFriendships()..response = response.future;
      final cubit = FriendsCubit(
        FriendshipUseCases(repo),
        MessagingUseCases(TestRepository()),
        7,
      );
      addTearDown(cubit.close);
      final load = cubit.load();
      response.completeError(const NetworkFailure());
      await load;
      const user = ChatUser(userId: 8, displayName: 'An');
      await cubit.update(user, FriendshipAction.request);
      expect(repo.actions, isEmpty);
      expect(cubit.state.error, isNotNull);
      repo.response = null;
      await cubit.load();
      repo.failure = const ServerFailure();
      await cubit.update(user, FriendshipAction.request);
      expect(cubit.state.actionError, isNotNull);
      expect(cubit.state.friendships, isEmpty);
      repo.failure = null;
      await cubit.update(user, FriendshipAction.request);
      expect(repo.actions, [FriendshipAction.request]);
    },
  );
}
