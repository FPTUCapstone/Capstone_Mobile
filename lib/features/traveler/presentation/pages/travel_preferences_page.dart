import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preferences.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/resources/interest_groups.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_button.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_page_scaffold.dart';

/// UC-09: loads real options and saved preferences from the Backend on
/// entry and saves the full five-field state.
class TravelPreferencesPage extends StatefulWidget {
  const TravelPreferencesPage({super.key});

  @override
  State<TravelPreferencesPage> createState() => _TravelPreferencesPageState();
}

class _TravelPreferencesPageState extends State<TravelPreferencesPage> {
  static const int _undoSeconds = 5;

  bool _allowDiscardPop = false;
  List<String>? _undoInterests;
  Timer? _undoTimer;
  final TextEditingController _interestSearchController =
      TextEditingController();
  String _interestSearchQuery = '';
  InterestGroupId? _activeInterestGroup;

  @override
  void dispose() {
    _undoTimer?.cancel();
    _interestSearchController.dispose();
    super.dispose();
  }

  void _clearUndo() {
    _undoTimer?.cancel();
    _undoTimer = null;
    if (_undoInterests != null) {
      setState(() => _undoInterests = null);
    }
  }

  void _handleClearInterests(
    TravelPreferencesCubit cubit,
    List<String> previousKeys,
  ) {
    if (previousKeys.isEmpty) return;
    _undoTimer?.cancel();
    cubit.clearInterests();
    setState(() => _undoInterests = List<String>.of(previousKeys));
    _undoTimer = Timer(const Duration(seconds: _undoSeconds), () {
      if (mounted) setState(() => _undoInterests = null);
    });
  }

  void _handleRestoreInterests(TravelPreferencesCubit cubit) {
    final keys = _undoInterests;
    if (keys == null || keys.isEmpty) return;
    _undoTimer?.cancel();
    _undoTimer = null;
    setState(() => _undoInterests = null);
    cubit.restoreInterests(keys);
  }

