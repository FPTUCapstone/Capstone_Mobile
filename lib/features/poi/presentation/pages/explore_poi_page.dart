import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/poi/data/fixtures/category_fixtures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/add_poi_to_itinerary_dialog.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_list_card.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_map_preview.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/add_poi_to_itinerary_use_case.dart';

class ExplorePoiPage extends StatefulWidget {
  const ExplorePoiPage({
    this.isTraveler = false,
    this.showCategoryPreview,
    this.onOpenTours,
    super.key,
  });

  final bool isTraveler;
  final bool? showCategoryPreview;
  final VoidCallback? onOpenTours;

  @override
  State<ExplorePoiPage> createState() => _ExplorePoiPageState();
}

class _ExplorePoiPageState extends State<ExplorePoiPage> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<PoiListCubit>().state.query.search,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canAddToItinerary =
        widget.isTraveler &&
        serviceLocator.isRegistered<AddPoiToItineraryUseCase>();
    return Scaffold(
      backgroundColor: PoiPalette.background,
      body: SafeArea(
        child: BlocBuilder<PoiListCubit, PoiListState>(
          builder: (context, state) {
            final cubit = context.read<PoiListCubit>();
            final showCategoryPreview =
                widget.showCategoryPreview ?? _categoryPreviewEnabled();
            return Column(
              children: [
                _ExploreHeader(
                  controller: _searchController,
                  isTraveler: widget.isTraveler,
                  onSearch: cubit.submitSearch,
                  onClearSearch: () {
                    _searchController.clear();
                    cubit.submitSearch('');
                  },
                ),
                _ExploreControls(
                  state: state,
                  cubit: cubit,
                  isTraveler: widget.isTraveler,
                  onOpenTours: widget.onOpenTours,
                  showStays: widget.isTraveler,
                  showCategoryPreview: showCategoryPreview,
                  onResetFilters: () {
                    _searchController.clear();
                    cubit.resetFilters();
                  },
                ),
                if (state.locationMessage case final message?)
                  _InlineNotice(
                    message: message,
                    icon: state.query.hasOrigin
                        ? Icons.my_location_rounded
                        : Icons.location_off_outlined,
                    onDismiss: cubit.dismissLocationMessage,
                  ),
                if (state.favoriteErrorMessage case final message?)
                  _InlineNotice(
                    message: message,
                    icon: Icons.favorite_border_rounded,
                    onDismiss: cubit.dismissFavoriteError,
                  ),
                if (state.validationFailure case final failure?)
                  _InlineNotice(
                    message:
                        failure.fieldErrors.values
                            .expand((messages) => messages)
                            .firstOrNull ??
                        failure.message,
                    icon: Icons.info_outline,
                  ),
                if (state.failure != null && state.items.isNotEmpty)
                  _InlineNotice(
                    message: state.failure!.message,
                    icon: Icons.cloud_off_outlined,
                  ),
                Expanded(
                  child: state.isMapView
                      ? PoiMapPreview(state: state, cubit: cubit)
                      : _PoiListBody(
                          state: state,
                          cubit: cubit,
                          isTraveler: widget.isTraveler,
                          canAddToItinerary: canAddToItinerary,
                          onToggleFavorite: (poi) =>
                              _handleFavoriteTap(context, cubit, poi),
                          onAddToItinerary: canAddToItinerary
                              ? (poi) => _handleAddToItinerary(context, poi)
                              : null,
                          onReset: () {
                            _searchController.clear();
                            cubit.resetFilters();
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _handleFavoriteTap(
    BuildContext context,
    PoiListCubit cubit,
    PoiSummary poi,
  ) {
    if (!widget.isTraveler) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Đăng nhập để lưu địa điểm yêu thích.'),
            action: SnackBarAction(
              label: 'Đăng nhập',
              onPressed: () => context.go(AppRoutes.login),
            ),
          ),
        );
      return;
    }
    cubit.toggleFavorite(poi.id);
  }

  Future<void> _handleAddToItinerary(
    BuildContext context,
    PoiSummary poi,
  ) async {
    final addPoi = serviceLocator<AddPoiToItineraryUseCase>();
    final itineraryId = await showDialog<int>(
      context: context,
      builder: (_) => AddPoiToItineraryDialog(poiId: poi.id, addPoi: addPoi),
    );
    if (itineraryId == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Đã thêm "${poi.name}" vào lịch trình.'),
          action: SnackBarAction(
            label: 'Xem',
            onPressed: () =>
                context.push(AppRoutes.itineraryDetailPath(itineraryId)),
          ),
        ),
      );
  }

  bool _categoryPreviewEnabled() {
    if (!serviceLocator.isRegistered<AppConfig>()) return false;
    return serviceLocator<AppConfig>().categoryPreviewEnabled;
  }
}

class _ExploreHeader extends StatelessWidget {
  const _ExploreHeader({
    required this.controller,
    required this.isTraveler,
    required this.onSearch,
    required this.onClearSearch,
  });

  final TextEditingController controller;
  final bool isTraveler;
  final ValueChanged<String> onSearch;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: PoiPalette.line, width: 1)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Khám phá miền Trung',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: PoiPalette.navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'TripMate',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: PoiPalette.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isTraveler) ...[
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => context.go(AppRoutes.login),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: PoiPalette.teal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Đăng nhập'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final hasText = value.text.trim().isNotEmpty;
                return TextField(
                  controller: controller,
                  maxLength: 200,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  textInputAction: TextInputAction.search,
                  onSubmitted: onSearch,
                  decoration: InputDecoration(
                    hintText: 'Tìm danh lam, bãi biển, quán ăn…',
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 19,
                      color: PoiPalette.muted,
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasText)
                          IconButton(
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 36,
                            ),
                            tooltip: 'Xóa từ khóa',
                            onPressed: onClearSearch,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 17,
                              color: PoiPalette.muted,
                            ),
                          ),
                        IconButton(
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          tooltip: 'Tìm kiếm',
                          onPressed: () => onSearch(controller.text),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: PoiPalette.teal,
                          ),
                        ),
                      ],
                    ),
                    filled: true,
                    fillColor: PoiPalette.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PoiPalette.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PoiPalette.line),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ExploreControls extends StatelessWidget {
  const _ExploreControls({
    required this.state,
    required this.cubit,
    required this.isTraveler,
    required this.showCategoryPreview,
    required this.showStays,
    required this.onResetFilters,
    this.onOpenTours,
  });

  final PoiListState state;
  final PoiListCubit cubit;
  final bool isTraveler;
  final bool showCategoryPreview;
  final bool showStays;
  final VoidCallback onResetFilters;
  final VoidCallback? onOpenTours;

  List<PoiCategoryOption> get _resolvedCategories {
    if (state.categories.isNotEmpty) return state.categories;
    if (!showCategoryPreview) return const [];
    return poiCategoryPreviewFixtures
        .map(
          (fixture) => PoiCategoryOption(
            id: fixture.id,
            name: fixture.name,
            poiCount: 0,
          ),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final categories = _resolvedCategories;
    final selectedCategoryName = categories
        .where((category) => category.id == state.query.categoryId)
        .map((category) => category.name)
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Danh sách'),
                      ),
                    ),
                    ButtonSegment(
                      value: true,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Bản đồ'),
                      ),
                    ),
                  ],
                  selected: {state.isMapView},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    cubit.setMapView(selection.first);
                  },
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 6),
                    ),
                    side: const WidgetStatePropertyAll(
                      BorderSide(color: PoiPalette.line),
                    ),
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? PoiPalette.teal
                          : Colors.white,
                    ),
                    foregroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? Colors.white
                          : PoiPalette.navy,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isTraveler) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _CategoryChip(
                    label: 'Dành cho bạn',
                    selected: state.feed == PoiFeed.personalized,
                    onSelected: () => cubit.setFeed(PoiFeed.personalized),
                  ),
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: 'Nổi bật',
                    selected: state.feed == PoiFeed.popular,
                    onSelected: () => cubit.setFeed(PoiFeed.popular),
                  ),
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: 'Gần bạn',
                    selected: state.feed == PoiFeed.nearby,
                    onSelected: () => cubit.setFeed(PoiFeed.nearby),
                  ),
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: 'Đã lưu',
                    selected: state.feed == PoiFeed.favorites,
                    onSelected: () => cubit.setFeed(PoiFeed.favorites),
                  ),
                ],
              ),
            ),
          ],
          if (state.cities.isNotEmpty) ...[
            const SizedBox(height: 6),
            _CityChipsRow(
              cities: state.cities,
              selectedCity: state.query.city,
              onSelectCity: cubit.selectCity,
            ),
          ],
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: state.isLocating
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          state.query.hasOrigin
                              ? Icons.my_location_rounded
                              : Icons.location_searching_rounded,
                          size: 15,
                          color: state.query.hasOrigin
                              ? Colors.white
                              : PoiPalette.teal,
                        ),
                  label: Text(
                    state.isLocating
                        ? 'Đang định vị…'
                        : state.query.hasOrigin
                        ? 'Đã bật vị trí'
                        : 'Định vị',
                    style: TextStyle(
                      color: state.query.hasOrigin
                          ? Colors.white
                          : PoiPalette.navy,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                  backgroundColor: state.query.hasOrigin
                      ? PoiPalette.teal
                      : Colors.white,
                  side: BorderSide(
                    color: state.query.hasOrigin
                        ? PoiPalette.teal
                        : PoiPalette.line,
                  ),
                  shape: const StadiumBorder(),
                  onPressed: state.isLocating ? null : cubit.toggleLocation,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                if (state.query.hasOrigin) ...[
                  const SizedBox(width: 6),
                  PopupMenuButton<double?>(
                    onSelected: cubit.setMaxDistanceKm,
                    itemBuilder: (_) => const [
                      PopupMenuItem<double?>(
                        value: null,
                        child: Text('Mọi khoảng cách'),
                      ),
                      PopupMenuItem<double?>(
                        value: 2,
                        child: Text('Trong 2 km'),
                      ),
                      PopupMenuItem<double?>(
                        value: 5,
                        child: Text('Trong 5 km'),
                      ),
                      PopupMenuItem<double?>(
                        value: 10,
                        child: Text('Trong 10 km'),
                      ),
                      PopupMenuItem<double?>(
                        value: 25,
                        child: Text('Trong 25 km'),
                      ),
                    ],
                    child: _ControlChip(
                      icon: Icons.radar_rounded,
                      label: state.query.maxDistanceKm == null
                          ? 'Bán kính'
                          : '${state.query.maxDistanceKm!.toStringAsFixed(0)} km',
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Đang mở cửa'),
                  avatar: const Icon(
                    Icons.schedule_outlined,
                    size: 15,
                    color: PoiPalette.teal,
                  ),
                  selected: state.query.openNow,
                  onSelected: cubit.setOpenNow,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                const SizedBox(width: 6),
                PopupMenuButton<PoiSort>(
                  onSelected: cubit.setSort,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: PoiSort.popular,
                      child: Text('Nổi bật'),
                    ),
                    const PopupMenuItem(
                      value: PoiSort.name,
                      child: Text('Tên A–Z'),
                    ),
                    if (state.query.hasOrigin)
                      const PopupMenuItem(
                        value: PoiSort.distance,
                        child: Text('Gần nhất'),
                      ),
                    const PopupMenuItem(
                      value: PoiSort.rating,
                      child: Text('Đánh giá cao'),
                    ),
                  ],
                  child: _ControlChip(
                    icon: Icons.sort_rounded,
                    label: switch (state.query.sort) {
                      PoiSort.popular => 'Nổi bật',
                      PoiSort.name => 'Tên A–Z',
                      PoiSort.distance => 'Gần nhất',
                      PoiSort.rating => 'Đánh giá cao',
                    },
                  ),
                ),
                if (categories.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(
                      Icons.tune_rounded,
                      size: 15,
                      color: PoiPalette.teal,
                    ),
                    label: Text(selectedCategoryName ?? 'Danh mục'),
                    onPressed: () => _openCategorySheet(
                      context,
                      categories: categories,
                      selectedId: state.query.categoryId,
                      onSelect: cubit.selectCategory,
                    ),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
                const SizedBox(width: 6),
                ActionChip(
                  avatar: const Icon(
                    Icons.tour_outlined,
                    size: 15,
                    color: PoiPalette.teal,
                  ),
                  label: const Text('Tìm tour'),
                  onPressed:
                      onOpenTours ?? () => context.push(AppRoutes.tourSearch),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                if (showStays) ...[
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(
                      Icons.storefront_outlined,
                      size: 15,
                      color: PoiPalette.teal,
                    ),
                    label: const Text('Dịch vụ'),
                    onPressed: () =>
                        context.push(AppRoutes.commercialServicesHub),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
                if (state.hasActiveFilters) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: onResetFilters,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: PoiPalette.teal,
                      textStyle: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    child: const Text('Xóa bộ lọc'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openCategorySheet(
    BuildContext context, {
    required List<PoiCategoryOption> categories,
    required int? selectedId,
    required ValueChanged<int?> onSelect,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chọn danh mục',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    color: PoiPalette.navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _CategoryChip(
                          label: 'Tất cả',
                          selected: selectedId == null,
                          onSelected: () {
                            onSelect(null);
                            Navigator.of(sheetContext).pop();
                          },
                        ),
                        for (final category in categories)
                          _CategoryChip(
                            label: category.poiCount > 0
                                ? '${category.name} (${category.poiCount})'
                                : category.name,
                            selected: selectedId == category.id,
                            onSelected: () {
                              onSelect(category.id);
                              Navigator.of(sheetContext).pop();
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CityChipsRow extends StatelessWidget {
  const _CityChipsRow({
    required this.cities,
    required this.selectedCity,
    required this.onSelectCity,
  });

  final List<PoiCityOption> cities;
  final String? selectedCity;
  final ValueChanged<String?> onSelectCity;

  @override
  Widget build(BuildContext context) {
    final visibleCities = cities.length > 4 ? cities.take(3).toList() : cities;
    final hasOverflow = cities.length > 4;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _CategoryChip(
            label: 'Tất cả điểm đến',
            selected: selectedCity == null,
            onSelected: () => onSelectCity(null),
          ),
          for (final option in visibleCities) ...[
            const SizedBox(width: 6),
            _CategoryChip(
              label: '${option.city} (${option.poiCount})',
              selected: selectedCity == option.city,
              onSelected: () => onSelectCity(option.city),
            ),
          ],
          if (hasOverflow) ...[
            const SizedBox(width: 6),
            ActionChip(
              label: const Text('Xem thêm'),
              onPressed: () => _openCityPicker(context),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openCityPicker(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        var filter = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final normalized = filter.trim().toLowerCase();
            final filtered = cities
                .where(
                  (option) =>
                      normalized.isEmpty ||
                      option.city.toLowerCase().contains(normalized),
                )
                .toList(growable: false);
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  4,
                  16,
                  MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chọn điểm đến',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: PoiPalette.navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Tìm thành phố…',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search, size: 18),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onChanged: (value) => setModalState(() => filter = value),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          ListTile(
                            dense: true,
                            title: const Text('Tất cả điểm đến'),
                            trailing: selectedCity == null
                                ? const Icon(
                                    Icons.check,
                                    color: PoiPalette.teal,
                                  )
                                : null,
                            onTap: () {
                              onSelectCity(null);
                              Navigator.of(sheetContext).pop();
                            },
                          ),
                          for (final option in filtered)
                            ListTile(
                              dense: true,
                              title: Text(option.city),
                              subtitle: Text('${option.poiCount} địa điểm'),
                              trailing: selectedCity == option.city
                                  ? const Icon(
                                      Icons.check,
                                      color: PoiPalette.teal,
                                    )
                                  : null,
                              onTap: () {
                                onSelectCity(option.city);
                                Navigator.of(sheetContext).pop();
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _PoiListBody extends StatelessWidget {
  const _PoiListBody({
    required this.state,
    required this.cubit,
    required this.isTraveler,
    required this.canAddToItinerary,
    required this.onToggleFavorite,
    required this.onReset,
    this.onAddToItinerary,
  });

  final PoiListState state;
  final PoiListCubit cubit;
  final bool isTraveler;
  final bool canAddToItinerary;
  final ValueChanged<PoiSummary> onToggleFavorite;
  final ValueChanged<PoiSummary>? onAddToItinerary;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    if (state.status == PoiListStatus.loading) {
      return const _PoiSkeletonList();
    }
    if (state.status == PoiListStatus.failure && state.items.isEmpty) {
      return _CenteredState(
        icon: Icons.cloud_off_outlined,
        title: 'Chưa thể tải địa điểm',
        message: state.failure?.message ?? 'Vui lòng thử lại.',
        actionLabel: 'Thử lại',
        onAction: () => cubit.loadInitial(isTraveler: isTraveler),
      );
    }
    if (state.items.isEmpty) {
      return _CenteredState(
        icon: Icons.travel_explore,
        title: 'Không tìm thấy địa điểm phù hợp',
        message: 'Hãy thử mở rộng bán kính hoặc bỏ bớt bộ lọc.',
        actionLabel: 'Đặt lại tìm kiếm và bộ lọc',
        onAction: onReset,
        secondaryActions: [
          if (state.query.openNow)
            OutlinedButton(
              onPressed: () => cubit.setOpenNow(false),
              child: const Text('Bỏ lọc đang mở cửa'),
            ),
          if (state.query.hasOrigin && state.query.maxDistanceKm != null)
            OutlinedButton(
              onPressed: cubit.expandRadius,
              child: const Text('Mở rộng bán kính'),
            ),
        ],
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.maxScrollExtent > 0 &&
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent * 0.85) {
          cubit.loadNextPage();
        }
        return false;
      },
      child: RefreshIndicator(
        onRefresh: cubit.refresh,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: state.items.length + 2,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.query.city != null
                        ? 'Tìm thấy ${state.totalCount} địa điểm tại ${state.query.city}'
                        : 'Tìm thấy ${state.totalCount} địa điểm',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: PoiPalette.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (state.personalizedCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${state.personalizedCount} địa điểm phù hợp được xếp trước.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: PoiPalette.muted),
                    ),
                  ],
                ],
              );
            }
            if (index > state.items.length) {
              return state.isLoadingMore
                  ? const _LoadingMore()
                  : const SizedBox.shrink();
            }
            final poi = state.items[index - 1];
            return PoiListCard(
              poi: poi,
              isFavorite: state.favoriteIds.contains(poi.id),
              isFavoritePending: state.pendingFavoriteIds.contains(poi.id),
              onToggleFavorite: () => onToggleFavorite(poi),
              onAddToItinerary: canAddToItinerary && onAddToItinerary != null
                  ? () => onAddToItinerary!(poi)
                  : null,
              onTap: () => context.push(AppRoutes.poiDetail(poi.id)),
            );
          },
        ),
      ),
    );
  }
}

class _ControlChip extends StatelessWidget {
  const _ControlChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: PoiPalette.line),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: PoiPalette.teal),
              const SizedBox(width: 5),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: PoiPalette.navy,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      showCheckmark: false,
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: PoiPalette.teal,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? PoiPalette.teal : PoiPalette.line),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        color: selected ? Colors.white : PoiPalette.navy,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({
    required this.message,
    required this.icon,
    this.onDismiss,
  });

  final String message;
  final IconData icon;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: PoiPalette.tealSoft,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          dense: true,
          leading: Icon(icon, color: PoiPalette.teal),
          title: Text(message),
          trailing: onDismiss == null
              ? null
              : IconButton(
                  onPressed: onDismiss,
                  tooltip: 'Đóng thông báo',
                  icon: const Icon(Icons.close),
                ),
        ),
      ),
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.secondaryActions = const [],
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final List<Widget> secondaryActions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: PoiPalette.teal),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            if (secondaryActions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: secondaryActions,
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

class _PoiSkeletonList extends StatelessWidget {
  const _PoiSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => Container(
        height: 126,
        decoration: BoxDecoration(
          color: Colors.white54,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 84,
              decoration: BoxDecoration(
                color: PoiPalette.line,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 18, color: PoiPalette.line),
                  const SizedBox(height: 10),
                  FractionallySizedBox(
                    widthFactor: 0.6,
                    child: Container(height: 14, color: PoiPalette.line),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingMore extends StatelessWidget {
  const _LoadingMore();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải thêm địa điểm',
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
