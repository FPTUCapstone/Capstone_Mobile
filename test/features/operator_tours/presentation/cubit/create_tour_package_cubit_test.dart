import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_draft.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/create_tour_package_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/load_tour_package_options_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/tour_package_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_state.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/services/tour_image_picker.dart';

import '../../operator_tours_fakes.dart';

CreateTourPackageCubit _cubit(
  FakeOperatorTourRepository repository, {
  TourImagePicker? picker,
}) => CreateTourPackageCubit(
  createTour: CreateTourPackageUseCase(repository),
  loadOptions: LoadTourPackageOptionsUseCase(repository),
  getTour: GetTourPackageUseCase(repository),
  updateTour: UpdateTourPackageUseCase(repository),
  deleteTour: DeleteTourPackageUseCase(repository),
  addDeparture: AddTourDepartureUseCase(repository),
  submitForReview: SubmitTourForReviewUseCase(repository),
  media: ManageTourMediaUseCase(repository),
  imagePicker: picker,
);

final _image = TourImageUpload(
  fileName: 'cover.jpg',
  contentType: 'image/jpeg',
  bytes: [1, 2, 3],
);

void main() {
  test(
    'retries queued photo on the same draft with the same upload key',
    () async {
      final repo = FakeOperatorTourRepository()..failUploads = 1;
      final cubit = _cubit(repo, picker: FakeTourImagePicker(image: _image));
      addTearDown(cubit.close);
      await cubit.pickDraftPhoto();
      cubit.queuedPhotos.single.caption = 'Điểm đón';
      await cubit.submit(sampleDraft());
      expect(cubit.state.status, CreateTourPackageStatus.failure);
      expect(repo.createKeys, hasLength(1));

      await cubit.submit(sampleDraft());
      expect(cubit.state.status, CreateTourPackageStatus.success);
      expect(repo.createKeys, hasLength(1));
      expect(repo.uploads, hasLength(2));
      expect(repo.uploads.last.key, repo.uploads.first.key);
      expect(repo.uploads.last.caption, 'Điểm đón');
      expect(repo.uploads.last.makePrimary, isTrue);
      expect(cubit.queuedPhotos, isEmpty);
    },
  );

  group('UC-37 regressions', () {
    test(
      'stale draft refresh cannot undo confirmed Pending or leave loading',
      () async {
        final repo = FakeOperatorTourRepository();
        final cubit = _cubit(repo);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);
        await cubit.saveAndSubmitForReview(sampleDraft());
        repo.detail = sampleDetail();
        await cubit.loadDetail(42);
        expect(cubit.state.detail!.status, TourPackageStatus.pending);
        expect(cubit.state.detailStatus, TourPackageDetailStatus.ready);
      },
    );
    test(
      'duplicate submission and saves are ignored while confirmation is sending',
      () async {
        final repo = FakeOperatorTourRepository()
          ..updateGate = Completer<void>();
        final cubit = _cubit(repo);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);
        final sending = cubit.saveAndSubmitForReview(sampleDraft());
        await cubit.saveAndSubmitForReview(sampleDraft());
        await cubit.submit(sampleDraft());
        expect(repo.updates, hasLength(1));
        repo.updateGate!.complete();
        await sending;
        expect(repo.submitted, [42]);
      },
    );
    test(
      'open picker excludes save and review; disposal prevents upload',
      () async {
        final repo = FakeOperatorTourRepository();
        final picker = FakeTourImagePicker()
          ..pickGate = Completer<TourImageUpload?>();
        final cubit = _cubit(repo, picker: picker);
        await cubit.loadDetail(42);
        final picking = cubit.addImage();
        await cubit.submit(sampleDraft());
        await cubit.saveAndSubmitForReview(sampleDraft());
        expect(repo.updates, isEmpty);
        await cubit.close();
        picker.pickGate!.complete(_image);
        await picking;
        expect(repo.uploads, isEmpty);
      },
    );
    test(
      'unconfirmed outcome locks retries until authoritative reload',
      () async {
        final repo = FakeOperatorTourRepository(
          failSubmitWith: const NetworkFailure(),
        )..failReadsAfterSubmit = true;
        final cubit = _cubit(repo);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);
        await cubit.saveAndSubmitForReview(sampleDraft());
        expect(cubit.state.reviewStatus, TourReviewStatus.uncertain);
        expect(cubit.state.locked, isTrue);
        await cubit.saveAndSubmitForReview(sampleDraft());
        await cubit.submit(sampleDraft());
        expect(repo.submitted, [42]);
        expect(repo.updates, hasLength(1));
        repo.failReadsAfterSubmit = false;
        await cubit.loadDetail(42);
        expect(cubit.state.locked, isFalse);
      },
    );
    test('successful save survives failed refresh', () async {
      final repo = FakeOperatorTourRepository()..failReadsAfterSubmit = true;
      final cubit = _cubit(repo);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);
      repo.submitted.add(999);
      await cubit.submit(sampleDraft());
      expect(cubit.state.status, CreateTourPackageStatus.success);
    });
    test('pending blocks every mutation', () async {
      final repo = FakeOperatorTourRepository(
        detail: sampleDetail(status: TourPackageStatus.pending),
      );
      final cubit = _cubit(repo);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);
      await cubit.submit(sampleDraft());
      await cubit.saveAndSubmitForReview(sampleDraft());
      await cubit.deleteImage(1);
      expect(repo.updates, isEmpty);
      expect(repo.submitted, isEmpty);
      expect(repo.deleteCalls, isEmpty);
    });
    test(
      'confirmed submission survives failed refresh and cannot repeat',
      () async {
        final repo = FakeOperatorTourRepository()..failReadsAfterSubmit = true;
        final cubit = _cubit(repo);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);
        await cubit.saveAndSubmitForReview(sampleDraft());
        expect(cubit.state.reviewStatus, TourReviewStatus.submitted);
        expect(cubit.state.detail!.status, TourPackageStatus.pending);
        await cubit.saveAndSubmitForReview(sampleDraft());
        expect(repo.submitted, [42]);
      },
    );
    test('save and submission cannot overlap', () async {
      final repo = FakeOperatorTourRepository()..updateGate = Completer<void>();
      final cubit = _cubit(repo);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);
      final save = cubit.submit(sampleDraft());
      await cubit.saveAndSubmitForReview(sampleDraft());
      await cubit.deleteImage(1);
      expect(repo.submitted, isEmpty);
      expect(repo.deleteCalls, isEmpty);
      repo.updateGate!.complete();
      await save;
    });
    test('note is trimmed and UTF16 limit checked before save', () async {
      final repo = FakeOperatorTourRepository();
      final cubit = _cubit(repo);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);
      await cubit.saveAndSubmitForReview(
        sampleDraft(),
        submissionNote: String.fromCharCodes([0xd83d, 0xde00]) * 2001,
      );
      expect(repo.updates, isEmpty);
      expect(cubit.state.reviewFailure, isA<ValidationFailure>());
      await cubit.saveAndSubmitForReview(
        sampleDraft(),
        submissionNote: '  For Staff  ',
      );
      expect(repo.submissionNotes, ['For Staff']);
    });
    test('lost response reconciles Pending as success', () async {
      final repo = FakeOperatorTourRepository()..lostSubmitResponse = true;
      final cubit = _cubit(repo);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);
      await cubit.saveAndSubmitForReview(sampleDraft());
      expect(cubit.state.reviewStatus, TourReviewStatus.submitted);
    });
    test('disposal after save prevents submit', () async {
      final repo = FakeOperatorTourRepository()..updateGate = Completer<void>();
      final cubit = _cubit(repo);
      await cubit.loadDetail(42);
      final request = cubit.saveAndSubmitForReview(sampleDraft());
      await cubit.close();
      repo.updateGate!.complete();
      await request;
      expect(repo.submitted, isEmpty);
    });
  });
  group('create', () {
    test(
      'draft JSON carries destinations, policy and terms the backend needs',
      () {
        final json = sampleDraft().toJson();

        expect(json['destinationIds'], [1, 2]);
        expect(json['cancellationPolicyTemplateId'], 7);
        expect(json['inclusions'], isNull);
      },
    );

    test('a successful create reports the created draft ID', () async {
      final cubit = _cubit(FakeOperatorTourRepository());
      addTearDown(cubit.close);

      await cubit.submit(sampleDraft());

      expect(cubit.state.status, CreateTourPackageStatus.success);
      expect(cubit.state.tourId, 42);
    });

    test(
      'retrying the same payload after a failure reuses the idempotency key; an edit rotates it',
      () async {
        final repository = FakeOperatorTourRepository(failCreates: 2);
        final cubit = _cubit(repository);
        addTearDown(cubit.close);

        await cubit.submit(sampleDraft());
        expect(cubit.state.status, CreateTourPackageStatus.failure);
        await cubit.submit(sampleDraft());
        expect(repository.createKeys[1], repository.createKeys[0]);

        await cubit.submit(sampleDraft(title: 'Edited title'));
        expect(cubit.state.status, CreateTourPackageStatus.success);
        expect(repository.createKeys[2], isNot(repository.createKeys[0]));

        await cubit.submit(sampleDraft(title: 'Edited title'));
        expect(repository.createKeys[3], isNot(repository.createKeys[2]));
      },
    );

    test('a failed save is never reported as success', () async {
      final cubit = _cubit(FakeOperatorTourRepository(failCreates: 1));
      addTearDown(cubit.close);

      await cubit.submit(sampleDraft());

      expect(cubit.state.status, CreateTourPackageStatus.failure);
      expect(cubit.state.failure, const NetworkFailure());
      expect(cubit.state.tourId, isNull);
    });

    test('loads the catalogues and surfaces a retryable failure', () async {
      final cubit = _cubit(FakeOperatorTourRepository(failOptionLoads: 1));
      addTearDown(cubit.close);

      await cubit.loadOptions();
      expect(cubit.state.optionsStatus, TourPackageOptionsStatus.failure);
      await cubit.loadOptions();

      expect(cubit.state.optionsStatus, TourPackageOptionsStatus.ready);
      expect(cubit.state.options!.destinations.map((d) => d.name), [
        'Da Nang',
        'Hoi An',
      ]);
      expect(cubit.state.optionsFailure, isNull);
    });
  });

  group('editing an existing package', () {
    test('loads the package with its photos and readiness', () async {
      final repository = FakeOperatorTourRepository()
        ..media = [const TourMediaItem(id: 1, url: 'u', isPrimary: true)];
      final cubit = _cubit(repository);
      addTearDown(cubit.close);

      await cubit.loadDetail(42);

      expect(cubit.state.detailStatus, TourPackageDetailStatus.ready);
      expect(cubit.state.detail!.reviewBlockers, ['primary_image_missing']);
      expect(cubit.state.detail!.warnings.single.code, 'duplicate_poi');
      expect(cubit.state.media.single.isPrimary, isTrue);
    });

    test(
      'saving updates the loaded package instead of creating another',
      () async {
        final repository = FakeOperatorTourRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);

        await cubit.submit(sampleDraft(title: 'Renamed'));

        expect(cubit.state.status, CreateTourPackageStatus.success);
        expect(repository.updates.single.$1, 42);
        expect(repository.updates.single.$2.title, 'Renamed');
        expect(repository.createKeys, isEmpty);
      },
    );

    test('submitting for review saves first, then asks the server', () async {
      final repository = FakeOperatorTourRepository(
        detail: sampleDetail(blockers: const []),
      );
      final cubit = _cubit(repository);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);

      await cubit.saveAndSubmitForReview(sampleDraft());

      expect(repository.updates, hasLength(1));
      expect(repository.submitted, [42]);
      expect(cubit.state.reviewStatus, TourReviewStatus.submitted);
      expect(cubit.state.detail!.status, TourPackageStatus.pending);
    });

    test(
      'a refused review stays a Draft and shows the server message',
      () async {
        final repository = FakeOperatorTourRepository(
          failSubmitWith: const ConstraintFailure('Not ready'),
        );
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);

        await cubit.saveAndSubmitForReview(sampleDraft());

        expect(cubit.state.reviewStatus, TourReviewStatus.failure);
        expect(cubit.state.reviewFailure, const ConstraintFailure('Not ready'));
        expect(cubit.state.detail!.status, TourPackageStatus.draft);
      },
    );
  });

  group('photos', () {
    test('the first photo becomes the cover and the list refreshes', () async {
      final repository = FakeOperatorTourRepository();
      final cubit = _cubit(
        repository,
        picker: FakeTourImagePicker(image: _image),
      );
      addTearDown(cubit.close);
      await cubit.loadDetail(42);

      await cubit.addImage();

      expect(repository.uploads.single.makePrimary, isTrue);
      expect(cubit.state.media.single.isPrimary, isTrue);
      expect(cubit.state.detail!.reviewBlockers, isEmpty);
      expect(cubit.state.mediaBusy, isFalse);
    });

    test(
      'retrying the same file after a failure reuses the upload key',
      () async {
        final repository = FakeOperatorTourRepository(failUploads: 1);
        final cubit = _cubit(
          repository,
          picker: FakeTourImagePicker(image: _image),
        );
        addTearDown(cubit.close);
        await cubit.loadDetail(42);

        await cubit.addImage();
        expect(cubit.state.mediaFailure, const NetworkFailure());
        await cubit.addImage();

        expect(repository.uploads, hasLength(2));
        expect(repository.uploads[1].key, repository.uploads[0].key);
        expect(cubit.state.mediaFailure, isNull);
      },
    );

    test(
      'an unreadable or oversized file is a validation message, not an upload',
      () async {
        final repository = FakeOperatorTourRepository();
        final cubit = _cubit(
          repository,
          picker: FakeTourImagePicker(failure: const TourImageReadFailure()),
        );
        addTearDown(cubit.close);
        await cubit.loadDetail(42);

        await cubit.addImage();

        expect(repository.uploads, isEmpty);
        expect(cubit.state.mediaFailure, isA<ValidationFailure>());
        expect(cubit.state.mediaBusy, isFalse);
      },
    );

    test('cancelling the picker does nothing', () async {
      final repository = FakeOperatorTourRepository();
      final cubit = _cubit(repository, picker: FakeTourImagePicker());
      addTearDown(cubit.close);
      await cubit.loadDetail(42);

      await cubit.addImage();

      expect(repository.uploads, isEmpty);
      expect(cubit.state.mediaBusy, isFalse);
    });

    test('changes the cover photo and removes a photo', () async {
      final repository = FakeOperatorTourRepository()
        ..media = [
          const TourMediaItem(id: 1, url: 'a', isPrimary: true),
          const TourMediaItem(id: 2, url: 'b', isPrimary: false),
        ];
      final cubit = _cubit(repository);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);

      await cubit.setPrimaryImage(2);
      expect(cubit.state.media.firstWhere((item) => item.isPrimary).id, 2);
      await cubit.deleteImage(1);

      expect(repository.deleteCalls, [1]);
      expect(cubit.state.media.map((item) => item.id), [2]);
    });
  });

  group('reopen departure and delete draft', () {
    test('reopenDeparture succeeds for live published tour', () async {
      final base = sampleDetail(
        status: TourPackageStatus.approved,
        blockers: const [],
      );
      final published = TourPackageDetail(
        id: base.id,
        title: base.title,
        description: base.description,
        status: TourPackageStatus.approved,
        publishedAtUtc: DateTime.utc(2026, 1, 1),
        basePrice: base.basePrice,
        durationDays: base.durationDays,
        destinationIds: base.destinationIds,
        destinationNames: base.destinationNames,
        cancellationPolicyTemplateId: base.cancellationPolicyTemplateId,
        itineraryItems: base.itineraryItems,
        departures: base.departures,
        reviewBlockers: const [],
        warnings: const [],
        canSubmitForReview: false,
        hasPrimaryImage: true,
        mediaCount: 1,
      );
      final repository = FakeOperatorTourRepository(detail: published);
      final cubit = _cubit(repository);
      addTearDown(cubit.close);
      await cubit.loadDetail(42);

      final added = await cubit.reopenDeparture(
        TourScheduleDraft(
          startAtUtc: DateTime.utc(2027, 8, 1, 1),
          endAtUtc: DateTime.utc(2027, 8, 2, 9),
          totalCapacity: 15,
          adultPrice: 1500000,
          meetingPoint: 'Marble Gate',
        ),
      );

      expect(added, isNotNull);
      expect(repository.addedDepartures, hasLength(1));
      expect(cubit.state.detail!.departures, hasLength(2));
      expect(cubit.state.departureBusy, isFalse);
    });

    test(
      'deleteDraft deletes Draft tours only and sets deleted state',
      () async {
        final repository = FakeOperatorTourRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await cubit.loadDetail(42);

        final ok = await cubit.deleteDraft();

        expect(ok, isTrue);
        expect(repository.deletedTourIds, [42]);
        expect(cubit.state.deleted, isTrue);
      },
    );
  });

  group('travel-time warnings preview', () {
    TourItineraryWarningsEvaluationRequest sampleWarningRequest({
      TourTransportMode? mode = TourTransportMode.car,
    }) => TourItineraryWarningsEvaluationRequest(
      itineraryItems: const [
        TourItineraryStopDraft(
          poiId: 11,
          dayNo: 1,
          sequenceNo: 1,
          stayDurationMinutes: 60,
          plannedTime: '08:00:00',
        ),
        TourItineraryStopDraft(
          poiId: 12,
          dayNo: 1,
          sequenceNo: 2,
          stayDurationMinutes: 60,
          plannedTime: '09:15:00',
        ),
      ],
      durationDays: 1,
      transportMode: mode,
      timeZoneId: 'Asia/Ho_Chi_Minh',
    );

    CreateTourPackageCubit previewCubit(FakeOperatorTourRepository repo) =>
        CreateTourPackageCubit(
          createTour: CreateTourPackageUseCase(repo),
          loadOptions: LoadTourPackageOptionsUseCase(repo),
          getTour: GetTourPackageUseCase(repo),
          updateTour: UpdateTourPackageUseCase(repo),
          evaluateWarnings: EvaluateTourItineraryWarningsUseCase(repo),
        );

    test(
      'invalidates an in-flight preview as soon as a newer edit is debounced',
      () async {
        final repo = FakeOperatorTourRepository();
        final gate = Completer<TourItineraryEvaluation>();
        repo.warningEvaluationGate = gate;
        final cubit = previewCubit(repo);
        addTearDown(cubit.close);

        final oldPreview = cubit.evaluateItineraryWarningsNow(
          sampleWarningRequest(mode: TourTransportMode.walking),
        );
        cubit.scheduleItineraryWarnings(sampleWarningRequest());
        gate.complete(
          const TourItineraryEvaluation(
            warnings: [
              TourWarning(
                code: 'insufficient_travel_time',
                shortfallMinutes: 105,
              ),
            ],
          ),
        );
        await oldPreview;

        // The replacement request has not started yet: its debounce is 350 ms.
        expect(cubit.state.effectiveWarnings, isEmpty);
        expect(cubit.state.warningsChecking, isTrue);
      },
    );

    test(
      'clears obsolete leg warnings immediately while a newer edit is pending',
      () async {
        final repo = FakeOperatorTourRepository()
          ..evaluatedWarningsResult = const [
            TourWarning(
              code: 'insufficient_travel_time',
              shortfallMinutes: 105,
            ),
          ];
        final cubit = previewCubit(repo);
        addTearDown(cubit.close);
        await cubit.evaluateItineraryWarningsNow(sampleWarningRequest());
        expect(cubit.state.effectiveWarnings, hasLength(1));

        cubit.scheduleItineraryWarnings(
          sampleWarningRequest(mode: TourTransportMode.walking),
        );

        expect(cubit.state.effectiveWarnings, isEmpty);
        expect(cubit.state.warningsChecking, isTrue);
      },
    );

    test(
      'ignores stale slow preview responses so newer edits are not overwritten (Case 20)',
      () async {
        final repo = FakeOperatorTourRepository();
        final gate1 = Completer<TourItineraryEvaluation>();
        repo.warningEvaluationGate = gate1;
        final cubit = previewCubit(repo);
        addTearDown(cubit.close);

        // Request 1 starts (slow).
        final slowFuture = cubit.evaluateItineraryWarningsNow(
          sampleWarningRequest(mode: TourTransportMode.walking),
        );
        expect(cubit.state.warningsChecking, isTrue);

        // Request 2 starts and resolves fast with zero warnings.
        repo.warningEvaluationGate = null;
        repo.evaluatedWarningsResult = const [];
        await cubit.evaluateItineraryWarningsNow(
          sampleWarningRequest(mode: TourTransportMode.car),
        );
        expect(cubit.state.effectiveWarnings, isEmpty);
        expect(cubit.state.warningsChecking, isFalse);

        // Stale Request 1 resolves late with obsolete warning -> ignored!
        gate1.complete(
          const TourItineraryEvaluation(
            warnings: [
              TourWarning(
                code: 'insufficient_travel_time',
                dayNo: 1,
                sequenceNo: 1,
                shortfallMinutes: 105,
              ),
            ],
          ),
        );
        await slowFuture;

        expect(cubit.state.effectiveWarnings, isEmpty);
      },
    );

    test(
      'stores resolved legs alongside warnings and recovers on retry',
      () async {
        final repo = FakeOperatorTourRepository()
          ..failWarningEvaluationWith = const NetworkFailure();
        final cubit = previewCubit(repo);
        addTearDown(cubit.close);

        await cubit.evaluateItineraryWarningsNow(sampleWarningRequest());

        expect(cubit.state.warningsFailure, isNotNull);
        expect(cubit.state.effectiveWarnings, isEmpty);
        expect(cubit.state.effectiveLegs, isEmpty);

        repo.failWarningEvaluationWith = null;
        repo.evaluatedWarningsResult = const [
          TourWarning(
            code: 'insufficient_travel_time',
            dayNo: 1,
            sequenceNo: 1,
            targetSequenceNo: 2,
            fromPoiName: 'Chợ Hàn',
            toPoiName: 'Ngũ Hành Sơn',
            requiredTravelMinutes: 120,
            availableMinutes: 15,
            shortfallMinutes: 105,
          ),
        ];
        repo.evaluatedLegsResult = const [
          TourItineraryLeg(
            dayNo: 1,
            fromSequenceNo: 1,
            toSequenceNo: 2,
            travelMinutes: 120,
            availableMinutes: 15,
            status: 'Insufficient',
          ),
        ];

        await cubit.evaluateItineraryWarningsNow(sampleWarningRequest());

        expect(cubit.state.warningsFailure, isNull);
        expect(cubit.state.effectiveWarnings, hasLength(1));
        expect(cubit.state.effectiveWarnings.single.shortfallMinutes, 105);
        expect(cubit.state.effectiveLegs, hasLength(1));
        expect(cubit.state.effectiveLegs.single.travelMinutes, 120);
      },
    );

    test(
      'openPendingChange preserves newly added live departures and booking counts',
      () async {
        final liveDep1 = TourDepartureDetail(
          id: 101,
          status: 'Cancelled',
          startAtUtc: DateTime.utc(2027, 4, 1, 1),
          endAtUtc: DateTime.utc(2027, 4, 1, 9),
          minimumCapacity: 1,
          totalCapacity: 20,
          reservedCapacity: 4,
        );
        final liveDepAddedLater = TourDepartureDetail(
          id: 102,
          status: 'Scheduled',
          startAtUtc: DateTime.utc(2027, 4, 8, 1),
          endAtUtc: DateTime.utc(2027, 4, 8, 9),
          minimumCapacity: 1,
          totalCapacity: 15,
          reservedCapacity: 2,
        );
        final liveTour = TourPackageDetail(
          id: 42,
          title: 'Live Tour',
          description: 'Desc',
          status: TourPackageStatus.published,
          basePrice: 1000000,
          durationDays: 1,
          destinationIds: const [1],
          destinationNames: const ['Da Nang'],
          itineraryItems: const [],
          departures: [liveDep1, liveDepAddedLater],
          reviewBlockers: const [],
          warnings: const [],
          canSubmitForReview: false,
          hasPrimaryImage: true,
          mediaCount: 1,
        );
        final staleSnapshot = TourPackageDetail(
          id: 42,
          title: 'Draft Tour',
          description: 'Desc',
          status: TourPackageStatus.draft,
          basePrice: 1000000,
          durationDays: 1,
          destinationIds: const [1],
          destinationNames: const ['Da Nang'],
          itineraryItems: const [],
          departures: [
            TourDepartureDetail(
              id: 101,
              status: 'Scheduled',
              startAtUtc: DateTime.utc(2027, 4, 1, 1),
              endAtUtc: DateTime.utc(2027, 4, 1, 9),
              minimumCapacity: 1,
              totalCapacity: 20,
              reservedCapacity: 0,
            ),
          ],
          reviewBlockers: const [],
          warnings: const [],
          canSubmitForReview: true,
          hasPrimaryImage: true,
          mediaCount: 1,
        );
        final repo = FakeOperatorTourRepository(detail: liveTour)
          ..pendingChange = (77, staleSnapshot);
        final cubit = CreateTourPackageCubit(
          createTour: CreateTourPackageUseCase(repo),
          loadOptions: LoadTourPackageOptionsUseCase(repo),
          getTour: GetTourPackageUseCase(repo),
          updateTour: UpdateTourPackageUseCase(repo),
          pendingChanges: ManagePendingTourChangeUseCase(repo),
          media: ManageTourMediaUseCase(repo),
        );
        addTearDown(cubit.close);

        await cubit.loadDetail(42);
        await cubit.openPendingChange();

        expect(cubit.state.pendingChangeId, 77);
        expect(cubit.state.detail?.departures.map((d) => d.id), [101, 102]);
        expect(cubit.state.detail?.departures[0].reservedCapacity, 4);
        expect(cubit.state.detail?.departures[0].status, 'Cancelled');
        expect(cubit.state.detail?.departures[1].reservedCapacity, 2);
      },
    );
  });
}
