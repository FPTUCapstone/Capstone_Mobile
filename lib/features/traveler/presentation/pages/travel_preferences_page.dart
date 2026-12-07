import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/resources/interest_groups.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_button.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_page_scaffold.dart';

/// UC-09: loads real options and saved preferences from the Backend on
/// entry (triggered by the router when the Cubit is created) and saves the
/// full five-field state. Interests and food are multi-select; Preferred
/// Transport, Travel Pace, and Risk Tolerance are single-choice with an
/// explicit "No preference" option that clears the field to `null`
/// (spec §5/§7).
class TravelPreferencesPage extends StatelessWidget {
  const TravelPreferencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return BlocConsumer<TravelPreferencesCubit, TravelPreferencesState>(
      listener: (context, state) {
        if (state.status == TravelPreferencesStatus.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Đã lưu sở thích du lịch.')),
          );
        }
      },
      builder: (context, state) {
        final cubit = context.read<TravelPreferencesCubit>();

        if (state.isLoading) {
          return AppPageScaffold(
            title: 'Sở thích du lịch',
            content: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: Center(
                  child: CircularProgressIndicator(color: c.brandTeal),
                ),
              ),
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

        return AppPageScaffold(
          title: 'Sở thích du lịch',
          content: [
            const AppAlert(
              message:
                  'Sở thích là gợi ý ưu tiên. Hệ thống sẽ áp dụng khi có thể, tuy nhiên lịch trình thực tế có thể điều chỉnh linh hoạt.',
            ),
            const SizedBox(height: AppSpacing.md),
            _InterestsSection(
              options: state.options.interests,
              selectedKeys: state.preferences.interests,
              isSaving: state.isSaving,
              error: state.fieldErrors['interests']?.firstOrNull,
              labelResolver: _label,
              onToggleInterest: cubit.toggleInterest,
              onClearInterests: cubit.clearInterests,
            ),
            _Section(
              icon: Icons.directions_transit_outlined,
              title: 'Phương tiện ưu tiên',
              error: state.fieldErrors['preferredTransportMode']?.firstOrNull,
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Không ưu tiên'),
                    selected: state.preferences.preferredTransportMode == null,
                    onSelected: (_) => cubit.setPreferredTransportMode(null),
                  ),
                  ...state.options.preferredTransportModes.map(
                    (value) => ChoiceChip(
                      label: Text(_label(value)),
                      selected:
                          state.preferences.preferredTransportMode == value,
                      onSelected: (_) => cubit.setPreferredTransportMode(value),
                    ),
                  ),
                ],
              ),
            ),
            _Section(
              icon: Icons.speed_outlined,
              title: 'Nhịp độ du lịch',
              error: state.fieldErrors['travelPace']?.firstOrNull,
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Không ưu tiên'),
                    selected: state.preferences.travelPace == null,
                    onSelected: (_) => cubit.setTravelPace(null),
                  ),
                  ...state.options.travelPaces.map(
                    (value) => ChoiceChip(
                      label: Text(_label(value)),
                      selected: state.preferences.travelPace == value,
                      onSelected: (_) => cubit.setTravelPace(value),
                    ),
                  ),
                ],
              ),
            ),
            _Section(
              icon: Icons.restaurant_outlined,
              title: 'Ẩm thực ưu tiên',
              error: state.fieldErrors['foodPreferences']?.firstOrNull,
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: state.options.foodPreferences
                    .map(
                      (value) => FilterChip(
                        label: Text(_label(value)),
                        selected: state.preferences.foodPreferences.contains(
                          value,
                        ),
                        onSelected: (_) => cubit.toggleFoodPreference(value),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
            _Section(
              icon: Icons.shield_outlined,
              title: 'Mức độ chấp nhận rủi ro',
              error: state.fieldErrors['riskTolerance']?.firstOrNull,
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Không ưu tiên'),
                    selected: state.preferences.riskTolerance == null,
                    onSelected: (_) => cubit.setRiskTolerance(null),
                  ),
                  ...state.options.riskTolerances.map(
                    (value) => ChoiceChip(
                      label: Text(_label(value)),
                      selected: state.preferences.riskTolerance == value,
                      onSelected: (_) => cubit.setRiskTolerance(value),
                    ),
                  ),
                ],
              ),
            ),
            if (state.errorMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              AppAlert(message: state.errorMessage!, type: AppAlertType.error),
            ],
          ],
          footer: AppButton(
            label: 'Lưu sở thích',
            isLoading: state.isSaving,
            onPressed: state.isSaving ? null : cubit.save,
          ),
        );
      },
    );
  }

  static const _optionLabels = <String, String>{
    'walking': 'Đi bộ',
    'motorbike': 'Xe máy',
    'car': 'Ô tô',
    'publictransit': 'Phương tiện công cộng',
    'bicycle': 'Xe đạp',
    'taxi': 'Taxi',
    'bus': 'Xe buýt',
    'relaxed': 'Thư thái',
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
    'photography': 'Nhiếp ảnh',
    'wellness': 'Nghỉ dưỡng',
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
    'relaxation': 'Thư giãn',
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

class _InterestsSection extends StatefulWidget {
  const _InterestsSection({
    required this.options,
    required this.selectedKeys,
    required this.isSaving,
    required this.labelResolver,
    required this.onToggleInterest,
    required this.onClearInterests,
    this.error,
  });

  final List<InterestOption> options;
  final List<String> selectedKeys;
  final bool isSaving;
  final String Function(String) labelResolver;
  final ValueChanged<String> onToggleInterest;
  final VoidCallback onClearInterests;
  final String? error;

  @override
  State<_InterestsSection> createState() => _InterestsSectionState();
}

class _InterestsSectionState extends State<_InterestsSection> {
  static const int _groupedPickerThreshold = 12;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  InterestGroupId? _activeGroup;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _displayLabel(InterestOption option) =>
      option.label ?? widget.labelResolver(option.key);

  @override
  Widget build(BuildContext context) {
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

    final trimmedQuery = _searchQuery.trim();
    final visibleGroups = groups
        .where((g) => _activeGroup == null || g.id == _activeGroup)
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
                Icon(Icons.interests_outlined, size: 16, color: c.brandTeal),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'SỞ THÍCH TRẢI NGHIỆM',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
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
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Chọn tối đa $maxInterests chủ đề. Đã chọn: $selectedCount / $maxInterests',
              style: theme.textTheme.bodySmall?.copyWith(
                color: c.textSecondary,
              ),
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
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: widget.selectedKeys
                          .map((key) {
                            final label =
                                labelByKey[key] ?? widget.labelResolver(key);
                            return InputChip(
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
                            );
                          })
                          .toList(growable: false),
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
                controller: _searchController,
                onChanged: (value) => setState(() => _searchQuery = value),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Tìm nhanh sở thích... (vd: Biển, Ẩm thực)',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Xóa từ khóa tìm kiếm',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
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
                        selected: _activeGroup == null,
                        onSelected: (_) => setState(() => _activeGroup = null),
                      ),
                    ),
                    ...groups.map((group) {
                      final inGroupSelected = group.items
                          .where(
                            (item) => selectedSet.contains(item.option.key),
                          )
                          .length;
                      final title = inGroupSelected > 0
                          ? '${group.label} ($inGroupSelected)'
                          : group.label;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          avatar: Icon(group.icon, size: 16),
                          label: Text(title),
                          selected: _activeGroup == group.id,
                          onSelected: (_) =>
                              setState(() => _activeGroup = group.id),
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
                    border: Border.all(color: c.borderSubtle),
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
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _activeGroup = null;
                          });
                        },
                        child: const Text('Xóa từ khóa'),
                      ),
                    ],
                  ),
                )
              else
                ...visibleGroups.map((group) {
                  final inGroupSelected = group.items
                      .where((item) => selectedSet.contains(item.option.key))
                      .length;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: c.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(group.icon, size: 16, color: c.brandTeal),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  group.label,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: c.textPrimary,
                                    fontWeight: FontWeight.w700,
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
            if (widget.error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                widget.error!,
                style: theme.textTheme.bodySmall?.copyWith(color: c.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String key, String label, bool selected, bool atLimit) {
    final dimmed = !selected && atLimit;
    return Opacity(
      opacity: dimmed ? 0.6 : 1.0,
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
    required this.icon,
    required this.child,
    required this.title,
    this.error,
  });

  final IconData icon;
  final Widget child;
  final String title;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: c.brandTeal),
                const SizedBox(width: 6),
                Text(
                  title.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            child,
            if (error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                error!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: c.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
