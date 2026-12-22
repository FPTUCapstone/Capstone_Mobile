import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_favorite_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_favorite_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/add_poi_to_itinerary_dialog.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_detail_content_cards.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_section.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_image.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_location_card.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_section_card.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_status_and_rating.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/add_poi_to_itinerary_use_case.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

class PoiDetailPage extends StatelessWidget {
  const PoiDetailPage({
    this.isTraveler = false,
    this.itineraryId,
    this.launchLink = launchPoiLink,
    super.key,
  });

  /// A signed-in traveler gets the favorite heart.
  final bool isTraveler;
  final int? itineraryId;

  /// Opens phone numbers and links outside the app.
  final PoiLinkLauncher launchLink;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PoiDetailCubit, PoiDetailState>(
      builder: (context, state) {
        return switch (state.status) {
          PoiDetailStatus.initial || PoiDetailStatus.loading => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          PoiDetailStatus.invalid => _DetailMessagePage(
            icon: Icons.link_off,
            title: 'Liên kết không hợp lệ',
            message: 'Mã địa điểm trong liên kết không đúng định dạng.',
            onBack: () => _backToExplore(context),
          ),
          PoiDetailStatus.notFound => _DetailMessagePage(
            icon: Icons.location_off_outlined,
            title: 'Không tìm thấy địa điểm',
            message: 'Địa điểm không tồn tại hoặc đã đóng.',
            onBack: () => _backToExplore(context),
          ),
          PoiDetailStatus.failure => _DetailMessagePage(
            icon: Icons.cloud_off_outlined,
            title: 'Chưa thể tải chi tiết',
            message: state.failure?.message ?? 'Vui lòng thử lại.',
            onBack: () => _backToExplore(context),
            onRetry: context.read<PoiDetailCubit>().retry,
          ),
          PoiDetailStatus.success => _PoiDetailContent(
            detail: state.detail!,
            isTraveler: isTraveler,
            itineraryId: itineraryId,
            launchLink: launchLink,
          ),
        };
      },
    );
  }

  static void _backToExplore(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.explore);
    }
  }
}

class _PoiDetailContent extends StatefulWidget {
  const _PoiDetailContent({
    required this.detail,
    required this.isTraveler,
    required this.launchLink,
    this.itineraryId,
  });

  final PoiDetail detail;
  final bool isTraveler;
  final int? itineraryId;
  final PoiLinkLauncher launchLink;

  @override
  State<_PoiDetailContent> createState() => _PoiDetailContentState();
}

class _PoiDetailContentState extends State<_PoiDetailContent> {
  final _locationKey = GlobalKey();

  /// Null when directions are not registered (e.g. older widget tests).
  PoiRoutePreviewCubit? _routePreview;

  PoiDetail get detail => widget.detail;
  bool get isTraveler => widget.isTraveler;
  int? get itineraryId => widget.itineraryId;
  PoiLinkLauncher get launchLink => widget.launchLink;

  @override
  void initState() {
    super.initState();
    if (serviceLocator.isRegistered<PoiRoutePreviewCubit>()) {
      _routePreview = serviceLocator<PoiRoutePreviewCubit>(
        param1: NavigationCoordinate(
          latitude: detail.latitude,
          longitude: detail.longitude,
        ),
      )..autoPreview();
    }
  }

  @override
  void dispose() {
    _routePreview?.close();
    super.dispose();
  }

