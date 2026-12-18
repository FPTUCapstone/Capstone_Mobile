import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_list_card.dart';

/// The traveler's hearted places (mirrors the web "Địa điểm yêu thích" page).
class FavoritePoisPage extends StatelessWidget {
  const FavoritePoisPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PoiPalette.background,
      appBar: AppBar(
        title: const Text('Địa điểm yêu thích'),
        backgroundColor: PoiPalette.background,
        foregroundColor: PoiPalette.navy,
      ),
      body: SafeArea(
        child: BlocConsumer<FavoritePoisCubit, FavoritePoisState>(
          listenWhen: (previous, current) =>
              current.actionMessage != null &&
              previous.actionMessage != current.actionMessage,
          listener: (context, state) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(state.actionMessage!)));
            context.read<FavoritePoisCubit>().dismissActionMessage();
          },
          builder: (context, state) => _Body(state: state),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state});

  final FavoritePoisState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FavoritePoisCubit>();
    if (state.status == FavoritePoisStatus.initial ||
        state.status == FavoritePoisStatus.loading) {
      return const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Đang tải danh sách địa điểm yêu thích',
        ),
      );
    }
    if (state.status == FavoritePoisStatus.failure) {
      return _CenteredState(
        icon: Icons.cloud_off_outlined,
        title: 'Chưa thể tải danh sách yêu thích',
        message: state.failure?.message ?? 'Vui lòng thử lại.',
        actionLabel: 'Thử lại',
        onAction: cubit.load,
      );
    }
    if (state.items.isEmpty) {
      return _CenteredState(
        icon: Icons.favorite_border,
        title: 'Chưa có địa điểm yêu thích',
        message: 'Bấm biểu tượng trái tim ở trang địa điểm để lưu lại đây.',
        actionLabel: 'Khám phá địa điểm',
        onAction: () => context.push(AppRoutes.explore),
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
        onRefresh: cubit.load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: state.items.length + 2,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${state.totalCount} địa điểm',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: PoiPalette.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => context.push(AppRoutes.createItinerary),
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('Lập lịch chuyến mới'),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Trong form lập lịch, mở tab "Yêu thích" để chọn các địa điểm đã lưu.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              );
            }
            if (index > state.items.length) {
              return state.isLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : const SizedBox.shrink();
            }
            final poi = state.items[index - 1];
            return _FavoriteItem(
              poi: poi,
              isRemoving: state.removingIds.contains(poi.id),
            );
          },
        ),
      ),
    );
  }
}

class _FavoriteItem extends StatelessWidget {
  const _FavoriteItem({required this.poi, required this.isRemoving});

  final PoiSummary poi;
  final bool isRemoving;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FavoritePoisCubit>();
    return PoiListCard(
      poi: poi,
      onTap: () async {
        await context.push(AppRoutes.poiDetail(poi.id));
        // The heart may have been turned off on the detail page.
        await cubit.load();
      },
      trailing: IconButton(
        key: Key('remove-favorite-${poi.id}'),
        tooltip: isRemoving ? 'Đang gỡ…' : 'Bỏ yêu thích',
        onPressed: isRemoving ? null : () => cubit.remove(poi.id),
        icon: isRemoving
            ? SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.red.shade700,
                ),
              )
            : Icon(Icons.favorite, size: 22, color: Colors.red.shade700),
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
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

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
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
