import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_cubits.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_widgets.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';

export 'stay_detail_page.dart';

final class StayCatalogPage extends StatelessWidget {
  const StayCatalogPage({
    required this.repository,
    this.itineraryId,
    this.embedded = false,
    super.key,
  });

  final StayRepository repository;
  final int? itineraryId;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final catalog = BlocProvider(
      create: (_) => StayListCubit<StayFacility>(
        (query, beforeId) =>
            repository.catalog(query: query, beforeId: beforeId),
        idOf: (facility) => facility.poiId,
      )..refresh(),
      child: _StayCatalogView(itineraryId: itineraryId),
    );
    if (embedded) return catalog;
    return Scaffold(
      appBar: const AppCoastalAppBar(title: 'Lưu trú'),
      body: catalog,
    );
  }
}

final class _StayCatalogView extends StatefulWidget {
  const _StayCatalogView({required this.itineraryId});

  final int? itineraryId;

  @override
  State<_StayCatalogView> createState() => _StayCatalogViewState();
}

final class _StayCatalogViewState extends State<_StayCatalogView> {
  final _search = TextEditingController();
  String _activeQuery = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _applyQuery(String query) {
    _activeQuery = query.trim();
    FocusScope.of(context).unfocus();
    context.read<StayListCubit<StayFacility>>().refresh(query: _activeQuery);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StayListCubit<StayFacility>>();
    return BlocBuilder<
      StayListCubit<StayFacility>,
      StayListState<StayFacility>
    >(
      builder: (context, state) => SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () => cubit.refresh(query: _activeQuery),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              TextField(
                controller: _search,
                maxLength: 150,
                textInputAction: TextInputAction.search,
                onSubmitted: _applyQuery,
                decoration: InputDecoration(
                  labelText: 'Tìm nơi ở theo tên hoặc khu vực',
                  counterText: '',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: 'Tìm nơi ở',
                    onPressed: () => _applyQuery(_search.text),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push(
                    AppRoutes.stayRequests(itineraryId: widget.itineraryId),
                  ),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Yêu cầu lưu trú của tôi'),
                ),
              ),
              _ListFeedback(
                loading: state.loading,
                error: state.error,
                empty: state.items.isEmpty,
                emptyText: 'Không tìm thấy nơi lưu trú.',
                onRetry: cubit.retry,
              ),
              for (final facility in state.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _StayFacilityCard(
                    facility: facility,
                    onOpen: () => context.push(
                      AppRoutes.stayDetail(
                        facility.poiId,
                        itineraryId: widget.itineraryId,
                      ),
                    ),
                  ),
                ),
              if (state.hasMore)
                Center(
                  child: OutlinedButton(
                    onPressed: cubit.loadMore,
                    child: const Text('Tải thêm'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class StayRequestsPage extends StatelessWidget {
  const StayRequestsPage({
    required this.repository,
    this.inquiryId,
    this.itineraryId,
    super.key,
  });

  final StayRepository repository;
  final int? inquiryId;
  final int? itineraryId;

  @override
  Widget build(BuildContext context) {
    if (inquiryId case final id?) {
      return BlocProvider(
        key: ValueKey(id),
        create: (_) => StayLoadCubit(() => repository.inquiry(id))..load(),
        child: _StayInquiryView(
          repository: repository,
          itineraryId: itineraryId,
        ),
      );
    }
    return BlocProvider(
      key: ValueKey(itineraryId),
      create: (_) => StayListCubit<StayInquiry>(
        (_, beforeId) =>
            repository.inquiries(itineraryId: itineraryId, beforeId: beforeId),
        idOf: (inquiry) => inquiry.id,
      )..refresh(),
      child: _StayRequestsView(itineraryId: itineraryId),
    );
  }
}

final class _StayRequestsView extends StatelessWidget {
  const _StayRequestsView({this.itineraryId});

  final int? itineraryId;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StayListCubit<StayInquiry>>();
    return Scaffold(
      appBar: const AppCoastalAppBar(title: 'Yêu cầu lưu trú'),
      body: BlocBuilder<StayListCubit<StayInquiry>, StayListState<StayInquiry>>(
        builder: (context, state) => SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: cubit.refresh,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                _ListFeedback(
                  loading: state.loading,
                  error: state.error,
                  empty: state.items.isEmpty,
                  emptyText: 'Bạn chưa có yêu cầu lưu trú.',
                  onRetry: cubit.retry,
                ),
                for (final inquiry in state.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: StayInquiryCard(
                      inquiry: inquiry,
                      onTap: () async {
                        await context.push(
                          AppRoutes.stayInquiry(
                            inquiry.id,
                            itineraryId: itineraryId,
                          ),
                        );
                        if (context.mounted) await cubit.refresh();
                      },
                    ),
                  ),
                if (state.hasMore)
                  Center(
                    child: OutlinedButton(
                      onPressed: cubit.loadMore,
                      child: const Text('Tải thêm'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _StayInquiryView extends StatelessWidget {
  const _StayInquiryView({required this.repository, this.itineraryId});

  final StayRepository repository;
  final int? itineraryId;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StayLoadCubit<StayInquiry>>();
    return Scaffold(
      appBar: const AppCoastalAppBar(title: 'Chi tiết yêu cầu lưu trú'),
      body: BlocBuilder<StayLoadCubit<StayInquiry>, StayLoadState<StayInquiry>>(
        builder: (context, state) => SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (state.loading) const LinearProgressIndicator(),
                if (state.error case final error?)
                  StayRetry(message: error, onRetry: cubit.load),
                if (state.data case final inquiry?) ...[
                  StayInquiryCard(inquiry: inquiry, showDetails: true),
                  const SizedBox(height: AppSpacing.sm),
                  if (inquiry.offer case final offer?)
                    StayOfferCard(
                      offer: offer,
                      onAccept: () => repository.acceptOffer(offer.id),
                      onChanged: cubit.load,
                    )
                  else
                    const StayDirectContactNotice(),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton(
                    onPressed: () => context.push(
                      AppRoutes.stayDetail(
                        inquiry.poiId,
                        itineraryId: itineraryId ?? inquiry.itineraryId,
                      ),
                    ),
                    child: const Text('Xem cơ sở lưu trú'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class ItineraryStays extends StatelessWidget {
  const ItineraryStays({
    required this.repository,
    required this.itineraryId,
    super.key,
  });

  final StayRepository repository;
  final int itineraryId;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    key: ValueKey(itineraryId),
    providers: [
      BlocProvider(
        create: (_) =>
            StayLoadCubit(() => repository.suggestions(itineraryId))..load(),
      ),
      BlocProvider(
        create: (_) => StayListCubit<StayInquiry>(
          (_, beforeId) => repository.inquiries(
            itineraryId: itineraryId,
            beforeId: beforeId,
          ),
          idOf: (inquiry) => inquiry.id,
        )..refresh(),
      ),
    ],
    child: _ItineraryStaysView(itineraryId: itineraryId),
  );
}

final class _ItineraryStaysView extends StatelessWidget {
  const _ItineraryStaysView({required this.itineraryId});

  final int itineraryId;

  Future<void> _openAndRefresh(BuildContext context, String path) async {
    await context.push(path);
    if (context.mounted) {
      await context.read<StayListCubit<StayInquiry>>().refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = context.watch<StayListCubit<StayInquiry>>().state;
    final suggestions = context
        .watch<StayLoadCubit<List<StayFacility>>>()
        .state;
    final facilities = suggestions.data ?? const <StayFacility>[];

    return AppCard(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Lưu trú', style: Theme.of(context).textTheme.titleLarge),
            if (requests.loading || suggestions.loading) ...[
              const SizedBox(height: AppSpacing.xs),
              const LinearProgressIndicator(),
            ],
            if (requests.error case final error?)
              StayRetry(
                message: 'Yêu cầu lưu trú: $error',
                onRetry: context.read<StayListCubit<StayInquiry>>().retry,
              ),
            if (requests.items.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Yêu cầu của chuyến đi',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final inquiry in requests.items.take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(inquiry.facilityName),
                  subtitle: Text(switch (inquiry.status) {
                    StayInquiryStatus.sent => 'Đã gửi',
                    StayInquiryStatus.replied => 'Cơ sở đã phản hồi',
                    StayInquiryStatus.declined => 'Đã từ chối',
                  }),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openAndRefresh(
                    context,
                    AppRoutes.stayInquiry(inquiry.id, itineraryId: itineraryId),
                  ),
                ),
              if (requests.items.length > 3)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _openAndRefresh(
                      context,
                      AppRoutes.stayRequests(itineraryId: itineraryId),
                    ),
                    child: const Text('Xem tất cả yêu cầu của chuyến đi'),
                  ),
                ),
            ],
            if (suggestions.error case final error?)
              StayRetry(
                message: 'Gợi ý lưu trú: $error',
                onRetry: context.read<StayLoadCubit<List<StayFacility>>>().load,
              ),
            if (facilities.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Gợi ý lưu trú',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final facility in facilities)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bed_outlined),
                  title: Text(facility.name),
                  subtitle: Text(
                    facility.acceptingRequests
                        ? 'Đang nhận yêu cầu'
                        : 'Chưa mở nhận yêu cầu',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openAndRefresh(
                    context,
                    AppRoutes.stayDetail(
                      facility.poiId,
                      itineraryId: itineraryId,
                    ),
                  ),
                ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _openAndRefresh(
                  context,
                  AppRoutes.serviceCatalog(
                    tab: 'stays',
                    itineraryId: itineraryId,
                  ),
                ),
                icon: const Icon(Icons.search),
                label: const Text('Tìm nơi lưu trú'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _StayFacilityCard extends StatelessWidget {
  const _StayFacilityCard({required this.facility, required this.onOpen});

  final StayFacility facility;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.bed_outlined),
            title: Text(facility.name),
            subtitle: (facility.address?.trim().isNotEmpty ?? false)
                ? Text(facility.address!)
                : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpen,
          ),
          StayAvailabilityBadge(accepting: facility.acceptingRequests),
          const SizedBox(height: AppSpacing.xs),
          StayStartingPointButton(facility: facility),
        ],
      ),
    ),
  );
}

final class _ListFeedback extends StatelessWidget {
  const _ListFeedback({
    required this.loading,
    required this.error,
    required this.empty,
    required this.emptyText,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final bool empty;
  final String emptyText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) return const LinearProgressIndicator();
    if (error case final message?) {
      return StayRetry(message: message, onRetry: onRetry);
    }
    if (empty) {
      return AppEmptyState(icon: Icons.bed_outlined, title: emptyText);
    }
    return const SizedBox.shrink();
  }
}