  /// "Xem khoảng cách" near the top: brings the location card into view and
  /// computes the distance from the user's position.
  Future<void> _showDirections() async {
    final target = _locationKey.currentContext;
    if (target != null) {
      await Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 350),
        alignment: 0.1,
      );
    }
    final preview = _routePreview;
    if (preview != null &&
        preview.state.status != PoiRoutePreviewStatus.ready) {
      await preview.preview();
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _routePreview;
    final page = _buildPage(context);
    return preview == null
        ? page
        : BlocProvider.value(value: preview, child: page);
  }

  Widget _buildLocationCard() {
    final card = PoiLocationCard(
      key: _locationKey,
      name: detail.name,
      latitude: detail.latitude,
      longitude: detail.longitude,
      address: detail.address,
    );
    if (_routePreview == null) return card;
    return BlocBuilder<PoiRoutePreviewCubit, PoiRoutePreviewState>(
      buildWhen: (previous, current) =>
          previous.route != current.route || previous.origin != current.origin,
      builder: (context, state) => PoiLocationCard(
        key: _locationKey,
        name: detail.name,
        latitude: detail.latitude,
        longitude: detail.longitude,
        address: detail.address,
        route: state.route,
        origin: state.route == null ? null : state.origin,
        directions: const PoiDirectionsSection(),
      ),
    );
  }

  Widget _buildPage(BuildContext context) {
    final guide = detail.guide;
    final visitTips = detail.visitTips;
    final hasContact = detail.phoneNumber != null || detail.websiteUrl != null;
    return Scaffold(
      backgroundColor: PoiPalette.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 244,
            backgroundColor: PoiPalette.teal,
            foregroundColor: Colors.white,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0x66000000),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => PoiDetailPage._backToExplore(context),
                  tooltip: 'Quay lại',
                  icon: const Icon(Icons.arrow_back, size: 20),
                ),
              ),
            ),
            actions: [
              if (isTraveler)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FavoriteButton(poiId: detail.id),
                ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: _PhotoGallery(
                photos: detail.photos,
                fallbackUrl: detail.photos.firstOrNull?.url,
                poiName: detail.name,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isTraveler)
                        _PoiServiceAction(
                          detail: detail,
                          itineraryId: itineraryId,
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _Tag(label: detail.categoryName, emphasized: true),
                          _Tag(
                            label: _indoorOutdoorLabel(detail.indoorOutdoor),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        detail.name,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: PoiPalette.navy,
                              fontWeight: FontWeight.w800,
                              fontSize: 22,
                              height: 1.2,
                            ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 14,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          PoiRating(
                            rating: detail.averageRating,
                            reviewCount: detail.reviewCount,
                          ),
                          PoiOpenStatus(
                            isOpen: detail.isOpenNow,
                            isOnBreak: detail.isOnBreakNow,
                          ),
                        ],
                      ),
                      if (detail.address case final address?) ...[
                        const SizedBox(height: 12),
                        _IconText(icon: Icons.place_outlined, text: address),
                      ],
                      const SizedBox(height: 6),
                      _IconText(
                        icon: Icons.payments_outlined,
                        text: visitPriceLabel(
                          detail.estimatedVisitCost,
                          detail.costKind,
                        ),
                      ),
                      if (_routePreview != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: const ValueKey('poi-directions-shortcut'),
                            onPressed: _showDirections,
                            icon: const Icon(Icons.straighten, size: 18),
                            label: const Text('Xem khoảng cách'),
                          ),
                        ),
                      ],
                      if (isTraveler) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _addToItinerary(context),
                                style: FilledButton.styleFrom(
                                  backgroundColor: PoiPalette.teal,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                ),
                                icon: const Icon(Icons.playlist_add, size: 18),
                                label: const Text(
                                  'Thêm vào lịch trình',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => context.push(
                                  AppRoutes.createItinerary,
                                  extra: _toSelectablePoi(detail),
                                ),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.edit_calendar_outlined,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Lập lịch chuyến mới',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      PoiSectionCard(
                        title: 'Đặc tính tham quan',
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            _Attribute(
                              icon: Icons.schedule,
                              label: 'Thời lượng',
                              value:
                                  '${detail.averageVisitDurationMinutes} phút',
                            ),
                            _Attribute(
                              icon: detail.hasShelter
                                  ? Icons.umbrella_outlined
                                  : Icons.wb_sunny_outlined,
                              label: 'Mái che',
                              value: detail.hasShelter ? 'Có' : 'Không',
                            ),
                            if (detail.scenicScore case final score?)
                              _Attribute(
                                icon: Icons.landscape_outlined,
                                label: 'Cảnh quan',
                                value: score.toStringAsFixed(1),
                              ),
                            if (detail.photoRating case final rating?)
                              _Attribute(
                                icon: Icons.photo_camera_outlined,
                                label: 'Chụp ảnh',
                                value: rating.toStringAsFixed(1),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (detail.description case final description?)
                        PoiSectionCard(
                          title: 'Giới thiệu',
                          child: Text(
                            description,
                            style: Theme.of(
                              context,
                            ).textTheme.bodyLarge?.copyWith(height: 1.55),
                          ),
                        ),
                      if (visitTips != null) ...[
                        const SizedBox(height: 16),
                        PoiVisitTipsCard(tips: visitTips),
                      ],
                      if (guide != null) ...[
                        const SizedBox(height: 16),
                        PoiGuideCard(guide: guide, launchLink: launchLink),
                      ],
                      if (detail.tags.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        PoiSectionCard(
                          title: 'Từ khoá',
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in detail.tags)
                                _Tag(label: tag.name),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      PoiSectionCard(
                        title: 'Giờ mở cửa',
                        child: _OpeningHoursTable(
                          hours: detail.openingHours,
                          estimated: detail.hoursEstimated,
                          breaks: detail.openingBreaks,
                          specialDays: detail.upcomingSpecialDays,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildLocationCard(),
                      if (hasContact) ...[
                        const SizedBox(height: 16),
                        PoiContactCard(
                          phoneNumber: detail.phoneNumber,
                          websiteUrl: detail.websiteUrl,
                          launchLink: launchLink,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _indoorOutdoorLabel(String value) => switch (value.toLowerCase()) {
    'indoor' => 'Trong nhà',
    'outdoor' => 'Ngoài trời',
    _ => 'Trong & ngoài trời',
  };

  SelectablePoi _toSelectablePoi(PoiDetail detail) => SelectablePoi(
    id: detail.id,
    name: detail.name,
    address: detail.address,
    latitude: detail.latitude,
    longitude: detail.longitude,
    averageVisitDurationMinutes: detail.averageVisitDurationMinutes,
    estimatedVisitCost: detail.estimatedVisitCost,
    openingHoursKnown: detail.openingHours.isNotEmpty,
    hasShelter: detail.hasShelter,
    categoryName: detail.categoryName,
  );

  Future<void> _addToItinerary(BuildContext context) async {
    final useCase = serviceLocator<AddPoiToItineraryUseCase>();
    final id = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AddPoiToItineraryDialog(
        poiId: detail.id,
        poiName: detail.name,
        addPoi: useCase,
        onCreateItinerary: () => context.push(AppRoutes.createItinerary),
      ),
    );
    if (id != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã thêm địa điểm vào lịch trình.')),
      );
      await context.push<void>(AppRoutes.itineraryDetailPath(id));
    }
  }
}

/// The traveler's favorite heart for this place. Hidden when the favorite
/// feature is not registered (e.g. in widget tests).
class _PoiServiceAction extends StatelessWidget {
  const _PoiServiceAction({required this.detail, this.itineraryId});

  final PoiDetail detail;
  final int? itineraryId;

  @override
  Widget build(BuildContext context) {
    final category = detail.categoryName.trim().toLowerCase();
    final isStay = const {
      'lưu trú',
      'hotel',
      'accommodation',
      'resort',
      'homestay',
      'khách sạn',
    }.contains(category);
    final isCommercialService = const {
      'vehicle rental',
      'vehicle',
      'restaurant',
    }.contains(category);
    if (!isStay && !isCommercialService) return const SizedBox.shrink();

    final destination = isStay
        ? AppRoutes.stayDetail(detail.id, itineraryId: itineraryId)
        : AppRoutes.commercialBooking(detail.id, itineraryId: itineraryId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          onPressed: () => context.push(destination),
          child: Text(
            isStay ? 'Xem chi tiết lưu trú' : 'Xem dịch vụ và đặt chỗ',
          ),
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatefulWidget {
  const _FavoriteButton({required this.poiId});

  final int poiId;

  @override
  State<_FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<_FavoriteButton> {
  PoiFavoriteCubit? _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = locateOptional<PoiFavoriteCubit>()?..load(widget.poiId);
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    if (cubit == null) return const SizedBox.shrink();
    return BlocConsumer<PoiFavoriteCubit, PoiFavoriteState>(
      bloc: cubit,
      listenWhen: (previous, current) =>
          previous.status != current.status &&
          current.status == PoiFavoriteStatus.saveFailed,
      listener: (context, _) => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Chưa lưu được yêu thích. Vui lòng thử lại.'),
          ),
        ),
      builder: (context, state) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0x66000000),
          shape: BoxShape.circle,
        ),
        child: IconButton(
          tooltip: state.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
          onPressed: cubit.toggle,
          icon: Icon(
            state.isFavorite ? Icons.favorite : Icons.favorite_border,
            size: 20,
            color: state.isFavorite ? const Color(0xFFFF8A8A) : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _PhotoGallery extends StatefulWidget {
  const _PhotoGallery({
    required this.photos,
    required this.fallbackUrl,
    required this.poiName,
  });

  final List<PoiPhoto> photos;
  final String? fallbackUrl;
  final String poiName;

  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  var _index = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (photos.isEmpty)
          PoiImage(
            url: widget.fallbackUrl,
            semanticLabel: 'Ảnh ${widget.poiName}',
          )
        else
          PageView.builder(
            itemCount: photos.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (_, index) => PoiImage(
              url: photos[index].url,
              semanticLabel: photos[index].caption ?? 'Ảnh ${widget.poiName}',
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black45, Colors.transparent, Colors.black26],
            ),
          ),
        ),
        if (photos.isNotEmpty)
          Positioned(
            right: 12,
            bottom: 12,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Text(
                  '${_index + 1} / ${photos.length} ảnh',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Attribute extends StatelessWidget {
  const _Attribute({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 120, maxWidth: 168),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: PoiPalette.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PoiPalette.line),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 18, color: PoiPalette.teal),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: PoiPalette.muted,
                        fontSize: 11.5,
                      ),
                    ),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpeningHoursTable extends StatelessWidget {
  const _OpeningHoursTable({
    required this.hours,
    this.estimated = false,
    this.breaks = const [],
    this.specialDays = const [],
  });

  final List<PoiOpeningHour> hours;

  /// Weekday lunch breaks (UC-52 batch D).
  final List<PoiOpeningBreak> breaks;

  /// Upcoming special days (UC-52 batch D).
  final List<PoiSpecialDay> specialDays;

  /// The hours are a TripMate planning window, not published ones.
  final bool estimated;

  static const _days = [
    'Chủ nhật',
    'Thứ hai',
    'Thứ ba',
    'Thứ tư',
    'Thứ năm',
    'Thứ sáu',
    'Thứ bảy',
  ];

  @override
  Widget build(BuildContext context) {
    final byDay = {for (final hour in hours) hour.dayOfWeek: hour};
    final breakByDay = {for (final pause in breaks) pause.dayOfWeek: pause};
    final vietnamNow = DateTime.now().toUtc().add(const Duration(hours: 7));
    final today = vietnamNow.weekday % 7;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (estimated && hours.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Giờ mở cửa ước tính: địa điểm không công bố giờ, '
              'TripMate tự đặt khung giờ này để lập lịch.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF7A5A1E),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        for (var day = 0; day < 7; day++) ...[
          _HoursRow(
            day: day,
            hour: byDay[day],
            isToday: day == today,
            pause: breakByDay[day],
          ),
          if (day < 6) const Divider(height: 1),
        ],
        if (specialDays.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Lịch nghỉ đặc biệt',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          for (final day in specialDays)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                '${day.date.split('-').reversed.join('/')}: '
                '${day.isClosed ? 'Đóng cửa' : '${_clock(day.openTime)} – ${_clock(day.closeTime)}'}'
                '${day.note == null ? '' : ' · ${day.note}'}',
                style: TextStyle(
                  color: day.isClosed
                      ? const Color(0xFF7A3E34)
                      : PoiPalette.teal,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ],
    );
  }

  static String _clock(String? value) =>
      value != null && value.length >= 5 ? value.substring(0, 5) : '';
}

class _HoursRow extends StatelessWidget {
  const _HoursRow({
    required this.day,
    required this.hour,
    required this.isToday,
    this.pause,
  });

  final int day;
  final PoiOpeningHour? hour;
  final bool isToday;
  final PoiOpeningBreak? pause;

  @override
  Widget build(BuildContext context) {
    final openTime = hour?.openTime;
    final closeTime = hour?.closeTime;
    final breakOfDay = pause;
    final hoursLabel =
        hour?.isClosed == false && openTime != null && closeTime != null
        ? breakOfDay == null
              ? '${_time(openTime)} – ${_time(closeTime)}'
              : '${_time(openTime)} – ${_time(breakOfDay.breakStart)}, '
                    '${_time(breakOfDay.breakEnd)} – ${_time(closeTime)}'
        : null;
    final closed = hoursLabel == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isToday ? PoiPalette.tealSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _OpeningHoursTable._days[day],
                style: TextStyle(
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            Text(
              hoursLabel ?? 'Đóng cửa',
              style: TextStyle(
                color: closed ? PoiPalette.muted : PoiPalette.teal,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _time(String value) =>
      value.length >= 5 ? value.substring(0, 5) : value;
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.emphasized = false});
  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: emphasized ? PoiPalette.tealSoft : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: emphasized ? PoiPalette.tealSoft : PoiPalette.line,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            color: emphasized ? PoiPalette.teal : PoiPalette.navy,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _IconText extends StatelessWidget {
  const _IconText({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: PoiPalette.teal),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _DetailMessagePage extends StatelessWidget {
  const _DetailMessagePage({
    required this.icon,
    required this.title,
    required this.message,
    required this.onBack,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onBack;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: onBack,
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 64, color: PoiPalette.teal),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                if (onRetry != null) ...[
                  FilledButton(
                    onPressed: onRetry,
                    child: const Text('Thử lại'),
                  ),
                  const SizedBox(height: 8),
                ],
                TextButton(onPressed: onBack, child: const Text('Về Khám phá')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension _FirstOrNull<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
