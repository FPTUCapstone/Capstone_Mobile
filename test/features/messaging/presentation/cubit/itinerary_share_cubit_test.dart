import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';

const _direct = ChatThreadRef(kind: ChatKind.direct, id: 7);
const _shareId = '12345678-1234-4234-8234-123456789abc';

void main() {
  test('recognizes only exact UUID snapshot markers', () {
    expect(itineraryShareId('tripmate:itinerary-share:$_shareId'), _shareId);
    for (final text in [
      'tripmate:itinerary-share:123',
      'prefix tripmate:itinerary-share:$_shareId',
      'tripmate:itinerary-share:$_shareId\n',
      'tripmate:itinerary-share:$_shareId trailing',
    ]) {
      expect(itineraryShareId(text), isNull);
    }
  });

  test(
    'lost response and reopening reuse UUID until selection changes',
    () async {
      final shares = _Shares();
      final trips = _Trips();
      final cubit = ItineraryShareCubit(
        shares,
        trips,
        userId: 7,
        retryStore: ItineraryShareRetryStore(),
        canShare: (_) => true,
      );
      addTearDown(cubit.close);
      await cubit.open(_direct);
      // The picker filters list canManage; POST owns authorization.
      expect(cubit.state.items.map((item) => item.itineraryId), [1, 2]);
      cubit.select(1);
      await cubit.share();
      expect(cubit.state.error, isNotNull);
      await cubit.open(_direct);
      await cubit.share();
      expect(shares.requestIds[0], shares.requestIds[1]);
      cubit.select(2);
      shares.fail = false;
      await cubit.share();
      expect(shares.requestIds[2], isNot(shares.requestIds[0]));
      expect(cubit.state.sent, isTrue);
      await cubit.share();
      expect(shares.requestIds, hasLength(3));
    },
  );

  test(
    'POST authorizes ownership and current conversation permission gates send',
    () async {
      final shares = _Shares()..fail = false;
      final trips = _Trips();
      var allowed = true;
      final cubit = ItineraryShareCubit(
        shares,
        trips,
        userId: 7,
        retryStore: ItineraryShareRetryStore(),
        canShare: (_) => allowed,
      );
      addTearDown(cubit.close);
      await cubit.open(_direct);
      cubit.select(1);
      shares.denied = true;
      await cubit.share();
      expect(shares.requestIds, hasLength(1));
      expect(cubit.state.error, isNotNull);
      shares.denied = false;
      allowed = false;
      await cubit.share();
      expect(shares.requestIds, hasLength(1));
    },
  );

  test('changing conversation creates a separate request', () async {
    final shares = _Shares();
    final trips = _Trips();
    final retryStore = ItineraryShareRetryStore();
    final cubit = ItineraryShareCubit(
      shares,
      trips,
      userId: 7,
      retryStore: retryStore,
      canShare: (_) => true,
    );
    addTearDown(cubit.close);
    await cubit.open(_direct);
    cubit.select(1);
    await cubit.share();
    const group = ChatThreadRef(kind: ChatKind.chatGroup, id: 7);
    await cubit.open(group);
    expect(cubit.state.selectedId, isNull);
    cubit.select(1);
    await cubit.share();
    expect(shares.requestIds.toSet(), hasLength(2));
    expect(shares.conversations, [_direct, group]);
    trips.deleted = true;
    await cubit.open(_direct);
    expect(cubit.state.selectedId, 1);
    await cubit.share();
    expect(shares.requestIds[2], shares.requestIds[0]);
    await cubit.close();
    final reopened = ItineraryShareCubit(
      shares,
      trips,
      userId: 7,
      retryStore: retryStore,
      canShare: (_) => true,
    );
    addTearDown(reopened.close);
    await reopened.open(_direct);
    await reopened.share();
    expect(shares.requestIds[3], shares.requestIds[0]);
    reopened.clearPendingRequests();
    final newSession = ItineraryShareCubit(
      shares,
      trips,
      userId: 7,
      retryStore: retryStore,
      canShare: (_) => true,
    );
    addTearDown(newSession.close);
    trips.deleted = false;
    await newSession.open(_direct);
    newSession.select(1);
    await newSession.share();
    expect(shares.requestIds[4], isNot(shares.requestIds[0]));
  });
}

class _Shares implements ItineraryShareRepository {
  var fail = true;
  var denied = false;
  final requestIds = <String>[];
  final conversations = <ChatThreadRef>[];
  @override
  Future<ItineraryShareReceipt> share({
    required int itineraryId,
    required ChatThreadRef conversation,
    required String clientRequestId,
  }) async {
    requestIds.add(clientRequestId);
    conversations.add(conversation);
    if (denied) throw const PermissionFailure();
    if (fail) throw const NetworkFailure();
    return const ItineraryShareReceipt(shareId: _shareId, messageId: 10);
  }

  @override
  Future<ItineraryShareSnapshot> snapshot(String shareId) =>
      throw UnimplementedError();
}

class _Trips implements ItineraryListRepository {
  var deleted = false;
  @override
  Future<ItinerarySummaryPage> listMine({
    int page = 1,
    int pageSize = 20,
    bool groupTrips = false,
  }) async => ItinerarySummaryPage(
    items: [
      for (var id = 1; !deleted && id <= 4; id++)
        ItinerarySummary(
          itineraryId: id,
          title: 'Trip $id',
          version: 1,
          status: 'Draft',
          validFrom: null,
          validTo: null,
          canManage: id <= 2,
          stopCount: 0,
          openNavigationSessionId: null,
        ),
    ],
    page: page,
    pageSize: pageSize,
    totalCount: 4,
  );
}