  Future<void> _confirmResetAll(
    BuildContext context,
    TravelPreferencesCubit cubit,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final c = context.tmColors;
        return AlertDialog(
          title: const Text('Đặt lại tất cả sở thích?'),
          content: const Text(
            'Tất cả lựa chọn hiện tại sẽ được xóa. Bấm “Lưu sở thích” để xác nhận.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text('Hủy', style: TextStyle(color: c.textSecondary)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Đặt lại'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      _clearUndo();
      cubit.resetAll();
    }
  }

  Future<void> _handleUnsavedLeave(
    BuildContext context,
    TravelPreferencesCubit cubit,
  ) async {
    final c = context.tmColors;
    final action = await showModalBottomSheet<_LeaveAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lưu thay đổi trước khi rời trang?',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Bạn có thay đổi sở thích chưa lưu.',
                style: Theme.of(
                  sheetContext,
                ).textTheme.bodySmall?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                label: 'Lưu & thoát',
                onPressed: () =>
                    Navigator.of(sheetContext).pop(_LeaveAction.saveAndLeave),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          Navigator.of(sheetContext).pop(_LeaveAction.stay),
                      child: const Text('Ở lại'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          Navigator.of(sheetContext).pop(_LeaveAction.discard),
                      child: const Text('Hủy thay đổi'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (!context.mounted) return;
    if (action == _LeaveAction.saveAndLeave) {
      final saved = await cubit.save();
      if (!context.mounted) return;
      if (saved) {
        setState(() => _allowDiscardPop = true);
        Navigator.of(context).pop();
      }
    } else if (action == _LeaveAction.discard) {
      setState(() => _allowDiscardPop = true);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return BlocBuilder<TravelPreferencesCubit, TravelPreferencesState>(
      builder: (context, state) {
        final cubit = context.read<TravelPreferencesCubit>();

        if (state.isLoading) {
          return AppPageScaffold(
            title: 'Sở thích du lịch',
            content: [
              _PreferenceSkeletonCard(c: c, tall: true),
              const SizedBox(height: AppSpacing.md),
              _PreferenceSkeletonCard(c: c),
              const SizedBox(height: AppSpacing.md),
              _PreferenceSkeletonCard(c: c),
            ],
          );
        }

        if (state.status == TravelPreferencesStatus.error &&
            state.options.preferredTransportModes.isEmpty) {
          return AppPageScaffold(
            title: 'Sở thích du lịch',
            content: [
              AppAlert(
                message: state.errorMessage ?? 'Đã có lỗi xảy ra.',
                type: AppAlertType.error,
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(label: 'Thử lại', onPressed: cubit.load),
            ],
          );
        }

        return PopScope(
          canPop: !state.isDirty || _allowDiscardPop,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && state.isDirty && !_allowDiscardPop) {
              _handleUnsavedLeave(context, cubit);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: AppPageScaffold(
              title: 'Sở thích du lịch',
              actions: [
                if (state.hasAnySelection)
                  TextButton(
                    onPressed: state.isSaving
                        ? null
                        : () => _confirmResetAll(context, cubit),
                    child: Text(
                      'Đặt lại',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
              content: [
                _PresetsCard(
                  options: state.options,
                  preferences: state.preferences,
                  isSaving: state.isSaving,
                  onApplyPreset: (preset) {
                    _clearUndo();
                    final matchedInterests = _resolvePresetInterests(
                      preset,
                      state.options.interests,
                    );
                    cubit.applyPreset(
                      interests: matchedInterests,
                      preferredTransportMode: preset.preferredTransportMode,
                      travelPace: preset.travelPace,
                      riskTolerance: preset.riskTolerance,
                      foodPreferences: preset.foodPreferences,
                    );
                  },
                ),
                _InterestsSection(
                  options: state.options.interests,
                  selectedKeys: state.preferences.interests,
                  isSaving: state.isSaving,
                  error: state.fieldErrors['interests']?.firstOrNull,
                  undoCount: _undoInterests?.length,
                  labelResolver: _label,
                  searchController: _interestSearchController,
                  searchQuery: _interestSearchQuery,
                  activeGroup: _activeInterestGroup,
                  onSearchChanged: (value) =>
                      setState(() => _interestSearchQuery = value),
                  onActiveGroupChanged: (group) =>
                      setState(() => _activeInterestGroup = group),
                  onToggleInterest: (key) {
                    _clearUndo();
                    cubit.toggleInterest(key);
                  },
                  onClearInterests: () =>
                      _handleClearInterests(cubit, state.preferences.interests),
                  onRestoreInterests: () => _handleRestoreInterests(cubit),
                ),
                _Section(
                  numberAndTitle: '2. Phương tiện ưu tiên',
                  ruleBadge: 'Chọn 1',
                  subtitle:
                      'Bỏ trống hoặc chạm lại nếu không ưu tiên phương tiện cố định',
                  error:
                      state.fieldErrors['preferredTransportMode']?.firstOrNull,
                  trailingAction:
                      state.preferences.preferredTransportMode != null
                      ? _ClearFieldButton(
                          enabled: !state.isSaving,
                          onPressed: () =>
                              cubit.setPreferredTransportMode(null),
                        )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: state.options.preferredTransportModes
                            .map((value) {
                              final selected =
                                  state.preferences.preferredTransportMode ==
                                  value;
                              return ChoiceChip(
                                label: Text(_label(value)),
                                selected: selected,
                                onSelected: state.isSaving
                                    ? null
                                    : (_) => cubit.setPreferredTransportMode(
                                        selected ? null : value,
                                      ),
                              );
                            })
                            .toList(growable: false),
                      ),
                      if (state.preferences.preferredTransportMode ==
                          'PublicTransit') ...[
                        const SizedBox(height: AppSpacing.xs),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: c.canvas,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: c.borderSubtle),
                          ),
                          child: Text(
                            'Dùng cho gợi ý Tour; tạo lịch trình hiện ưu tiên Đi bộ, Xe máy và Ô tô / Taxi.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: 11.5,
                                ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                _Section(
                  numberAndTitle: '3. Nhịp độ du lịch',
                  ruleBadge: 'Chọn 1',
                  subtitle: 'Điều chỉnh mật độ điểm đến mỗi ngày',
                  error: state.fieldErrors['travelPace']?.firstOrNull,
                  trailingAction: state.preferences.travelPace != null
                      ? _ClearFieldButton(
                          enabled: !state.isSaving,
                          onPressed: () => cubit.setTravelPace(null),
                        )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SegmentedSelector(
                        options: state.options.travelPaces,
                        selectedValue: state.preferences.travelPace,
                        enabled: !state.isSaving,
                        labelResolver: _label,
                        onSelected: (value) => cubit.setTravelPace(
                          state.preferences.travelPace == value ? null : value,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _DynamicDescriptionBox(
                        isHighlighted: state.preferences.travelPace != null,
                        text: _paceDescription(state.preferences.travelPace),
                      ),
                    ],
                  ),
                ),
                _Section(
                  numberAndTitle: '4. Chế độ ăn uống',
                  ruleBadge: 'Chọn nhiều',
                  subtitle:
                      'Dùng để ưu tiên quán phù hợp, không ẩn điểm tham quan khác. Chọn “Không kiêng cữ” sẽ tự bỏ các mục kiêng.',
                  error: state.fieldErrors['foodPreferences']?.firstOrNull,
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: state.options.foodPreferences
                        .map(
                          (value) => FilterChip(
                            label: Text(_label(value)),
                            selected: state.preferences.foodPreferences
                                .contains(value),
                            onSelected: state.isSaving
                                ? null
                                : (_) => cubit.toggleFoodPreference(value),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
                _Section(
                  numberAndTitle: '5. Mức độ chấp nhận rủi ro',
                  ruleBadge: 'Chọn 1',
                  subtitle:
                      'Mức sẵn sàng thử trải nghiệm mới; cảnh báo an toàn luôn được ưu tiên',
                  error: state.fieldErrors['riskTolerance']?.firstOrNull,
                  trailingAction: state.preferences.riskTolerance != null
                      ? _ClearFieldButton(
                          enabled: !state.isSaving,
                          onPressed: () => cubit.setRiskTolerance(null),
                        )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SegmentedSelector(
                        options: state.options.riskTolerances,
                        selectedValue: state.preferences.riskTolerance,
                        enabled: !state.isSaving,
                        labelResolver: _label,
                        onSelected: (value) => cubit.setRiskTolerance(
                          state.preferences.riskTolerance == value
                              ? null
                              : value,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _DynamicDescriptionBox(
                        isHighlighted: state.preferences.riskTolerance != null,
                        text: _riskDescription(state.preferences.riskTolerance),
                      ),
                    ],
                  ),
                ),
              ],
              bottomBar: _PinnedSaveBar(
                state: state,
                summaryText: _buildSummary(state.preferences),
                onSave: cubit.save,
                onOpenTours: () => GoRouter.maybeOf(
                  context,
                )?.push(AppRoutes.tourRecommendations),
                onOpenItinerary: () =>
                    GoRouter.maybeOf(context)?.push(AppRoutes.createItinerary),
              ),
            ),
          ),
        );
      },
    );
  }

  static List<String> _resolvePresetInterests(
    _PreferencePreset preset,
    List<InterestOption> options,
  ) {
    final candidates = preset.interestCandidates.map(foldVietnamese).toSet();
    final matched = <String>[];
    for (final option in options) {
      if (matched.length >= TravelPreferencesCubit.maxInterests) break;
      final label = option.label ?? _label(option.key);
      if (candidates.contains(foldVietnamese(option.key)) ||
          candidates.contains(foldVietnamese(label))) {
        matched.add(option.key);
      }
    }
    return matched;
  }

  static String _buildSummary(TravelPreferences p) {
    final parts = <String>[];
    if (p.interests.isNotEmpty) parts.add('${p.interests.length} sở thích');
    if (p.preferredTransportMode != null) {
      parts.add(_label(p.preferredTransportMode!));
    }
    if (p.travelPace != null) parts.add(_label(p.travelPace!));
    if (p.riskTolerance != null) {
      parts.add('Rủi ro ${_label(p.riskTolerance!).toLowerCase()}');
    }
    return parts.isEmpty ? 'Chưa chọn ưu tiên nào' : parts.join(' · ');
  }

  static String _paceDescription(String? key) {
    switch (key?.toLowerCase()) {
      case 'relaxed':
        return 'Thư thả: Ít điểm dừng mỗi ngày, nhiều thời gian nghỉ ngơi và tận hưởng.';
      case 'moderate':
        return 'Vừa phải: Cân bằng hợp lý giữa tham quan điểm nổi bật và nghỉ ngơi.';
      case 'fast':
        return 'Nhanh: Tối đa số điểm trải nghiệm trong ngày cho người thích khám phá nhiều.';
      default:
        return 'Chưa chọn — TripMate sẽ tự cân đối mật độ điểm dừng phù hợp theo lịch trình.';
    }
  }

  static String _riskDescription(String? key) {
    switch (key?.toLowerCase()) {
      case 'low':
        return 'Thấp: Ưu tiên điểm đến quen thuộc, di chuyển dễ dàng và an toàn.';
      case 'medium':
        return 'Trung bình: Sẵn sàng thử hoạt động mới có kiểm soát, phù hợp đa số lịch trình.';
      case 'high':
        return 'Cao: Ưu tiên trải nghiệm khám phá, trekking hoặc hoạt động mạo hiểm.';
      default:
        return 'Chưa chọn — hệ thống ưu tiên lộ trình cân bằng và an toàn mặc định.';
    }
  }

  static const _optionLabels = <String, String>{
    'walking': 'Đi bộ',
    'motorbike': 'Xe máy',
    'car': 'Ô tô / Taxi',
    'publictransit': 'Phương tiện công cộng',
    'bicycle': 'Xe đạp',
    'taxi': 'Taxi',
    'bus': 'Xe buýt',
    'relaxed': 'Thư thả',
    'moderate': 'Vừa phải',
    'balanced': 'Cân bằng',
    'fast': 'Nhanh',
    'active': 'Năng động',
    'intense': 'Dày đặc',
    'slow': 'Chậm rãi',
    'low': 'Thấp',
    'medium': 'Trung bình',
    'high': 'Cao',
    'conservative': 'An toàn',
    'adventurous': 'Mạo hiểm',
    'norestriction': 'Không kiêng cữ',
    'vegetarian': 'Ăn chay',
    'vegan': 'Thuần chay',
    'halal': 'Halal',
    'noseafood': 'Không hải sản',
    'seafood': 'Hải sản',
    'localcuisine': 'Ẩm thực địa phương',
    'streetfood': 'Ẩm thực đường phố',
    'glutenfree': 'Không gluten',
    'dairyfree': 'Không sữa',
    'nutfree': 'Không hạt',
    'finedining': 'Ẩm thực cao cấp',
    'spicy': 'Đồ cay',
    'nopork': 'Không thịt heo',
    'nobeef': 'Không thịt bò',
    'pescatarian': 'Ăn chay có hải sản',
    'kosher': 'Kosher',
    'beach': 'Biển',
    'heritage': 'Di sản',
    'culture': 'Văn hóa',
    'history': 'Lịch sử',
    'nature': 'Thiên nhiên',
    'food': 'Ẩm thực',
    'cuisine': 'Ẩm thực',
    'culinary': 'Ẩm thực',
    'adventure': 'Mạo hiểm',
    'shopping': 'Mua sắm',
    'nightlife': 'Về đêm',
    'spiritual': 'Tâm linh',
    'architecture': 'Kiến trúc',
    'art': 'Nghệ thuật',
    'photography': 'Chụp ảnh',
    'wellness': 'Chăm sóc sức khỏe',
    'entertainment': 'Giải trí',
    'family': 'Gia đình',
    'localexperience': 'Trải nghiệm địa phương',
    'mountain': 'Núi non',
    'island': 'Đảo',
    'temple': 'Chùa & Đền',
    'museum': 'Bảo tàng',
    'park': 'Công viên',
    'landmark': 'Địa danh nổi bật',
    'market': 'Chợ địa phương',
    'cafe': 'Cà phê',
    'sightseeing': 'Tham quan',
    'relaxation': 'Nghỉ dưỡng',
    'watersports': 'Thể thao dưới nước',
    'hiking': 'Leo núi',
    'ecotourism': 'Du lịch sinh thái',
  };

  static String _label(String value) {
    final normalized = value.replaceAll(RegExp(r'[\s_-]+'), '').toLowerCase();
    final mapped = _optionLabels[normalized];
    if (mapped != null) return mapped;
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      if (i > 0 && char == char.toUpperCase() && char != char.toLowerCase()) {
        buffer.write(' ');
      }
      buffer.write(i == 0 ? char.toUpperCase() : char);
    }
    return buffer.toString();
  }
}

enum _LeaveAction { saveAndLeave, stay, discard }

class _PreferencePreset {
  const _PreferencePreset({
    required this.id,
    required this.label,
    required this.interestCandidates,
    required this.preferredTransportMode,
    required this.travelPace,
    required this.riskTolerance,
    this.foodPreferences = const [],
  });

  final String id;
  final String label;
  final List<String> interestCandidates;
  final String? preferredTransportMode;
  final String? travelPace;
  final String? riskTolerance;
  final List<String> foodPreferences;
}

const _presets = <_PreferencePreset>[
  _PreferencePreset(
    id: 'chill',
    label: 'Nghỉ dưỡng & Ẩm thực',
    interestCandidates: [
      'beach',
      'biển',
      'relaxation',
      'thư giãn',
      'nghỉ dưỡng',
      'culinary',
      'ẩm thực',
    ],
    preferredTransportMode: 'Car',
    travelPace: 'Relaxed',
    riskTolerance: 'Low',
    foodPreferences: ['NoRestriction'],
  ),
  _PreferencePreset(
    id: 'culture',
    label: 'Văn hóa & Di sản',
    interestCandidates: [
      'heritage',
      'di sản',
      'culture',
      'văn hóa',
      'history',
      'lịch sử',
      'museum',
      'bảo tàng',
    ],
    preferredTransportMode: 'Walking',
    travelPace: 'Moderate',
    riskTolerance: 'Low',
  ),
  _PreferencePreset(
    id: 'active',
    label: 'Khám phá năng động',
    interestCandidates: [
      'nature',
      'thiên nhiên',
      'adventure',
      'phiêu lưu',
      'mạo hiểm',
      'photography',
      'chụp ảnh',
      'ngắm cảnh',
    ],
    preferredTransportMode: 'Motorbike',
    travelPace: 'Fast',
    riskTolerance: 'Medium',
  ),
];

class _PresetsCard extends StatelessWidget {
  const _PresetsCard({
    required this.options,
    required this.preferences,
    required this.isSaving,
    required this.onApplyPreset,
  });

  final TravelPreferenceOptions options;
  final TravelPreferences preferences;
  final bool isSaving;
  final ValueChanged<_PreferencePreset> onApplyPreset;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Chọn nhanh theo gu',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '1 chạm để gợi ý',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _presets
                    .map((preset) {
                      final active =
                          preferences.preferredTransportMode ==
                              preset.preferredTransportMode &&
                          preferences.travelPace == preset.travelPace &&
                          preferences.riskTolerance == preset.riskTolerance &&
                          preferences.interests.isNotEmpty;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(preset.label),
                          selected: active,
                          onSelected: isSaving
                              ? null
                              : (_) => onApplyPreset(preset),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InterestsSection extends StatefulWidget {
  const _InterestsSection({
    required this.options,
    required this.selectedKeys,
    required this.isSaving,
    required this.labelResolver,
    required this.searchController,
    required this.searchQuery,
    required this.activeGroup,
    required this.onSearchChanged,
    required this.onActiveGroupChanged,
    required this.onToggleInterest,
    required this.onClearInterests,
    required this.onRestoreInterests,
    this.undoCount,
    this.error,
  });

  final List<InterestOption> options;
  final List<String> selectedKeys;
  final bool isSaving;
  final String Function(String) labelResolver;
  final TextEditingController searchController;
  final String searchQuery;
  final InterestGroupId? activeGroup;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<InterestGroupId?> onActiveGroupChanged;
  final ValueChanged<String> onToggleInterest;
  final VoidCallback onClearInterests;
  final VoidCallback onRestoreInterests;
  final int? undoCount;
  final String? error;

  @override
  State<_InterestsSection> createState() => _InterestsSectionState();
}

class _InterestsSectionState extends State<_InterestsSection>
    with AutomaticKeepAliveClientMixin<_InterestsSection> {
  static const int _groupedPickerThreshold = 12;

  @override
  bool get wantKeepAlive => true;

  String _displayLabel(InterestOption option) =>
      option.label ?? widget.labelResolver(option.key);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.tmColors;
    final theme = Theme.of(context);
    final selectedSet = widget.selectedKeys.toSet();
    final selectedCount = widget.selectedKeys.length;
    const maxInterests = TravelPreferencesCubit.maxInterests;
    final atLimit = selectedCount >= maxInterests;
    final useGrouped = widget.options.length > _groupedPickerThreshold;

    final labelByKey = <String, String>{
      for (final option in widget.options) option.key: _displayLabel(option),
    };

    final groups = useGrouped
        ? groupInterestOptions(widget.options, _displayLabel)
        : const <InterestGroupSection>[];

    final trimmedQuery = widget.searchQuery.trim();
    final activeGroup = widget.activeGroup;
    final visibleGroups = groups
        .where((g) => activeGroup == null || g.id == activeGroup)
        .map(
          (g) => InterestGroupSection(
            meta: g.meta,
            items: trimmedQuery.isEmpty
                ? g.items
                : g.items
                      .where(
                        (item) => matchesInterestQuery(
                          item.option,
                          item.label,
                          trimmedQuery,
                        ),
                      )
                      .toList(growable: false),
          ),
        )
        .where((g) => g.items.isNotEmpty)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Text(
                        '1. Sở thích trải nghiệm',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const _RuleBadge(label: 'Tối đa 10'),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: atLimit
                        ? c.warningContainer
                        : selectedCount > 0
                        ? c.tealSoftContainer
                        : c.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$selectedCount / $maxInterests',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: atLimit
                          ? c.warning
                          : selectedCount > 0
                          ? c.brandTeal
                          : c.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 5,
                value: (selectedCount / maxInterests).clamp(0.0, 1.0),
                backgroundColor: c.borderSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(
                  atLimit ? c.warning : c.brandTeal,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              selectedCount == 0
                  ? 'Chọn ít nhất 1 chủ đề để nhận Tour gợi ý phù hợp dành riêng cho bạn.'
                  : atLimit
                  ? 'Đã chọn đủ 10/10 sở thích — chạm vào mục đã chọn để bỏ bớt.'
                  : 'Sẵn sàng gợi ý Tour & lịch trình. Đã chọn: $selectedCount / $maxInterests',
              style: theme.textTheme.bodySmall?.copyWith(
                color: selectedCount == 0
                    ? c.brandTeal
                    : atLimit
                    ? c.warning
                    : c.textSecondary,
                fontWeight: (selectedCount == 0 || atLimit)
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
            if (widget.error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                widget.error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (widget.undoCount != null && widget.undoCount! > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: c.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.borderSubtle),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Đã bỏ chọn ${widget.undoCount} sở thích.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onRestoreInterests,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Hoàn tác',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: c.brandTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.selectedKeys.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: c.tealSoftContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.brandTeal.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Đang chọn ($selectedCount)',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: c.brandTeal,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: widget.isSaving
                              ? null
                              : widget.onClearInterests,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Bỏ chọn hết',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: c.brandTeal,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: widget.selectedKeys
                            .map((key) {
                              final label =
                                  labelByKey[key] ?? widget.labelResolver(key);
                              return Padding(
                                padding: const EdgeInsets.only(
                                  right: AppSpacing.xs,
                                ),
                                child: InputChip(
                                  label: Text(
                                    label,
                                    style: TextStyle(
                                      color: c.textOnBrand,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  backgroundColor: c.brandTeal,
                                  deleteIconColor: c.textOnBrand,
                                  deleteButtonTooltipMessage: 'Bỏ chọn $label',
                                  side: BorderSide.none,
                                  onDeleted: widget.isSaving
                                      ? null
                                      : () => widget.onToggleInterest(key),
                                ),
                              );
                            })
                            .toList(growable: false),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            if (widget.options.isEmpty)
              Text(
                'Hiện chưa có chủ đề sở thích nào khả dụng.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.textSecondary,
                ),
              )
            else if (useGrouped) ...[
              TextField(
                controller: widget.searchController,
                onChanged: widget.onSearchChanged,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Tìm nhanh sở thích... (vd: Biển, Ẩm thực)',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: widget.searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Xóa từ khóa tìm kiếm',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            widget.searchController.clear();
                            widget.onSearchChanged('');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.borderSubtle),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: ChoiceChip(
                        label: Text('Tất cả (${widget.options.length})'),
                        selected: activeGroup == null,
                        onSelected: (_) => widget.onActiveGroupChanged(null),
                      ),
                    ),
                    ...groups.map((group) {
                      final inGroupSelected = group.items
                          .where(
                            (item) => selectedSet.contains(item.option.key),
                          )
                          .length;
                      final title = inGroupSelected > 0
                          ? '${group.label} · $inGroupSelected'
                          : group.label;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(title),
                          selected: activeGroup == group.id,
                          onSelected: (_) =>
                              widget.onActiveGroupChanged(group.id),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (visibleGroups.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: c.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Không tìm thấy sở thích phù hợp.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextButton(
                        onPressed: () {
                          widget.searchController.clear();
                          widget.onSearchChanged('');
                          widget.onActiveGroupChanged(null);
                        },
                        child: const Text('Xóa từ khóa'),
                      ),
                    ],
                  ),
                )
              else
                ...List<Widget>.generate(visibleGroups.length, (index) {
                  final group = visibleGroups[index];
                  final inGroupSelected = group.items
                      .where((item) => selectedSet.contains(item.option.key))
                      .length;
                  return Padding(
                    padding: EdgeInsets.only(
                      top: index > 0 ? AppSpacing.sm : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (index > 0) ...[
                          Divider(height: 1, color: c.borderSubtle),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                group.label.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: c.textSecondary,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                            Text(
                              inGroupSelected > 0
                                  ? 'Đã chọn $inGroupSelected / ${group.items.length}'
                                  : '${group.items.length} chủ đề',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: c.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: group.items
                              .map(
                                (item) => _buildChip(
                                  item.option.key,
                                  item.label,
                                  selectedSet.contains(item.option.key),
                                  atLimit,
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ],
                    ),
                  );
                }),
            ] else
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: widget.options
                    .map(
                      (option) => _buildChip(
                        option.key,
                        _displayLabel(option),
                        selectedSet.contains(option.key),
                        atLimit,
                      ),
                    )
                    .toList(growable: false),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String key, String label, bool selected, bool atLimit) {
    final dimmed = !selected && atLimit;
    return Opacity(
      opacity: dimmed ? 0.4 : 1.0,
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: widget.isSaving
            ? null
            : (_) => widget.onToggleInterest(key),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.numberAndTitle,
    required this.ruleBadge,
    required this.child,
    this.subtitle,
    this.trailingAction,
    this.error,
  });

  final String numberAndTitle;
  final String ruleBadge;
  final String? subtitle;
  final Widget? trailingAction;
  final Widget child;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            numberAndTitle,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          _RuleBadge(label: ruleBadge),
                        ],
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ?trailingAction,
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            child,
            if (error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                error!,
                style: theme.textTheme.bodySmall?.copyWith(color: c.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RuleBadge extends StatelessWidget {
  const _RuleBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: c.textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ClearFieldButton extends StatelessWidget {
  const _ClearFieldButton({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return TextButton(
      onPressed: enabled ? onPressed : null,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        'Bỏ chọn',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: c.brandTeal,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SegmentedSelector extends StatelessWidget {
  const _SegmentedSelector({
    required this.options,
    required this.selectedValue,
    required this.enabled,
    required this.labelResolver,
    required this.onSelected,
  });

  final List<String> options;
  final String? selectedValue;
  final bool enabled;
  final String Function(String) labelResolver;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    if (options.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Row(
        children: options
            .map((value) {
              final selected = selectedValue == value;
              return Expanded(
                child: Material(
                  color: selected ? c.brandTeal : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: enabled ? () => onSelected(value) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 4,
                      ),
                      child: Text(
                        labelResolver(value),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: selected ? c.textOnBrand : c.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}

class _DynamicDescriptionBox extends StatelessWidget {
  const _DynamicDescriptionBox({
    required this.isHighlighted,
    required this.text,
  });

  final bool isHighlighted;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isHighlighted ? c.tealSoftContainer : c.canvas,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: isHighlighted ? c.brandTeal : c.textSecondary,
          fontSize: 11.5,
        ),
      ),
    );
  }
}

class _PinnedSaveBar extends StatelessWidget {
  const _PinnedSaveBar({
    required this.state,
    required this.summaryText,
    required this.onSave,
    required this.onOpenTours,
    required this.onOpenItinerary,
  });

  final TravelPreferencesState state;
  final String summaryText;
  final Future<bool> Function() onSave;
  final VoidCallback onOpenTours;
  final VoidCallback onOpenItinerary;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final theme = Theme.of(context);
    final buttonLabel = state.isDirty
        ? 'Lưu sở thích'
        : state.hasAnySelection
        ? 'Đã lưu'
        : 'Chưa có thay đổi';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.errorMessage != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: c.errorContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.error.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    state.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.error,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: state.isSaving ? null : onSave,
                  style: TextButton.styleFrom(
                    backgroundColor: c.error,
                    foregroundColor: c.textOnBrand,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Thử lại',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ] else if (state.status == TravelPreferencesStatus.success &&
            !state.isDirty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: c.tealSoftContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Đã lưu sở thích!',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.brandTeal,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: onOpenTours,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Xem tour →',
                        style: TextStyle(
                          color: c.brandTeal,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onOpenItinerary,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Lịch trình AI →',
                        style: TextStyle(
                          color: c.brandTeal,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                summaryText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ),
            if (state.isDirty)
              Text(
                'Chưa lưu',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: c.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton(
          label: buttonLabel,
          isLoading: state.isSaving,
          onPressed: (state.isSaving || !state.isDirty) ? null : onSave,
        ),
      ],
    );
  }
}

class _PreferenceSkeletonCard extends StatelessWidget {
  const _PreferenceSkeletonCard({required this.c, this.tall = false});

  final TripMateColors c;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    Widget bar({double? width, double height = 14}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.shimmerBase,
        borderRadius: BorderRadius.circular(8),
      ),
    );

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(width: 140),
          const SizedBox(height: 10),
          bar(height: 8),
          if (tall) ...[
            const SizedBox(height: 12),
            bar(height: 36),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                bar(width: 72, height: 30),
                bar(width: 88, height: 30),
                bar(width: 96, height: 30),
                bar(width: 78, height: 30),
              ],
            ),
          ] else ...[
            const SizedBox(height: 10),
            bar(height: 38),
          ],
        ],
      ),
    );
  }
}
