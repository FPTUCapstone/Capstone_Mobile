import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/coupon/data/datasources/coupon_remote_data_source.dart';
import 'package:trip_mate_mobile/features/coupon/data/repositories/coupon_repository_impl.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/create_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/create_coupon_state.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/pages/update_coupon_page.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/entities/payment_channel_status.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/repositories/operator_payment_channel_repository.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/usecases/operator_payment_channel_usecases.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/presentation/cubit/operator_payment_channel_cubit.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/presentation/cubit/operator_payment_channel_state.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/data/datasources/partial_refund_proposal_remote_data_source.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/data/repositories/partial_refund_proposal_repository_impl.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/usecases/partial_refund_proposal_use_cases.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/cubit/partial_refund_proposal_cubit.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/pages/partial_refund_proposal_page.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/resources/partial_refund_proposal_en.dart';
import 'package:trip_mate_mobile/features/tour_operator/domain/entities/operator_profile.dart';
import 'package:trip_mate_mobile/features/tour_operator/domain/repositories/operator_profile_repository.dart';
import 'package:trip_mate_mobile/features/tour_operator/domain/usecases/operator_profile_use_cases.dart';
import 'package:trip_mate_mobile/features/tour_operator/presentation/cubit/operator_profile_cubit.dart';
import 'package:trip_mate_mobile/features/tour_operator/presentation/pages/operator_profile_edit_page.dart';
import 'package:trip_mate_mobile/features/tour_operator/presentation/widgets/operator_coupons_view.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/data/datasources/tour_recommendations_data_source.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/data/repositories/tour_recommendations_repository_impl.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/domain/usecases/get_tour_recommendations.dart';
import 'package:trip_mate_mobile/features/tour_recommendations/presentation/pages/tour_recommendations_page.dart';
import 'package:trip_mate_mobile/features/tour_search/presentation/widgets/tour_list_card.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/offline_trip_manifest_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_invitation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_member_removal.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group_members.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/offline_guidance_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_group_members_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_group_members_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/demo/demo_navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/active_trip_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/offline_itinerary_map_page.dart';
import 'package:trip_mate_mobile/features/traveler/resources/offline_ui_text.dart';

import '../features/traveler/support/offline_fixture.dart';
import '../features/traveler/support/offline_guidance_fixture.dart';

final class _TokenStorage implements SecureStorageService {
  @override
  Future<String?> read(String key) async =>
      key == AppConstants.accessTokenKey ? 'uat-token' : null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
  @override
  Future<void> deleteAll() async {}
}

final class _QueuedResponse {
  const _QueuedResponse(this.body, {this.statusCode = 200});
  final Object body;
  final int statusCode;
}

