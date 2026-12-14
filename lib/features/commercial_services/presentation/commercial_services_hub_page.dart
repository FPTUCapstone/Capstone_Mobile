import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';

/// Traveler catalog for the three commercial service categories.
final class CommercialServicesHubPage extends StatefulWidget {
  const CommercialServicesHubPage({
    this.initialTab = 1,
    this.itineraryId,
    required this.staysTabBuilder,
    super.key,
  });

  /// 0 = Lưu trú, 1 = Thuê xe, 2 = Nhà hàng.
  final int initialTab;
  final int? itineraryId;
  final WidgetBuilder staysTabBuilder;

  @override
  State<CommercialServicesHubPage> createState() =>
      _CommercialServicesHubPageState();
}

final class _CommercialServicesHubPageState
    extends State<CommercialServicesHubPage> {
  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab.clamp(0, 2),
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(
          backgroundColor: c.brandTeal,
          foregroundColor: Colors.white,
          titleTextStyle:
              (Theme.of(context).appBarTheme.titleTextStyle ??
                      const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ))
                  .copyWith(color: Colors.white),
          title: const Text('Dịch vụ du lịch'),
          actions: [
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Yêu cầu của tôi',
                onPressed: () {
                  final tab = DefaultTabController.of(context).index;
                  context.push(
                    tab == 0
                        ? AppRoutes.stayRequests(
                            itineraryId: widget.itineraryId,
                          )
                        : AppRoutes.serviceRequests(
                            itineraryId: widget.itineraryId,
                          ),
                  );
                },
                icon: const Icon(Icons.receipt_long_outlined),
              ),
            ),
          ],
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.hotel_outlined, size: 18), text: 'Lưu trú'),
              Tab(
                icon: Icon(Icons.two_wheeler_outlined, size: 18),
                text: 'Thuê xe',
              ),
              Tab(
                icon: Icon(Icons.restaurant_outlined, size: 18),
                text: 'Nhà hàng',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            Builder(builder: widget.staysTabBuilder),
            _CategoryCatalogTab(
              category: 'Vehicle',
              itineraryId: widget.itineraryId,
            ),
            _CategoryCatalogTab(
              category: 'Restaurant',
              itineraryId: widget.itineraryId,
            ),
          ],
        ),
      ),
    );
  }
}

final class _CategoryCatalogTab extends StatefulWidget {
  const _CategoryCatalogTab({required this.category, this.itineraryId});

  final String category;
  final int? itineraryId;

  @override
  State<_CategoryCatalogTab> createState() => _CategoryCatalogTabState();
}

final class _CategoryCatalogTabState extends State<_CategoryCatalogTab>
    with AutomaticKeepAliveClientMixin {
  final _searchController = TextEditingController();
  final _items = <int, CommercialServiceCatalogItem>{};
  String _query = '';
  int _revision = 0;
  int? _nextPage = 1;
  bool _loading = false;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadNextPage();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNextPage() async {
    final page = _nextPage;
    if (page == null || _loading) return;
    final revision = _revision;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await context.read<CommercialBookingCubit>().explore(
        category: widget.category,
        search: _query,
        page: page,
      );
      if (!mounted || revision != _revision) return;
      setState(() {
        _items.addEntries(result.items.map((item) => MapEntry(item.id, item)));
        _nextPage = page < result.totalPages ? page + 1 : null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _reload() {
    _revision++;
    _query = _searchController.text.trim();
    _items.clear();
    _nextPage = 1;
    _loading = false;
    return _loadNextPage();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.tmColors;
    final isVehicle = widget.category == 'Vehicle';
    final items = _items.values.toList(growable: false);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _reload(),
            decoration: InputDecoration(
              hintText: isVehicle
                  ? 'Tìm xe máy, ô tô, cửa hàng cho thuê…'
                  : 'Tìm nhà hàng, món ăn, đối tác…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: _reload,
                icon: const Icon(Icons.arrow_forward),
              ),
              filled: true,
              fillColor: c.surfaceCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.borderSubtle),
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: c.brandTeal,
            onRefresh: _reload,
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      if (_loading)
                        Center(
                          child: CircularProgressIndicator(color: c.brandTeal),
                        )
                      else if (_failed)
                        TextButton(
                          onPressed: _loadNextPage,
                          child: const Text(
                            'Không tải được danh sách · Thử lại',
                          ),
                        )
                      else
                        AppEmptyState(
                          icon: isVehicle
                              ? Icons.two_wheeler_outlined
                              : Icons.restaurant_outlined,
                          title: isVehicle
                              ? 'Chưa có phương tiện thuê phù hợp.'
                              : 'Chưa có nhà hàng mở đặt bàn phù hợp.',
                        ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: items.length + (_nextPage == null ? 0 : 1),
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      if (index == items.length) {
                        return Center(
                          child: TextButton(
                            onPressed: _loading ? null : _loadNextPage,
                            child: Text(
                              _loading
                                  ? 'Đang tải…'
                                  : _failed
                                  ? 'Không tải được trang tiếp theo · Thử lại'
                                  : 'Xem thêm dịch vụ',
                            ),
                          ),
                        );
                      }
                      final item = items[index];
                      final coverUrl = item.coverImageUrl?.trim();
                      final unitLabel = switch (item.priceUnit) {
                        'PerDay' => '/ngày',
                        'PerHour' => '/giờ',
                        'PerPerson' => '/người',
                        _ => '',
                      };
                      Widget buildCoverFallback() => Container(
                        color: c.tealSoftContainer,
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isVehicle
                                  ? Icons.two_wheeler_outlined
                                  : Icons.restaurant_outlined,
                              size: 32,
                              color: c.brandTeal,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.providerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: c.brandTeal,
                              ),
                            ),
                          ],
                        ),
                      );
                      return AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                height: 112,
                                width: double.infinity,
                                child: coverUrl != null && coverUrl.isNotEmpty
                                    ? Image.network(
                                        coverUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            buildCoverFallback(),
                                      )
                                    : buildCoverFallback(),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              item.providerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: c.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            if (item.fulfilmentLocationLabel != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                item.fulfilmentLocationLabel!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.sm),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: formatServiceVnd(item.priceAmount),
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: c.brandTeal,
                                    ),
                                  ),
                                  if (unitLabel.isNotEmpty)
                                    TextSpan(
                                      text: ' $unitLabel',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (isVehicle &&
                                item.refundableDepositAmount != null &&
                                item.refundableDepositAmount! > 0) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Cọc hoàn lại: ${formatServiceVnd(item.refundableDepositAmount!)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.textSecondary,
                                ),
                              ),
                            ] else if (!isVehicle) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Ước tính · Thanh toán tại nhà hàng',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => context.push(
                                      AppRoutes.commercialServiceDetail(
                                        item.id,
                                        itineraryId: widget.itineraryId,
                                      ),
                                    ),
                                    child: const Text('Chi tiết'),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: item.poiId == null
                                        ? null
                                        : () => context.push(
                                            AppRoutes.commercialBooking(
                                              item.poiId!,
                                              serviceId: item.id,
                                              itineraryId: widget.itineraryId,
                                            ),
                                          ),
                                    child: Text(
                                      isVehicle ? 'Thuê xe' : 'Đặt bàn',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
