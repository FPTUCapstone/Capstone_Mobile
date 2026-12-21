import 'dart:async';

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
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

class ExplorePoiPage extends StatefulWidget {
  const ExplorePoiPage({
    this.isTraveler = false,
    this.showCategoryPreview,
    this.onOpenTours,
    this.onOpenPreferences,
    super.key,
  });

  final bool isTraveler;
  final bool? showCategoryPreview;
  final VoidCallback? onOpenTours;

  /// Opens Travel Preferences; defaults to the traveler preferences route.
  final Future<void> Function()? onOpenPreferences;

  @override
  State<ExplorePoiPage> createState() => _ExplorePoiPageState();
}

class _ExplorePoiPageState extends State<ExplorePoiPage> {
  late final TextEditingController _searchController;
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<PoiListCubit>().state.query.search,
    );
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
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
        child: BlocConsumer<PoiListCubit, PoiListState>(
          listenWhen: (previous, current) =>
              previous.query.copyWith(page: 1) !=
                  current.query.copyWith(page: 1) ||
              previous.feed != current.feed,
          listener: (context, state) {
            if (_scrollController.hasClients && _scrollController.offset > 0) {
              _scrollController.jumpTo(0);
            }
            if ((state.query.search == null || state.query.search!.isEmpty) &&
                _searchController.text.isNotEmpty) {
              _searchController.clear();
            }
          },
          builder: (context, state) {
            final cubit = context.read<PoiListCubit>();
            final showCategoryPreview =
                widget.showCategoryPreview ?? _categoryPreviewEnabled();
            final categories = _resolveCategories(state, showCategoryPreview);
            return Column(
              children: [
                _ExploreHeader(
                  controller: _searchController,
                  isTraveler: widget.isTraveler,
                  filterCount: state.filterSheetCount,
                  onSearch: (query) {
                    _dismissKeyboard();
                    cubit.submitSearch(query);
                  },
                  onClearSearch: () {
                    _dismissKeyboard();
                    _searchController.clear();
                    cubit.submitSearch('');
                  },
                  onOpenFilters: () {
                    _dismissKeyboard();
                    _openFilterSheet(
                      context,
                      state: state,
                      cubit: cubit,
                      categories: categories,
                    );
                  },
                ),
                _ExploreControls(
                  state: state,
                  cubit: cubit,
                  isTraveler: widget.isTraveler,
                  categories: categories,
                  onOpenTours: widget.onOpenTours,
                  showStays: widget.isTraveler,
                  onResetFilters: () {
                    _dismissKeyboard();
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
                          scrollController: _scrollController,
                          isTraveler: widget.isTraveler,
                          canAddToItinerary: canAddToItinerary,
                          onToggleFavorite: (poi) =>
                              _handleFavoriteTap(context, cubit, poi),
                          onAddToItinerary: canAddToItinerary
                              ? (poi) => _handleAddToItinerary(context, poi)
                              : null,
                          onNotInterested:
                              widget.isTraveler &&
                                  state.feed == PoiFeed.personalized
                              ? (poi) =>
                                    _handleNotInterested(context, cubit, poi)
                              : null,
                          onOpenPreferences: () => _openPreferences(cubit),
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

  List<PoiCategoryOption> _resolveCategories(
    PoiListState state,
    bool showCategoryPreview,
  ) {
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

  /// "Không quan tâm": hides the place at once, offers "Hoàn tác" for five
  /// seconds, then sends the dislike unless the traveler undid it.
  void _handleNotInterested(
    BuildContext context,
    PoiListCubit cubit,
    PoiSummary poi,
  ) {
    if (!cubit.dismissNotInterested(poi.id)) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: const Text('Đã ẩn khỏi gợi ý.'),
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () => cubit.undoNotInterested(poi.id),
        ),
      ),
    );
    unawaited(
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action) {
          unawaited(cubit.confirmNotInterested(poi.id));
        }
      }),
    );
  }

  Future<void> _openPreferences(PoiListCubit cubit) async {
    final open = widget.onOpenPreferences;
    if (open != null) {
      await open();
    } else {
      await context.push(AppRoutes.travelerPreferences);
    }
    if (mounted) await cubit.refresh();
  }

  Future<void> _handleAddToItinerary(
    BuildContext context,
    PoiSummary poi,
  ) async {
    final addPoi = serviceLocator<AddPoiToItineraryUseCase>();
    final itineraryId = await showDialog<int>(
      context: context,
      builder: (_) => AddPoiToItineraryDialog(
        poiId: poi.id,
        poiName: poi.name,
        addPoi: addPoi,
        onCreateItinerary: () => context.push(AppRoutes.createItinerary),
      ),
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

  Future<void> _openFilterSheet(
    BuildContext context, {
    required PoiListState state,
    required PoiListCubit cubit,
    required List<PoiCategoryOption> categories,
  }) async {
    var openNow = state.query.openNow;
    var categoryId = state.query.categoryId;
    var maxDistanceKm = state.query.maxDistanceKm;
    var sort = state.query.sort;
    final hasOrigin = state.query.hasOrigin;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.82,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Bộ lọc & sắp xếp',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: PoiPalette.navy,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Đóng bộ lọc',
                            onPressed: () => Navigator.of(sheetContext).pop(),
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: PoiPalette.line),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: PoiPalette.teal,
                              title: const Text(
                                'Chỉ hiện nơi đang mở cửa',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: PoiPalette.navy,
                                ),
                              ),
                              value: openNow,
                              onChanged: (value) =>
                                  setModalState(() => openNow = value),
                            ),
                            const SizedBox(height: 8),
                            const _SheetSectionTitle('Sắp xếp theo'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _CategoryChip(
                                  label: 'Nổi bật',
                                  selected: sort == PoiSort.popular,
                                  onSelected: () => setModalState(
                                    () => sort = PoiSort.popular,
                                  ),
                                ),
                                _CategoryChip(
                                  label: 'Đánh giá cao',
                                  selected: sort == PoiSort.rating,
                                  onSelected: () => setModalState(
                                    () => sort = PoiSort.rating,
                                  ),
                                ),
                                if (hasOrigin)
                                  _CategoryChip(
                                    label: 'Gần nhất',
                                    selected: sort == PoiSort.distance,
                                    onSelected: () => setModalState(
                                      () => sort = PoiSort.distance,
                                    ),
                                  ),
                                _CategoryChip(
                                  label: 'Tên A–Z',
                                  selected: sort == PoiSort.name,
                                  onSelected: () =>
                                      setModalState(() => sort = PoiSort.name),
                                ),
                              ],
                            ),
                            if (hasOrigin) ...[
                              const SizedBox(height: 16),
                              const _SheetSectionTitle('Bán kính tìm kiếm'),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _CategoryChip(
                                    label: 'Mọi khoảng cách',
                                    selected: maxDistanceKm == null,
                                    onSelected: () => setModalState(
                                      () => maxDistanceKm = null,
                                    ),
                                  ),
                                  for (final km in const [2.0, 5.0, 10.0, 25.0])
                                    _CategoryChip(
                                      label: '${km.toInt()} km',
                                      selected: maxDistanceKm == km,
                                      onSelected: () => setModalState(
                                        () => maxDistanceKm = km,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            if (categories.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              const _SheetSectionTitle('Danh mục'),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _CategoryChip(
                                    label: 'Tất cả',
                                    selected: categoryId == null,
                                    onSelected: () =>
                                        setModalState(() => categoryId = null),
                                  ),
                                  for (final category in categories)
                                    _CategoryChip(
                                      label: category.poiCount > 0
                                          ? '${category.name} (${formatViInt(category.poiCount)})'
                                          : category.name,
                                      selected: categoryId == category.id,
                                      onSelected: () => setModalState(
                                        () => categoryId = category.id,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: PoiPalette.line),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.of(sheetContext).pop();
                                _searchController.clear();
                                cubit.resetFilters();
                              },
                              child: const Text('Xóa bộ lọc'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: PoiPalette.teal,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                Navigator.of(sheetContext).pop();
                                cubit.applyFilters(
                                  openNow: openNow,
                                  categoryId: categoryId,
                                  maxDistanceKm: maxDistanceKm,
                                  sort: sort,
                                );
                              },
                              child: const Text('Áp dụng'),
                            ),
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

  bool _categoryPreviewEnabled() {
    if (!serviceLocator.isRegistered<AppConfig>()) return false;
    return serviceLocator<AppConfig>().categoryPreviewEnabled;
  }
}

class _SheetSectionTitle extends StatelessWidget {
  const _SheetSectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: PoiPalette.navy,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _ExploreHeader extends StatelessWidget {
  const _ExploreHeader({
    required this.controller,
    required this.isTraveler,
    required this.filterCount,
    required this.onSearch,
    required this.onClearSearch,
    required this.onOpenFilters,
  });

  final TextEditingController controller;
  final bool isTraveler;
  final int filterCount;
  final ValueChanged<String> onSearch;
  final VoidCallback onClearSearch;
  final VoidCallback onOpenFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: PoiPalette.line, width: 1)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Khám phá miền Trung',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: PoiPalette.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!isTraveler) ...[
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => context.go(AppRoutes.login),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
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
            Row(
              children: [
                Expanded(
                  child: ValueListenableBuilder<TextEditingValue>(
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
                                    width: 34,
                                    height: 34,
                                  ),
                                  tooltip: 'Xóa từ khóa',
                                  onPressed: onClearSearch,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: PoiPalette.muted,
                                  ),
                                ),
                              IconButton(
                                constraints: const BoxConstraints.tightFor(
                                  width: 36,
                                  height: 36,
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
                            borderSide: const BorderSide(
                              color: PoiPalette.line,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: PoiPalette.line,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: filterCount > 0
                      ? 'Mở bộ lọc ($filterCount đang áp dụng)'
                      : 'Mở bộ lọc',
                  child: Badge(
                    isLabelVisible: filterCount > 0,
                    label: Text('$filterCount'),
                    backgroundColor: PoiPalette.teal,
                    child: IconButton.outlined(
                      key: const Key('poi-filter-button'),
                      tooltip: 'Bộ lọc',
                      onPressed: onOpenFilters,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(42, 42),
                        backgroundColor: filterCount > 0
                            ? PoiPalette.tealSoft
                            : Colors.white,
                        foregroundColor: PoiPalette.teal,
                        side: BorderSide(
                          color: filterCount > 0
                              ? PoiPalette.teal
                              : PoiPalette.line,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 20),
                    ),
                  ),
                ),
              ],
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
    required this.categories,
    required this.showStays,
    required this.onResetFilters,
    this.onOpenTours,
  });

  final PoiListState state;
  final PoiListCubit cubit;
  final bool isTraveler;
  final List<PoiCategoryOption> categories;
  final bool showStays;
  final VoidCallback onResetFilters;
  final VoidCallback? onOpenTours;

  @override
  Widget build(BuildContext context) {
    final selectedCategoryName = categories
        .where((category) => category.id == state.query.categoryId)
        .map((category) => category.name)
        .firstOrNull;

    final activeChips = <Widget>[
      if (state.query.openNow)
        _RemovableChip(
          label: 'Đang mở cửa',
          onRemove: () => cubit.setOpenNow(false),
        ),
      if (selectedCategoryName != null)
        _RemovableChip(
          label: selectedCategoryName,
          onRemove: () => cubit.selectCategory(null),
        ),
      if (state.query.maxDistanceKm != null)
        _RemovableChip(
          label: '${state.query.maxDistanceKm!.toStringAsFixed(0)} km',
          onRemove: () => cubit.setMaxDistanceKm(null),
        ),
      if (state.hasCustomSort)
        _RemovableChip(
          label: _sortLabel(state.query.sort),
          onRemove: () => cubit.setSort(state.defaultSort),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (state.cities.isNotEmpty) ...[
                  _CityPickerChip(
                    cities: state.cities,
                    selectedCity: state.query.city,
                    onSelectCity: cubit.selectCity,
                  ),
                  const SizedBox(width: 6),
                ],
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Danh sách')),
                    ButtonSegment(value: true, label: Text('Bản đồ')),
                  ],
                  selected: {state.isMapView},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    _dismissKeyboard();
                    cubit.setMapView(selection.first);
                  },
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8),
                    ),
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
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
                const SizedBox(width: 6),
                ActionChip(
                  tooltip: state.query.hasOrigin
                      ? 'Tắt định vị'
                      : 'Bật định vị',
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 3),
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
                        ? 'Đang tìm…'
                        : state.query.hasOrigin
                        ? 'Vị trí'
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
                  onPressed: state.isLocating
                      ? null
                      : () {
                          _dismissKeyboard();
                          cubit.toggleLocation();
                        },
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (isTraveler) ...[
                  _CategoryChip(
                    label: 'Dành cho bạn',
                    selected: state.feed == PoiFeed.personalized,
                    onSelected: () {
                      _dismissKeyboard();
                      cubit.setFeed(PoiFeed.personalized);
                    },
                  ),
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: 'Nổi bật',
                    selected: state.feed == PoiFeed.popular,
                    onSelected: () {
                      _dismissKeyboard();
                      cubit.setFeed(PoiFeed.popular);
                    },
                  ),
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: 'Gần bạn',
                    selected: state.feed == PoiFeed.nearby,
                    onSelected: () {
                      _dismissKeyboard();
                      cubit.setFeed(PoiFeed.nearby);
                    },
                  ),
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: 'Đã lưu',
                    selected: state.feed == PoiFeed.favorites,
                    onSelected: () {
                      _dismissKeyboard();
                      cubit.setFeed(PoiFeed.favorites);
                    },
                  ),
                  const SizedBox(width: 6),
                ] else ...[
                  // Guests see the personal feed as an invitation to sign in.
                  _CategoryChip(
                    label: 'Dành cho bạn',
                    selected: false,
                    onSelected: () {
                      _dismissKeyboard();
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: const Text(
                              'Đăng nhập để nhận gợi ý theo sở thích.',
                            ),
                            persist: false,
                            action: SnackBarAction(
                              label: 'Đăng nhập',
                              onPressed: () => context.go(AppRoutes.login),
                            ),
                          ),
                        );
                    },
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Đang mở cửa'),
                    selected: state.query.openNow,
                    onSelected: cubit.setOpenNow,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 6),
                ],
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
              ],
            ),
          ),
          if (activeChips.isNotEmpty || state.hasActiveFilters) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in activeChips) ...[
                    chip,
                    const SizedBox(width: 6),
                  ],
                  TextButton(
                    onPressed: onResetFilters,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: PoiPalette.teal,
                      textStyle: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    child: const Text('Xóa bộ lọc'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _sortLabel(PoiSort sort) => switch (sort) {
    PoiSort.popular => 'Nổi bật',
    PoiSort.name => 'Tên A–Z',
    PoiSort.distance => 'Gần nhất',
    PoiSort.rating => 'Đánh giá cao',
  };
}

class _RemovableChip extends StatelessWidget {
  const _RemovableChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return InputChip(
      label: Text(label),
      onDeleted: onRemove,
      deleteIconColor: PoiPalette.teal,
      backgroundColor: PoiPalette.tealSoft,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelStyle: const TextStyle(
        color: PoiPalette.tealDark,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _CityPickerChip extends StatelessWidget {
  const _CityPickerChip({
    required this.cities,
    required this.selectedCity,
    required this.onSelectCity,
  });

  final List<PoiCityOption> cities;
  final String? selectedCity;
  final ValueChanged<String?> onSelectCity;

  @override
  Widget build(BuildContext context) {
    final isSelected = selectedCity != null;
    return ActionChip(
      key: const Key('poi-city-picker'),
      tooltip: 'Chọn điểm đến',
      padding: const EdgeInsets.symmetric(horizontal: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 3),
      avatar: Icon(
        Icons.place_outlined,
        size: 15,
        color: isSelected ? Colors.white : PoiPalette.teal,
      ),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            selectedCity ?? 'Tất cả',
            style: TextStyle(
              color: isSelected ? Colors.white : PoiPalette.navy,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: isSelected ? Colors.white : PoiPalette.muted,
          ),
        ],
      ),
      backgroundColor: isSelected ? PoiPalette.teal : Colors.white,
      side: BorderSide(color: isSelected ? PoiPalette.teal : PoiPalette.line),
      shape: const StadiumBorder(),
      onPressed: () => _openCityPicker(context),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Future<void> _openCityPicker(BuildContext context) async {
    _dismissKeyboard();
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
                              subtitle: Text(
                                '${formatViInt(option.poiCount)} địa điểm',
                              ),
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
    required this.scrollController,
    required this.isTraveler,
    required this.canAddToItinerary,
    required this.onToggleFavorite,
    required this.onReset,
    this.onAddToItinerary,
    this.onNotInterested,
    this.onOpenPreferences,
  });

  final PoiListState state;
  final PoiListCubit cubit;
  final ScrollController scrollController;
  final bool isTraveler;
  final bool canAddToItinerary;
  final ValueChanged<PoiSummary> onToggleFavorite;
  final ValueChanged<PoiSummary>? onAddToItinerary;
  final ValueChanged<PoiSummary>? onNotInterested;
  final VoidCallback? onOpenPreferences;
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
      if (state.feed == PoiFeed.favorites && !state.hasActiveFilters) {
        return _CenteredState(
          icon: Icons.favorite_border_rounded,
          title: 'Chưa có địa điểm yêu thích',
          message: 'Nhấn biểu tượng trái tim trên địa điểm để lưu lại xem sau.',
          actionLabel: 'Khám phá địa điểm',
          onAction: () => cubit.setFeed(PoiFeed.personalized),
        );
      }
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
          controller: scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                        ? 'Tìm thấy ${formatViInt(state.totalCount)} địa điểm tại ${state.query.city}'
                        : 'Tìm thấy ${formatViInt(state.totalCount)} địa điểm',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: PoiPalette.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (state.personalizedCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${formatViInt(state.personalizedCount)} địa điểm phù hợp được xếp trước.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: PoiPalette.muted),
                    ),
                  ],
                  if (isTraveler &&
                      state.feed == PoiFeed.personalized &&
                      !state.hasPreferences &&
                      onOpenPreferences != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Chọn sở thích để nhận gợi ý phù hợp hơn.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: PoiPalette.muted),
                          ),
                        ),
                        TextButton(
                          onPressed: onOpenPreferences,
                          style: TextButton.styleFrom(
                            foregroundColor: PoiPalette.teal,
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Chọn sở thích'),
                        ),
                      ],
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
              onNotInterested: onNotInterested == null
                  ? null
                  : () => onNotInterested!(poi),
              onTap: () => context.push(AppRoutes.poiDetail(poi.id)),
            );
          },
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