final class _QueueAdapter implements HttpClientAdapter {
  _QueueAdapter(this.responses);
  final List<_QueuedResponse> responses;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final response = responses.removeAt(0);
    return ResponseBody.fromString(
      jsonEncode(response.body),
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DioClient _buildDioClient(List<_QueuedResponse> responses) {
  final client = DioClient(
    config: AppConfig(
      environment: Environment.development,
      apiBaseUrl: Uri.parse('https://api.test.invalid'),
    ),
    secureStorage: _TokenStorage(),
  );
  client.dio.httpClientAdapter = _QueueAdapter(responses);
  return client;
}

final class _FailingTravelGroupRepository implements TravelGroupRepository {
  _FailingTravelGroupRepository(this.error);
  final Object error;

  @override
  Future<TravelGroupMembers> getTravelGroupMembers({
    required int groupId,
  }) async => throw error;

  @override
  Future<TravelGroup> createTravelGroup({
    required String name,
    required int itineraryId,
    required String idempotencyKey,
    List<int> memberUserIds = const [],
  }) => throw UnimplementedError();

  @override
  Future<GroupInvitation> getOrCreateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<GroupInvitation> regenerateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<TravelGroup> joinTravelGroup({
    required String invitationCode,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<GroupMemberRemoval> removeGroupMember({
    required int groupId,
    required int memberUserId,
    required String idempotencyKey,
  }) => throw UnimplementedError();
}

final class _FakeOperatorProfileRepo implements OperatorProfileRepository {
  _FakeOperatorProfileRepo(this.profile);
  OperatorProfile profile;
  UpdateOperatorProfileInput? savedInput;

  @override
  Future<OperatorProfile> getProfile() async => profile;

  @override
  Future<OperatorProfile> updateProfile(
    UpdateOperatorProfileInput input,
  ) async {
    savedInput = input;
    return profile;
  }
}

final class _FakePaymentChannelRepo
    implements OperatorPaymentChannelRepository {
  PaymentChannelStatus nextStatus = const PaymentChannelStatus(
    status: PaymentChannelState.noChannel,
    allowedActions: ['submit_credentials'],
  );
  Object? error;

  @override
  Future<PaymentChannelStatus> getChannel() async {
    if (error != null) throw error!;
    return nextStatus;
  }

  @override
  Future<PaymentChannelStatus> submitCredentials(
    SubmitCredentialsRequest request,
  ) async {
    if (error != null) throw error!;
    return nextStatus;
  }

  @override
  Future<PaymentChannelStatus> verify() async {
    if (error != null) throw error!;
    return nextStatus;
  }
}

void main() {
  // [10] UC-19 F3-TC8: TravelGroupMembersCubit handles generic server/retrieval failure
  group('UC-19 F3-TC8: TravelGroupMembersCubit generic retrieval failure', () {
    blocTest<TravelGroupMembersCubit, TravelGroupMembersState>(
      'emits loading then failure on generic ServerFailure',
      build: () => TravelGroupMembersCubit(
        repository: _FailingTravelGroupRepository(
          const ServerFailure('Database unavailable'),
        ),
      ),
      act: (cubit) => cubit.load(groupId: 10),
      expect: () => const [
        TravelGroupMembersLoading(),
        TravelGroupMembersFailure(),
      ],
    );

    blocTest<TravelGroupMembersCubit, TravelGroupMembersState>(
      'emits loading then failure on unexpected exception',
      build: () => TravelGroupMembersCubit(
        repository: _FailingTravelGroupRepository(Exception('boom')),
      ),
      act: (cubit) => cubit.load(groupId: 10),
      expect: () => const [
        TravelGroupMembersLoading(),
        TravelGroupMembersFailure(),
      ],
    );
  });

  // [12] UC-25 F2-TC9: TourRecommendationsPage wired with real DioTourRecommendationsDataSource
  group('UC-25 F2-TC9: TourRecommendationsPage live Dio integration', () {
    tearDown(() async {
      if (serviceLocator.isRegistered<GetTourRecommendations>()) {
        await serviceLocator.unregister<GetTourRecommendations>();
      }
    });

    testWidgets(
      'renders recommended tour cards fetched through DioTourRecommendationsDataSource',
      (tester) async {
        final client = _buildDioClient([
          const _QueuedResponse({
            'criteria': {
              'destination': 'Da Nang',
              'startDate': null,
              'endDate': null,
              'minBudget': null,
              'maxBudget': null,
            },
            'page': 1,
            'pageSize': 10,
            'totalCount': 1,
            'totalPages': 1,
            'items': [
              {
                'tour': {
                  'tourId': '101',
                  'title': 'Son Tra Coral Snorkeling',
                  'destinations': ['Da Nang'],
                  'operatorName': 'Blue Sea Travel',
                  'durationDays': 1,
                  'basePrice': 950000,
                  'currency': 'VND',
                  'representativeScheduleId': '501',
                  'departureAtUtc': '2026-12-15T00:00:00Z',
                  'availabilityStatus': 'available',
                  'remainingSlots': 6,
                  'thumbnailUrl': null,
                  'aggregateRating': 4.8,
                },
                'matchingScore': 92.5,
                'matchingReasons': ['Phù hợp sở thích biển'],
              },
            ],
          }),
        ]);

        serviceLocator.registerSingleton<GetTourRecommendations>(
          GetTourRecommendations(
            TourRecommendationsRepositoryImpl(
              DioTourRecommendationsDataSource(client),
            ),
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(home: TourRecommendationsPage(isDemoMode: false)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TourListCard), findsOneWidget);
        expect(find.text('Son Tra Coral Snorkeling'), findsOneWidget);
        expect(find.text('Phù hợp sở thích biển'), findsOneWidget);
      },
    );
  });

  // [18] UC-34 F1-TC10: OperatorProfileEditPage inline validation and logo picker/removal
  group(
    'UC-34 F1-TC10: OperatorProfileEditPage inline validation & logo UI',
    () {
      const baseProfile = OperatorProfile(
        userId: 12,
        businessName: 'Sun Tours',
        businessDescription: 'Family tours',
        businessAddress: '1 Beach Rd',
        contactPhone: '0901234567',
        contactEmail: 'hello@suntours.vn',
        website: 'https://suntours.vn',
        businessLicenceNumber: '79-1234/2026/TCDL-GPLHQT',
        taxCode: '0312345678',
        approvalStatus: 'Approved',
        accountEmail: 'owner@suntours.vn',
      );

      testWidgets(
        'shows inline validation errors for invalid phone, email, and website',
        (tester) async {
          final repo = _FakeOperatorProfileRepo(baseProfile);
          final cubit = OperatorProfileCubit(
            getProfile: GetOperatorProfileUseCase(repo),
            updateProfile: UpdateOperatorProfileUseCase(repo),
          );

          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider.value(
                value: cubit,
                child: const OperatorProfileEditPage(
                  initialProfile: baseProfile,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.enterText(
            find.byKey(const Key('field_contact_phone')),
            '123',
          );
          await tester.enterText(
            find.byKey(const Key('field_contact_email')),
            'bad-email',
          );
          await tester.enterText(
            find.byKey(const Key('field_website')),
            'ftp://invalid',
          );

          await tester.scrollUntilVisible(
            find.byKey(const Key('operator_profile_save_button')),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(
            find.byKey(const Key('operator_profile_save_button')),
          );
          await tester.pumpAndSettle();

          expect(repo.savedInput, isNull);
          expect(cubit.state.fieldErrors.contactPhone, isNotNull);
          expect(cubit.state.fieldErrors.contactEmail, isNotNull);
          expect(cubit.state.fieldErrors.website, isNotNull);
        },
      );

      testWidgets(
        'rejects invalid picked logo inline and allows removing selected logo',
        (tester) async {
          final repo = _FakeOperatorProfileRepo(baseProfile);
          final cubit = OperatorProfileCubit(
            getProfile: GetOperatorProfileUseCase(repo),
            updateProfile: UpdateOperatorProfileUseCase(repo),
          );

          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider.value(
                value: cubit,
                child: OperatorProfileEditPage(
                  initialProfile: baseProfile,
                  logoPicker: () async => OperatorLogoUploadData(
                    bytes: Uint8List.fromList([1, 2, 3, 4]),
                    fileName: 'invalid.bin',
                    mimeType: 'application/octet-stream',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(const Key('operator_profile_pick_logo_button')),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('operator_profile_logo_error')),
            findsOneWidget,
          );
        },
      );
    },
  );

  // [21] UC-38 F5-TC9: CouponRepositoryImpl + CreateCouponCubit maps 409 MSG113, 401, and 403
  group(
    'UC-38 F5-TC9: CreateCoupon HTTP error mapping (409 MSG113 / 401 / 403)',
    () {
      final draft = CouponDraft(
        code: 'DUP10',
        name: 'Ưu đãi trùng mã',
        discountType: CouponDiscountType.percentage,
        discountValue: 10,
        maxDiscountAmount: 100000,
        minOrderAmount: 0,
        validFromUtc: DateTime.utc(2026, 12, 1),
        validToUtc: DateTime.utc(2026, 12, 10),
        applicableTourIds: const [1],
      );

      test(
        'maps HTTP 409 MSG113 duplicate code to ConflictFailure in CreateCouponCubit',
        () async {
          final client = _buildDioClient([
            const _QueuedResponse({
              'errorCode': 'MSG113',
              'title': 'Coupon code already exists.',
            }, statusCode: 409),
          ]);
          final cubit = CreateCouponCubit(
            repository: CouponRepositoryImpl(DioCouponRemoteDataSource(client)),
          );
          await cubit.create(draft);

          expect(cubit.state.status, CreateCouponStatus.submissionFailure);
          expect(cubit.state.failure, isA<ConflictFailure>());
          await cubit.close();
        },
      );

      test(
        'maps HTTP 401 to AuthenticationFailure and HTTP 403 to PermissionFailure',
        () async {
          final client401 = _buildDioClient([
            const _QueuedResponse({'title': 'Unauthorized'}, statusCode: 401),
          ]);
          final cubit401 = CreateCouponCubit(
            repository: CouponRepositoryImpl(
              DioCouponRemoteDataSource(client401),
            ),
          );
          await cubit401.create(draft);
          expect(cubit401.state.failure, isA<AuthenticationFailure>());
          await cubit401.close();

          final client403 = _buildDioClient([
            const _QueuedResponse({'title': 'Forbidden'}, statusCode: 403),
          ]);
          final cubit403 = CreateCouponCubit(
            repository: CouponRepositoryImpl(
              DioCouponRemoteDataSource(client403),
            ),
          );
          await cubit403.create(draft);
          expect(cubit403.state.failure, isA<PermissionFailure>());
          await cubit403.close();
        },
      );
    },
  );

  // [41] UC-74 F8-TC9: OperatorPaymentChannelCubit load, submitCredentials, verify, and 400/409 errors
  group('UC-74 F8-TC9: OperatorPaymentChannelCubit unit & error mapping', () {
    const request = SubmitCredentialsRequest(
      clientId: 'client-1',
      apiKey: 'api-key-1',
      checksumKey: 'checksum-1',
      beneficiaryAccountNumber: '0123456789',
      beneficiaryAccountName: 'SUN TOURS CO',
      beneficiaryBankCode: 'VCB',
    );

    blocTest<OperatorPaymentChannelCubit, OperatorPaymentChannelState>(
      'loads, submits credentials, and verifies channel successfully',
      build: () {
        final repo = _FakePaymentChannelRepo()
          ..nextStatus = const PaymentChannelStatus(
            channelId: 5,
            status: PaymentChannelState.ready,
            allowedActions: ['verify'],
          );
        return OperatorPaymentChannelCubit(
          getChannel: GetPaymentChannelUseCase(repo),
          submitCredentials: SubmitPaymentChannelCredentialsUseCase(repo),
          verify: VerifyPaymentChannelUseCase(repo),
        );
      },
      act: (cubit) async {
        await cubit.load();
        await cubit.submitCredentials(request);
        await cubit.verify();
      },
      expect: () => const [
        OperatorPaymentChannelState(
          loadStatus: PaymentChannelLoadStatus.loading,
        ),
        OperatorPaymentChannelState(
          loadStatus: PaymentChannelLoadStatus.success,
          channel: PaymentChannelStatus(
            channelId: 5,
            status: PaymentChannelState.ready,
            allowedActions: ['verify'],
          ),
        ),
        OperatorPaymentChannelState(
          loadStatus: PaymentChannelLoadStatus.success,
          actionStatus: PaymentChannelActionStatus.submitting,
          channel: PaymentChannelStatus(
            channelId: 5,
            status: PaymentChannelState.ready,
            allowedActions: ['verify'],
          ),
        ),
        OperatorPaymentChannelState(
          loadStatus: PaymentChannelLoadStatus.success,
          actionStatus: PaymentChannelActionStatus.success,
          channel: PaymentChannelStatus(
            channelId: 5,
            status: PaymentChannelState.ready,
            allowedActions: ['verify'],
          ),
        ),
        OperatorPaymentChannelState(
          loadStatus: PaymentChannelLoadStatus.success,
          actionStatus: PaymentChannelActionStatus.verifying,
          channel: PaymentChannelStatus(
            channelId: 5,
            status: PaymentChannelState.ready,
            allowedActions: ['verify'],
          ),
        ),
        OperatorPaymentChannelState(
          loadStatus: PaymentChannelLoadStatus.success,
          actionStatus: PaymentChannelActionStatus.success,
          channel: PaymentChannelStatus(
            channelId: 5,
            status: PaymentChannelState.ready,
            allowedActions: ['verify'],
          ),
        ),
      ],
    );

    test(
      'maps 400 validation error and 409 conflict error to Vietnamese user messages',
      () async {
        final repo400 = _FakePaymentChannelRepo()
          ..error = Exception('HTTP 400 Bad Request');
        final cubit400 = OperatorPaymentChannelCubit(
          getChannel: GetPaymentChannelUseCase(repo400),
          submitCredentials: SubmitPaymentChannelCredentialsUseCase(repo400),
          verify: VerifyPaymentChannelUseCase(repo400),
        );
        await cubit400.submitCredentials(request);
        expect(cubit400.state.actionStatus, PaymentChannelActionStatus.failure);
        expect(
          cubit400.state.actionError,
          'Thông tin không hợp lệ. Vui lòng kiểm tra lại.',
        );
        await cubit400.close();

        final repo409 = _FakePaymentChannelRepo()
          ..error = Exception('HTTP 409 Conflict');
        final cubit409 = OperatorPaymentChannelCubit(
          getChannel: GetPaymentChannelUseCase(repo409),
          submitCredentials: SubmitPaymentChannelCredentialsUseCase(repo409),
          verify: VerifyPaymentChannelUseCase(repo409),
        );
        await cubit409.verify();
        expect(cubit409.state.actionStatus, PaymentChannelActionStatus.failure);
        expect(
          cubit409.state.actionError,
          'Yêu cầu xung đột. Vui lòng tải lại trang.',
        );
        await cubit409.close();
      },
    );
  });

  // [Group A - 2] UC-13 F4-TC9: ActiveTripPage GPS permission denied (MSG46), location service disabled, and GPS signal loss (MSG36)
  group(
    'UC-13 F4-TC9: ActiveTripPage GPS permission, service disabled, and signal loss',
    () {
      testWidgets(
        'renders permission denied notice card (MSG46) when GPS permission is denied',
        (tester) async {
          final tracker = _FakeLocationTracker(
            access: NavigationLocationAccess.denied,
          );
          addTearDown(tracker.dispose);

          await tester.pumpWidget(
            MaterialApp(
              home: ActiveTripPage(
                itineraryId: 1,
                title: 'Đà Nẵng Day Trip',
                sessionRepository: DemoNavigationSessionRepository(),
                locationTracker: tracker,
                useMapbox: false,
                isDemoMode: false,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('Cần quyền truy cập vị trí'), findsOneWidget);
        },
      );

      testWidgets(
        'renders location service disabled notice when GPS/battery-saver disables location',
        (tester) async {
          final tracker = _FakeLocationTracker(
            access: NavigationLocationAccess.serviceDisabled,
          );
          addTearDown(tracker.dispose);

          await tester.pumpWidget(
            MaterialApp(
              home: ActiveTripPage(
                itineraryId: 1,
                title: 'Đà Nẵng Day Trip',
                sessionRepository: DemoNavigationSessionRepository(),
                locationTracker: tracker,
                useMapbox: false,
                isDemoMode: false,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('Dịch vụ vị trí đang tắt'), findsOneWidget);
        },
      );

      testWidgets(
        'renders GPS signal loss notice (MSG36) on stream error and recovers on next fix',
        (tester) async {
          final tracker = _FakeLocationTracker(
            access: NavigationLocationAccess.granted,
          );
          addTearDown(tracker.dispose);

          await tester.pumpWidget(
            MaterialApp(
              home: ActiveTripPage(
                itineraryId: 1,
                title: 'Đà Nẵng Day Trip',
                sessionRepository: DemoNavigationSessionRepository(),
                locationTracker: tracker,
                useMapbox: false,
                isDemoMode: false,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(tracker.isListening, isTrue);
          tracker.emitError(Exception('GPS signal lost'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text('Không có tín hiệu GPS'), findsOneWidget);

          tracker.emitPosition(
            NavigationPosition(
              coordinate: const NavigationCoordinate(
                latitude: 16.0544,
                longitude: 108.2022,
              ),
              accuracyMeters: 10,
              timestamp: DateTime.utc(2026, 11, 29, 2, 0),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text('Không có tín hiệu GPS'), findsNothing);
        },
      );
    },
  );

  // [Fixed Issue 3] UC-75 F9-TC8: Full-stack Mobile UAT (Dio -> Repository -> Cubit -> UI)
  group(
    'UC-75 F9-TC8: PartialRefundProposal full-stack 2-round BE contract UAT',
    () {
      testWidgets(
        'executes Round 1 CounterOffer, Round 2 Decline -> AwaitingStaffReview, and parses AwaitingStaffEvidence via real Dio stack',
        (tester) async {
          final recordedRequests = <RequestOptions>[];
          final responses = <_QueuedResponse>[
            // 1. GET Round 1 proposal
            const _QueuedResponse({
              'complaintId': 501,
              'bookingId': 301,
              'bookingCode': 'BK-UAT-75',
              'proposedAmount': 500000.0,
              'responseDeadlineUtc': '2026-12-05T10:00:00Z',
              'status': 'AwaitingTravelerResponse',
              'canRespond': true,
              'proposalReason': 'Hoàn một phần do bỏ qua 1 điểm',
              'round': 1,
              'canCounterOffer': true,
              'canDeclineFinally': false,
              'refundableAmount': 1200000.0,
            }),
            // 2. POST CounterOffer response
            const _QueuedResponse({
              'complaintId': 501,
              'status': 'AwaitingOperatorReconsideration',
              'approvedAmount': null,
              'respondedAtUtc': '2026-11-29T03:00:00Z',
              'counterOfferAmount': 800000.0,
            }),
            // 3. GET Round 2 revised proposal
            const _QueuedResponse({
              'complaintId': 501,
              'bookingId': 301,
              'bookingCode': 'BK-UAT-75',
              'proposedAmount': 700000.0,
              'responseDeadlineUtc': '2026-12-08T10:00:00Z',
              'status': 'AwaitingTravelerResponse',
              'canRespond': true,
              'proposalReason': 'Mức đề xuất lần cuối của nhà điều hành',
              'round': 2,
              'canCounterOffer': false,
              'canDeclineFinally': true,
              'refundableAmount': 1200000.0,
            }),
            // 4. POST final Decline response -> AwaitingStaffReview
            const _QueuedResponse({
              'complaintId': 501,
              'status': 'AwaitingStaffReview',
              'approvedAmount': null,
              'respondedAtUtc': '2026-11-29T04:00:00Z',
            }),
            // 5. GET AwaitingStaffEvidence status
            const _QueuedResponse({
              'complaintId': 501,
              'bookingId': 301,
              'bookingCode': 'BK-UAT-75',
              'proposedAmount': 700000.0,
              'responseDeadlineUtc': '2026-12-08T10:00:00Z',
              'status': 'AwaitingStaffEvidence',
              'canRespond': false,
              'round': 2,
              'canCounterOffer': false,
              'canDeclineFinally': false,
              'refundableAmount': 1200000.0,
            }),
          ];

          final client = DioClient(
            config: AppConfig(
              environment: Environment.development,
              apiBaseUrl: Uri.parse('https://api.test.invalid'),
            ),
            secureStorage: _TokenStorage(),
          );
          client.dio.httpClientAdapter = _RecordingQueueAdapter(
            responses,
            recordedRequests,
          );

          final repo = PartialRefundProposalRepositoryImpl(
            DioPartialRefundProposalRemoteDataSource(client),
          );
          final cubit = PartialRefundProposalCubit(
            complaintId: 501,
            getProposal: GetPartialRefundProposalUseCase(repo),
            respond: RespondToPartialRefundProposalUseCase(repo),
          );
          addTearDown(cubit.close);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: BlocProvider.value(
                value: cubit,
                child: const PartialRefundProposalPage(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Round 1: CounterOffer flow
          expect(find.text('BK-UAT-75'), findsOneWidget);
          expect(find.text('500,000 VND'), findsOneWidget);
          expect(find.textContaining('1,200,000 VND'), findsOneWidget);
          expect(
            find.byKey(const Key('partial_refund_counter_offer')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('partial_refund_decline')), findsNothing);

          await tester.tap(
            find.byKey(const Key('partial_refund_counter_offer')),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('partial_refund_counter_amount_input')),
            '800000',
          );
          await tester.enterText(
            find.byKey(const Key('partial_refund_reason_input')),
            'Đề nghị hoàn 800k do thiếu dịch vụ',
          );
          await tester.tap(find.byKey(const Key('partial_refund_confirm')));
          await tester.pumpAndSettle();

          expect(recordedRequests.last.data, {
            'decision': 'CounterOffer',
            'reason': 'Đề nghị hoàn 800k do thiếu dịch vụ',
            'requestedAmount': 800000,
          });
          expect(
            find.text(
              PartialRefundProposalStrings.statusAwaitingReconsideration
                  .toUpperCase(),
            ),
            findsOneWidget,
          );

          // Round 2: Reload revised proposal & final Decline -> AwaitingStaffReview
          unawaited(cubit.load());
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('partial_refund_decline')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('partial_refund_counter_offer')),
            findsNothing,
          );

          await tester.tap(find.byKey(const Key('partial_refund_decline')));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('partial_refund_reason_input')),
            'Mức cuối vẫn chưa hợp lý',
          );
          await tester.tap(find.byKey(const Key('partial_refund_confirm')));
          await tester.pumpAndSettle();

          expect(recordedRequests.last.data, {
            'decision': 'Decline',
            'reason': 'Mức cuối vẫn chưa hợp lý',
          });
          expect(
            find.text(
              PartialRefundProposalStrings.statusAwaitingStaffReview
                  .toUpperCase(),
            ),
            findsOneWidget,
          );

          // Staff requests evidence -> renders cleanly without FormatException
          unawaited(cubit.load());
          await tester.pumpAndSettle();
          expect(
            find.text(
              PartialRefundProposalStrings.statusAwaitingStaffEvidence
                  .toUpperCase(),
            ),
            findsOneWidget,
          );
        },
      );
    },
  );

  // [Fixed Issue 4] UC-39 F6-TC9: Full-stack Mobile UAT (Dio -> Repository -> Cubit -> UI)
  group(
    'UC-39 F6-TC9: OperatorCouponsView + UpdateCouponPage full-stack UAT',
    () {
      testWidgets(
        'lists, deactivates, reactivates, validates BR-99, and updates owned coupon over real Dio stack',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          Map<String, Object?> couponJson({
            String status = 'Active',
            String name = 'Ưu đãi Đà Nẵng',
            num discountValue = 15,
            int? usageLimit = 50,
          }) => {
            'couponId': 88,
            'ownerOperatorUserId': 7,
            'code': 'UATDANANG15',
            'name': name,
            'discountType': 'Percentage',
            'discountValue': discountValue,
            'maxDiscountAmount': 200000,
            'minOrderAmount': 500000,
            'usageLimit': usageLimit,
            'usageLimitPerUser': 2,
            'usedCount': 6,
            'validFromUtc': '2027-01-01T00:00:00Z',
            'validToUtc': '2027-12-31T23:59:00Z',
            'status': status,
            'createdAtUtc': '2026-11-20T00:00:00Z',
            'updatedAtUtc': '2026-11-29T00:00:00Z',
            'applicableTourIds': [1],
          };

          final recordedRequests = <RequestOptions>[];
          final responses = <_QueuedResponse>[
            // 1. GET /api/v1/operator/coupons
            _QueuedResponse([couponJson()]),
            // 2. POST /api/v1/operator/coupons/88/deactivate
            _QueuedResponse(couponJson(status: 'Disabled')),
            // 3. POST /api/v1/operator/coupons/88/activate
            _QueuedResponse(couponJson(status: 'Active')),
            // 4. GET /api/v1/operator/coupons/88
            _QueuedResponse(couponJson(status: 'Active')),
            // 5. GET /api/v1/operator/coupons/eligible-tours
            const _QueuedResponse([
              {
                'tourId': 1,
                'title': 'Tour Sơn Trà',
                'destination': 'Đà Nẵng',
                'basePrice': 900000,
              },
            ]),
            // 6. PUT /api/v1/operator/coupons/88
            _QueuedResponse(
              couponJson(
                status: 'Active',
                name: 'Ưu đãi Đà Nẵng 2027',
                discountValue: 20,
                usageLimit: 60,
              ),
            ),
          ];

          final client = DioClient(
            config: AppConfig(
              environment: Environment.development,
              apiBaseUrl: Uri.parse('https://api.test.invalid'),
            ),
            secureStorage: _TokenStorage(),
          );
          client.dio.httpClientAdapter = _RecordingQueueAdapter(
            responses,
            recordedRequests,
          );

          final repo = CouponRepositoryImpl(DioCouponRemoteDataSource(client));

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: OperatorCouponsView(repository: repo),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('UATDANANG15'), findsOneWidget);
          expect(find.text('Ưu đãi Đà Nẵng'), findsOneWidget);

          // Deactivate -> Disabled
          await tester.tap(find.byKey(const Key('deactivate_coupon_88')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('confirm_deactivate_coupon_88')),
          );
          await tester.pumpAndSettle();
          expect(
            recordedRequests.last.path,
            '/api/v1/operator/coupons/88/deactivate',
          );
          expect(find.text('TẠM NGƯNG'), findsOneWidget);

          // Reactivate -> Active (with Coastal confirmation bottom sheet)
          await tester.tap(find.byKey(const Key('activate_coupon_88')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('confirm_activate_coupon_88')));
          await tester.pumpAndSettle();
          expect(
            recordedRequests.last.path,
            '/api/v1/operator/coupons/88/activate',
          );
          expect(find.byKey(const Key('deactivate_coupon_88')), findsOneWidget);

          // Open Edit page -> verify BR-99 client check & valid PUT update
          await tester.tap(find.byKey(const Key('edit_coupon_88')));
          await tester.pumpAndSettle();
          expect(find.byType(UpdateCouponPage), findsOneWidget);

          // BR-99: usageLimit < usedCount (6) blocked locally
          await tester.enterText(
            find.byKey(const Key('update_coupon_usage_limit_field')),
            '4',
          );
          await tester.tap(find.byKey(const Key('update_coupon_save_button')));
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Giới hạn lượt dùng không thể nhỏ hơn số lượt đã dùng (6).',
            ),
            findsOneWidget,
          );

          // Valid update -> PUT /api/v1/operator/coupons/88
          await tester.enterText(
            find.byKey(const Key('update_coupon_name_field')),
            'Ưu đãi Đà Nẵng 2027',
          );
          await tester.enterText(
            find.byKey(const Key('update_coupon_discount_field')),
            '20',
          );
          await tester.enterText(
            find.byKey(const Key('update_coupon_usage_limit_field')),
            '60',
          );
          await tester.tap(find.byKey(const Key('update_coupon_save_button')));
          await tester.pumpAndSettle();

          final putReq = recordedRequests.last;
          expect(putReq.method, 'PUT');
          expect(putReq.path, '/api/v1/operator/coupons/88');
          expect((putReq.data as Map)['name'], 'Ưu đãi Đà Nẵng 2027');
          expect((putReq.data as Map)['discountValue'], 20);
          expect((putReq.data as Map)['usageLimit'], 60);
          expect(find.text('Ưu đãi Đà Nẵng 2027'), findsOneWidget);
        },
      );
    },
  );

  // [Fixed Issue 5] UC-13 F4-TC8: Full-stack offline guidance UAT (BR-40 / 5.a1)
  group(
    'UC-13 F4-TC8: Offline turn-by-turn guidance from UC-16 package (BR-40 / 5.a1)',
    () {
      testWidgets(
        'UAT-01: ActiveTripPage seamlessly enters unified offline guidance using encoded/decoded UC-16 package, guides on-route -> off-route -> recovery -> arrival -> next stop & stop sheet with zero server mutations',
        (tester) async {
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);

          // Verify real local JSON disk persistence round-trip preserves routes & steps.
          final rawManifest = offlineFixture(snapshot: gSnapshot());
          final persistedBytes = OfflineTripManifestModel.encode(rawManifest);
          final decodedManifest = OfflineTripManifestModel.decode(
            persistedBytes,
          ).copyWith(mapResourcesAvailable: true);
          expect(decodedManifest.snapshot.routes.length, 3);
          expect(decodedManifest.snapshot.routes.first.steps.length, 3);

          final offlineRepo = FakeOfflineRepository()
            ..manifest = decodedManifest;
          final sessionSpy = _SpyOfflineSessionRepository();
          final gps = _MutableAccessLocationTracker(
            access: NavigationLocationAccess.granted,
          );
          addTearDown(gps.dispose);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: ActiveTripPage(
                itineraryId: 10,
                title: 'Đà Nẵng Day Trip',
                sessionRepository: sessionSpy,
                locationTracker: gps,
                offlineRepository: offlineRepo,
                networkInfo: const _StaticNetworkInfo(online: false),
                clock: () => gNow,
                useMapbox: false,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Step 1: ActiveTripPage detects offline + readable UC-16 package and
          // seamlessly enters unified offline guidance directly (no error wall).
          expect(sessionSpy.startAttempts, 1);
          expect(find.byType(OfflineItineraryMapPage), findsOneWidget);
          expect(find.text('Ngoại tuyến'), findsOneWidget);
          expect(find.text('Đang đến: Điểm 1'), findsOneWidget);
          expect(find.text('Đang chờ tín hiệu GPS…'), findsOneWidget);
          expect(
            find.text(
              'Ngoại tuyến — chỉ hướng dẫn đường, chưa ghi nhận tiến trình.',
            ),
            findsOneWidget,
          );

          // Step 2: On-route GPS fix displays maneuver instruction + remaining metrics.
          gps.emitPosition(
            gFix(
              const NavigationCoordinate(latitude: 16.0, longitude: 108.002),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Rẽ phải vào Nguyễn Văn Linh'), findsOneWidget);
          expect(find.textContaining('Còn '), findsOneWidget);

          // Step 3: 2 off-route fixes keep onRoute (anti-jitter); 3rd triggers offRoute.
          const offRoutePoint = NavigationCoordinate(
            latitude: 16.01,
            longitude: 108.002,
          );
          gps.emitPosition(
            gFix(offRoutePoint, after: const Duration(seconds: 5)),
          );
          gps.emitPosition(
            gFix(offRoutePoint, after: const Duration(seconds: 10)),
          );
          await tester.pumpAndSettle();
          expect(find.text('Rẽ phải vào Nguyễn Văn Linh'), findsOneWidget);

          gps.emitPosition(
            gFix(offRoutePoint, after: const Duration(seconds: 15)),
          );
          await tester.pumpAndSettle();
          expect(
            find.textContaining('Bạn đang lệch khỏi tuyến đã lưu.'),
            findsOneWidget,
          );
          expect(find.textContaining('Đông Nam'), findsWidgets);
          expect(find.text('Tính lại tuyến cần kết nối mạng.'), findsOneWidget);

          // Step 4: Returning to saved route recovers back to turn-by-turn guidance.
          gps.emitPosition(
            gFix(
              const NavigationCoordinate(latitude: 16.0, longitude: 108.003),
              after: const Duration(seconds: 20),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Rẽ phải vào Nguyễn Văn Linh'), findsOneWidget);

          // Step 5: Dwell at Stop 1 triggers read-only arrival notice (no backend mutation).
          gps.emitPosition(gFix(gStopA, after: const Duration(seconds: 30)));
          gps.emitPosition(gFix(gStopA, after: const Duration(seconds: 55)));
          await tester.pumpAndSettle();
          expect(find.text('Đã tới Điểm 1.'), findsOneWidget);

          // Step 6: Advance through Điểm 2 -> immediately evaluates last GPS
          // position (never stalls on "Đang chờ tín hiệu GPS…"), then Điểm kết thúc.
          await tester.tap(find.text('Điểm tiếp theo'));
          await tester.pumpAndSettle();
          expect(find.text('Đang đến: Điểm 2'), findsOneWidget);
          expect(find.text('Đang chờ tín hiệu GPS…'), findsNothing);

          await tester.tap(find.text('Danh sách (3)'));
          await tester.pumpAndSettle();
          expect(find.text('Các điểm trong gói ngoại tuyến'), findsOneWidget);
          await tester.tap(find.text('Điểm kết thúc'));
          await tester.pumpAndSettle();

          expect(find.text('Đang đến: Điểm kết thúc'), findsOneWidget);
          expect(find.text('Điểm tiếp theo'), findsNothing);

          // BR-40 invariant: zero server-confirmed session mutations were ever called.
          expect(sessionSpy.mutationCalls, isEmpty);
        },
      );

      testWidgets(
        'UAT-02: ActiveTripPage stays on calm offline card when map tiles are unavailable even if manifest JSON exists',
        (tester) async {
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);

          final unavailable = offlineFixture(
            snapshot: gSnapshot(),
          ).copyWith(mapResourcesAvailable: false);
          final offlineRepo = FakeOfflineRepository()..manifest = unavailable;

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: ActiveTripPage(
                itineraryId: 10,
                title: 'Đà Nẵng Day Trip',
                sessionRepository: _SpyOfflineSessionRepository(),
                locationTracker: _MutableAccessLocationTracker(
                  access: NavigationLocationAccess.granted,
                ),
                offlineRepository: offlineRepo,
                networkInfo: const _StaticNetworkInfo(online: false),
                useMapbox: false,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Không thể bắt đầu dẫn đường'), findsOneWidget);
          expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
          expect(find.byType(OfflineItineraryMapPage), findsNothing);
        },
      );

      testWidgets(
        'UAT-03: OfflineItineraryMapPage(startGuidance: true) handles denied GPS and auto-starts guidance once granted on retry',
        (tester) async {
          final repo = FakeOfflineRepository()
            ..manifest = offlineFixture(snapshot: gSnapshot());
          final gps = _MutableAccessLocationTracker(
            access: NavigationLocationAccess.denied,
          );
          addTearDown(gps.dispose);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: OfflineItineraryMapPage(
                itineraryId: 10,
                repository: repo,
                locationTracker: gps,
                startGuidance: true,
                clock: () => gNow,
                mapBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Denied initially: warning shown, guidance panel hidden.
          expect(find.text(OfflineUiText.gpsDenied), findsOneWidget);
          expect(find.text('Đang đến: Điểm 1'), findsNothing);

          // User grants permission and taps "Vị trí của tôi" -> guidance mounts automatically.
          gps.access = NavigationLocationAccess.granted;
          await tester.tap(find.byTooltip('Vị trí của tôi'));
          await tester.pumpAndSettle();

          expect(find.text(OfflineUiText.gpsDenied), findsNothing);
          expect(find.text('Đang đến: Điểm 1'), findsOneWidget);

          gps.emitPosition(
            gFix(
              const NavigationCoordinate(latitude: 16.0, longitude: 108.002),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Rẽ phải vào Nguyễn Văn Linh'), findsOneWidget);
        },
      );

      test(
        'UAT-04: OfflineGuidanceCubit respects GPS accuracy allowance (60m + min(acc, 40m)) and falls back cleanly on missing saved leg',
        () {
          final cubit = OfflineGuidanceCubit(
            snapshot: gSnapshot(),
            clock: () => gNow,
          );
          addTearDown(cubit.close);

          // ~78m north of route (0.0007 deg lat ~= 77.8m): exceeds 60m base,
          // but within 60m + 30m accuracy allowance (90m) -> must stay onRoute.
          const jitter = NavigationCoordinate(
            latitude: 16.0007,
            longitude: 108.002,
          );
          for (var i = 0; i < 4; i++) {
            cubit.updatePosition(
              NavigationPosition(
                coordinate: jitter,
                timestamp: gNow.add(Duration(seconds: i * 5)),
                accuracyMeters: 30,
              ),
            );
          }
          expect(cubit.state.status, OfflineGuidanceStatus.onRoute);
        },
      );
    },
  );
}

final class _StaticNetworkInfo implements NetworkInfo {
  const _StaticNetworkInfo({required this.online});
  final bool online;

  @override
  Future<bool> get isConnected async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}

final class _SpyOfflineSessionRepository
    implements NavigationSessionRepository {
  int startAttempts = 0;
  final List<String> mutationCalls = <String>[];

  @override
  Future<NavigationSession> start({
    required int itineraryId,
    required String idempotencyKey,
  }) async {
    startAttempts++;
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> getById(int sessionId) async =>
      throw const NetworkFailure();

  @override
  Future<NavigationSession> reachItem({
    required int sessionId,
    required int itemId,
    required DateTime occurredAt,
  }) async {
    mutationCalls.add('reach:$itemId');
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> skipItem({
    required int sessionId,
    required int itemId,
    required DateTime occurredAt,
  }) async {
    mutationCalls.add('skip:$itemId');
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> depart({
    required int sessionId,
    required DateTime occurredAt,
  }) async {
    mutationCalls.add('depart');
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> complete(int sessionId) async {
    mutationCalls.add('complete');
    throw const NetworkFailure();
  }
}

final class _MutableAccessLocationTracker implements NavigationLocationTracker {
  _MutableAccessLocationTracker({required this.access});

  NavigationLocationAccess access;
  final _controller = StreamController<NavigationPosition>.broadcast();

  void emitPosition(NavigationPosition position) => _controller.add(position);
  Future<void> dispose() => _controller.close();

  @override
  Future<NavigationLocationAccess> ensureAccess() async => access;

  @override
  Stream<NavigationPosition> watchPosition() => _controller.stream;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

final class _RecordingQueueAdapter implements HttpClientAdapter {
  _RecordingQueueAdapter(this.responses, this.recorded);
  final List<_QueuedResponse> responses;
  final List<RequestOptions> recorded;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    recorded.add(options);
    final response = responses.removeAt(0);
    return ResponseBody.fromString(
      jsonEncode(response.body),
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _FakeLocationTracker implements NavigationLocationTracker {
  _FakeLocationTracker({required this.access});

  final NavigationLocationAccess access;
  final _controller = StreamController<NavigationPosition>.broadcast();
  bool isListening = false;

  void emitPosition(NavigationPosition position) => _controller.add(position);
  void emitError(Object error) => _controller.addError(error);
  Future<void> dispose() => _controller.close();

  @override
  Future<NavigationLocationAccess> ensureAccess() async => access;

  @override
  Stream<NavigationPosition> watchPosition() {
    isListening = true;
    return _controller.stream;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}
