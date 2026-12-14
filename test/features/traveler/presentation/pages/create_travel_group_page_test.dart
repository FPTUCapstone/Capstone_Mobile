import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/travel_group_details_route_args.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_invitation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_member_removal.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group_members.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_travel_group_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/create_travel_group_page.dart';
import 'package:trip_mate_mobile/shared/widgets/app_text_field.dart';

final class _MockRepository implements TravelGroupRepository {
  @override
  Future<GroupMemberRemoval> removeGroupMember({
    required int groupId,
    required int memberUserId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  String? lastSubmittedName;
  int? lastSubmittedItineraryId;
  List<int>? lastSubmittedMembers;

  @override
  Future<TravelGroup> createTravelGroup({
    required String name,
    required int itineraryId,
    required String idempotencyKey,
    List<int> memberUserIds = const [],
  }) async {
    lastSubmittedName = name;
    lastSubmittedItineraryId = itineraryId;
    lastSubmittedMembers = memberUserIds;
    return TravelGroup(id: 1, name: name);
  }

  @override
  Future<GroupInvitation> getOrCreateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<GroupInvitation> regenerateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<TravelGroup> joinTravelGroup({
    required String invitationCode,
    required String idempotencyKey,
  }) async {
    return const TravelGroup(id: 1, name: 'Test Group', inviteCode: 'ABC12345');
  }

  @override
  Future<TravelGroupMembers> getTravelGroupMembers({required int groupId}) =>
      throw UnimplementedError();
}

final class _FakeFriendshipRepository implements FriendshipRepository {
  @override
  Future<List<Friendship>> list() async => const [
    Friendship(
      userId: 202,
      displayName: 'Bạn A',
      status: FriendshipStatus.accepted,
      requestedByUserId: 1,
    ),
  ];

  @override
  Future<Friendship> update(int otherUserId, FriendshipAction action) =>
      throw UnimplementedError();
}

void main() {
  late _MockRepository repository;
  late CreateTravelGroupCubit cubit;

  setUp(() {
    repository = _MockRepository();
    cubit = CreateTravelGroupCubit(repository: repository);
  });

  tearDown(() {
    cubit.close();
  });

  Widget buildSubject({
    int itineraryId = 10,
    String itineraryTitle = 'Summer trip',
    FriendshipRepository? friendshipRepository,
  }) {
    return MaterialApp(
      home: BlocProvider<CreateTravelGroupCubit>.value(
        value: cubit,
        child: CreateTravelGroupPage(
          itineraryId: itineraryId,
          itineraryTitle: itineraryTitle,
          friendshipRepository:
              friendshipRepository ?? _FakeFriendshipRepository(),
        ),
      ),
    );
  }

  testWidgets('renders the selected itinerary as read-only association', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    final textFields = find.byType(AppTextField);
    expect(textFields, findsNWidgets(2));

    final nameField = tester.widget<AppTextField>(textFields.at(0));
    expect(nameField.controller?.text, isEmpty);

    final itineraryField = tester.widget<AppTextField>(textFields.at(1));
    expect(itineraryField.controller?.text, 'Summer trip');
    expect(itineraryField.readOnly, isTrue);
    expect(itineraryField.onTap, isNull);
  });

  testWidgets('shows MSG01 when submitting with an empty group name', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Tạo nhóm'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tạo nhóm'));
    await tester.pumpAndSettle();

    expect(find.text('Trường này là bắt buộc.'), findsOneWidget);
    expect(repository.lastSubmittedName, isNull);
  });

  testWidgets('binds an invalid itinerary error to the itinerary field only', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject(itineraryId: 0));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Da Nang Trip');
    await tester.scrollUntilVisible(
      find.text('Tạo nhóm'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tạo nhóm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final decorators = find.byType(InputDecorator);
    expect(decorators, findsNWidgets(2));
    expect(
      tester.widget<InputDecorator>(decorators.at(0)).decoration.errorText,
      isNull,
    );
    expect(
      tester.widget<InputDecorator>(decorators.at(1)).decoration.errorText,
      'Vui lòng chọn một lịch trình.',
    );
  });

  testWidgets('submits with the selected itinerary id and friend when valid', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextFormField);
    await tester.enterText(textFields.at(0), 'Da Nang Trip 2026');
    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('travel_group_friend_202')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Tạo nhóm'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tạo nhóm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(repository.lastSubmittedName, 'Da Nang Trip 2026');
    expect(repository.lastSubmittedItineraryId, 10);
    expect(repository.lastSubmittedMembers, [202]);
  });

  testWidgets('blocks creation when 0 friends are selected', (tester) async {
    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Solo Trip');
    await tester.scrollUntilVisible(
      find.text('Tạo nhóm'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tạo nhóm'));
    await tester.pumpAndSettle();

    expect(
      find.text('Vui lòng mời ít nhất 1 bạn bè để tạo nhóm du lịch.'),
      findsOneWidget,
    );
    expect(repository.lastSubmittedName, isNull);
  });

  testWidgets(
    'successful creation routes to details with trusted Host context',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/create',
        routes: [
          GoRoute(
            path: '/create',
            builder: (_, _) => BlocProvider<CreateTravelGroupCubit>.value(
              value: cubit,
              child: CreateTravelGroupPage(
                itineraryId: 10,
                itineraryTitle: 'Summer trip',
                friendshipRepository: _FakeFriendshipRepository(),
              ),
            ),
          ),
          GoRoute(
            path: '/groups/:groupId',
            name: AppRouteNames.travelGroupDetails,
            builder: (_, state) {
              final args = state.extra! as TravelGroupDetailsRouteArgs;
              return Text('${args.group.id}:${args.isHost}');
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Da Nang Trip');
      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('travel_group_friend_202')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Tạo nhóm'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Tạo nhóm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();

      expect(find.text('1:true'), findsOneWidget);
    },
  );
}
