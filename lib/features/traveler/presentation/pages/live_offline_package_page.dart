import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/offline_trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/live_offline_package_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/navigation_formatters.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/offline_confirmation_dialog.dart';
import 'package:trip_mate_mobile/features/traveler/resources/offline_ui_text.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

class LiveOfflinePackagePage extends StatelessWidget {
  const LiveOfflinePackagePage({
    required this.itineraryId,
    required this.repository,
    this.title,
    super.key,
  });
  final int itineraryId;
  final OfflineTripRepository repository;
  final String? title;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => LiveOfflinePackageCubit(
      repository,
      itineraryId: itineraryId,
      networkInfo: locateOptional<NetworkInfo>(),
    )..load(),
    child: _LiveOfflinePackageView(title: title, itineraryId: itineraryId),
  );
}

class _LiveOfflinePackageView extends StatelessWidget {
  const _LiveOfflinePackageView({required this.itineraryId, this.title});
  final int itineraryId;
  final String? title;

  static const _maxPackageBytes = 150000000.0;

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<LiveOfflinePackageCubit, LiveOfflinePackageState>(
    listenWhen: (previous, current) =>
        current.completionSequence > previous.completionSequence ||
        (current.isDownloading &&
            (current.progress?.phase == OfflineTransferPhase.itinerary ||
                current.progress?.phase == OfflineTransferPhase.maps) &&
            previous.progress?.phase == OfflineTransferPhase.preparing),
    listener: (context, state) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          state.isDownloading ? OfflineUiText.starting : OfflineUiText.success,
        ),
      ),
    ),
    builder: (context, state) {
      final c = context.tmColors;
      final palette = CoastalPalette.of(context);
      final cubit = context.read<LiveOfflinePackageCubit>();
      final manifest = state.manifest;
      final progress = state.progress;
      final busy = state.isDownloading || state.isLoading;
      final offlineReadOnly =
          context.watch<AuthSessionCubit?>()?.state.isOfflineReadOnly ?? false;
      final readable =
          manifest != null &&
          !manifest.locked &&
          manifest.mapResourcesAvailable;

      return PopScope(
        canPop: !state.isDownloading,
        onPopInvokedWithResult: (popped, _) async {
          if (popped ||
              !state.isDownloading ||
              state.isCancelling ||
              state.progress?.phase == OfflineTransferPhase.publishing) {
            return;
          }
          final confirmed = await confirmOfflineAction(
            context,
            title: 'Hủy tải và quay lại?',
            description: 'Dữ liệu hoàn tất trước đó vẫn được giữ trên máy.',
            action: OfflineUiText.cancel,
          );
          if (!confirmed || !context.mounted) return;
          await cubit.cancel();
          if (context.mounted && cubit.state.error == null) {
            Navigator.of(context).maybePop();
          }
        },
        child: Scaffold(
          backgroundColor: palette.canvas,
          appBar: const AppCoastalAppBar(title: OfflineUiText.accessTitle),
          body: state.isLoading && manifest == null
              ? Center(child: CircularProgressIndicator(color: c.brandTeal))
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeroCard(
                        context,
                        palette: palette,
                        c: c,
                        cubit: cubit,
                        state: state,
                        manifest: manifest,
                        progress: progress,
                        readable: readable,
                        busy: busy,
                        offlineReadOnly: offlineReadOnly,
                      ),
                      if (offlineReadOnly) ...[
                        const SizedBox(height: AppSpacing.md),
                        const AppAlert(
                          type: AppAlertType.info,
                          message:
                              'Đăng nhập lại để tải hoặc cập nhật. Các gói đã tải vẫn có thể đọc ngoại tuyến.',
                        ),
                      ],
                      if (state.error != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppAlert(
                          type: AppAlertType.error,
                          message: state.error!,
                        ),
                      ],
                      if (manifest == null && !state.isDownloading) ...[
                        const SizedBox(height: AppSpacing.md),
                        _buildFirstDownloadCard(
                          context,
                          palette: palette,
                          cubit: cubit,
                          busy: busy,
                          offlineReadOnly: offlineReadOnly,
                        ),
                      ],
                      if (manifest != null && !state.isDownloading) ...[
                        const SizedBox(height: AppSpacing.md),
                        _buildManagementCard(
                          context,
                          palette: palette,
                          cubit: cubit,
                          manifest: manifest,
                          busy: busy,
                          offlineReadOnly: offlineReadOnly,
                        ),
                      ],
                      if (state.error != null && !busy) ...[
                        const SizedBox(height: AppSpacing.xs),
                        TextButton(
                          onPressed: cubit.load,
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      );
    },
  );

  Widget _buildHeroCard(
    BuildContext context, {
    required CoastalPalette palette,
    required TripMateColors c,
    required LiveOfflinePackageCubit cubit,
    required LiveOfflinePackageState state,
    required OfflineTripManifest? manifest,
    required OfflineDownloadProgress? progress,
    required bool readable,
    required bool busy,
    required bool offlineReadOnly,
  }) {
    final visits = manifest == null
        ? const <String>[]
        : manifest.snapshot.itinerary.items
              .where((item) => item.itemKind == ItineraryItemKind.visit)
              .map((item) => item.poiName)
              .whereType<String>()
              .toList(growable: false);
    final rawTitle = manifest?.title ?? title ?? 'Lịch trình #$itineraryId';
    final displayTitle = friendlyTripTitle(rawTitle);
    final previewStops = visits.take(3).join(' – ');
    final usedFraction = manifest == null
        ? 0.0
        : (manifest.totalBytes / _maxPackageBytes).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top strip: icon + version/stops + status pill (never squeezes title).
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.softAccent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  manifest != null
                      ? Icons.offline_pin_outlined
                      : Icons.cloud_download_outlined,
                  color: palette.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  manifest != null
                      ? (visits.isNotEmpty
                            ? 'Phiên bản ${manifest.version} · ${visits.length} điểm đến'
                            : 'Phiên bản ${manifest.version}')
                      : OfflineUiText.sizeLimit,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: palette.secondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (state.isDownloading)
                const StatusBadge(label: 'Đang tải', type: StatusBadgeType.info)
              else if (manifest != null)
                StatusBadge(
                  label: manifest.locked
                      ? 'Đã khóa'
                      : !manifest.mapResourcesAvailable
                      ? 'Thiếu bản đồ'
                      : manifest.superseded
                      ? 'Có bản mới'
                      : 'Sẵn sàng',
                  type: manifest.locked || !manifest.mapResourcesAvailable
                      ? StatusBadgeType.error
                      : manifest.superseded
                      ? StatusBadgeType.warning
                      : StatusBadgeType.success,
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Full-width friendly title.
          Text(
            displayTitle,
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 18.5,
              fontWeight: FontWeight.w700,
              color: palette.ink,
              height: 1.25,
            ),
          ),
          if (previewStops.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              visits.length > 3 ? '$previewStops…' : previewStops,
              style: TextStyle(fontSize: 12.5, color: palette.secondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (manifest != null) ...[
            const SizedBox(height: 14),
            // Storage usage bar (wraps cleanly on small screens & large text).
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: palette.canvas,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        OfflineUiText.sizeLimit,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.ink,
                        ),
                      ),
                      Text(
                        '${OfflineUiText.bytes(manifest.totalBytes)} / 150 MB',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: palette.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: usedFraction,
                      backgroundColor: palette.border,
                      color: palette.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Compact 2-column metadata grid.
            _buildMetadataRow(palette, manifest),
            if (manifest.locked) ...[
              const SizedBox(height: 12),
              const AppAlert(
                type: AppAlertType.error,
                message: OfflineUiText.locked,
              ),
            ] else if (!manifest.mapResourcesAvailable) ...[
              const SizedBox(height: 12),
              const AppAlert(
                type: AppAlertType.error,
                message:
                    'Dữ liệu bản đồ bị thiếu hoặc hỏng. Hãy tải lại gói trước khi mở ngoại tuyến.',
              ),
            ] else if (manifest.superseded) ...[
              const SizedBox(height: 12),
              const AppAlert(
                type: AppAlertType.warning,
                message:
                    'Có phiên bản mới hơn. Bản cũ vẫn dùng bình thường trong khi tải bản cập nhật.',
              ),
            ],
          ],
          if (state.isDownloading) ...[
            const SizedBox(height: 14),
            _buildDownloadingBlock(
              context,
              palette: palette,
              c: c,
              cubit: cubit,
              state: state,
              progress: progress,
              hasExistingManifest: manifest != null,
            ),
          ] else if (readable) ...[
            const SizedBox(height: 14),
            // Primary actions ABOVE THE FOLD!
            if (manifest?.superseded == true) ...[
              FilledButton.icon(
                onPressed: busy || offlineReadOnly
                    ? null
                    : () => _confirmAndDownload(
                        context,
                        cubit: cubit,
                        isUpdate: true,
                      ),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  minimumSize: const Size.fromHeight(46),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Cập nhật phiên bản mới'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => context.push(
                  AppRoutes.offlineMap(itineraryId, guidance: true),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.softAccent,
                  foregroundColor: palette.primary,
                  minimumSize: const Size.fromHeight(44),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.navigation_rounded, size: 18),
                label: const Text('Dẫn đường ngoại tuyến'),
              ),
            ] else
              FilledButton.icon(
                onPressed: () => context.push(
                  AppRoutes.offlineMap(itineraryId, guidance: true),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  minimumSize: const Size.fromHeight(46),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.navigation_rounded, size: 18),
                label: const Text('Dẫn đường ngoại tuyến'),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () =>
                        context.push(AppRoutes.offlineItinerary(itineraryId)),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.softAccent,
                      foregroundColor: palette.primary,
                      minimumSize: const Size.fromHeight(40),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.list_alt_rounded, size: 16),
                    label: const Text(
                      OfflineUiText.open,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        context.push(AppRoutes.offlineMap(itineraryId)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.ink,
                      backgroundColor: palette.canvas,
                      side: BorderSide(color: palette.border),
                      minimumSize: const Size.fromHeight(40),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.map_outlined, size: 16),
                    label: const Text(
                      OfflineUiText.map,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetadataRow(
    CoastalPalette palette,
    OfflineTripManifest manifest,
  ) {
    final from = manifest.snapshot.itinerary.validFrom;
    final to = manifest.snapshot.itinerary.validTo;
    String shortTime(DateTime d) {
      final local = d.toUtc().add(const Duration(hours: 7));
      String two(int n) => n.toString().padLeft(2, '0');
      return '${two(local.hour)}:${two(local.minute)}';
    }

    final windowText = from != null && to != null
        ? '${shortTime(from)} – ${shortTime(to)}'
        : from != null
        ? OfflineUiText.date(from)
        : to != null
        ? OfflineUiText.date(to)
        : null;

    Widget tile(String label, String value) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: palette.secondary)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );

    if (windowText == null) {
      return tile('Đã tải lúc', OfflineUiText.date(manifest.downloadedAtUtc));
    }
    return Row(
      children: [
        Expanded(
          child: tile(
            'Đã tải lúc',
            OfflineUiText.date(manifest.downloadedAtUtc),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: tile('Khung giờ chuyến', windowText)),
      ],
    );
  }

  Widget _buildDownloadingBlock(
    BuildContext context, {
    required CoastalPalette palette,
    required TripMateColors c,
    required LiveOfflinePackageCubit cubit,
    required LiveOfflinePackageState state,
    required OfflineDownloadProgress? progress,
    required bool hasExistingManifest,
  }) {
    final pct = ((progress?.fraction ?? 0).clamp(0.0, 1.0) * 100).round();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.softAccent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _phase(progress?.phase),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.primary,
                  ),
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: palette.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 7,
              backgroundColor: palette.surface,
              color: palette.primary,
              value: progress?.fraction.clamp(0.0, 1.0).toDouble(),
              semanticsLabel: 'Tiến độ tải dữ liệu ngoại tuyến',
            ),
          ),
          const SizedBox(height: 8),
          _component(
            context,
            'Lịch trình & điểm đến',
            progress?.phase != null &&
                progress!.phase != OfflineTransferPhase.preparing,
          ),
          _component(
            context,
            'Bản đồ và tuyến đường',
            progress?.phase == OfflineTransferPhase.verifying ||
                progress?.phase == OfflineTransferPhase.publishing,
          ),
          if (progress != null && progress.completedBytes > 0) ...[
            const SizedBox(height: 4),
            Text(
              progress.estimatedBytes != null
                  ? 'Đã tải: ${OfflineUiText.bytes(progress.completedBytes)} / ${OfflineUiText.bytes(progress.estimatedBytes!)}'
                  : 'Đã tải: ${OfflineUiText.bytes(progress.completedBytes)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.brandTeal,
              ),
            ),
          ],
          if (hasExistingManifest) ...[
            const SizedBox(height: 4),
            Text(
              OfflineUiText.updateHint,
              style: TextStyle(fontSize: 11.5, color: palette.secondary),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed:
                state.isCancelling ||
                    progress?.phase == OfflineTransferPhase.publishing
                ? null
                : () async {
                    if (await confirmOfflineAction(
                          context,
                          title: 'Hủy tải dữ liệu?',
                          description:
                              'Gói đang tải sẽ bị hủy. Bản đã tải hoàn tất trước đó vẫn được giữ.',
                          action: OfflineUiText.cancel,
                        ) &&
                        context.mounted) {
                      await cubit.cancel();
                    }
                  },
            style: OutlinedButton.styleFrom(
              backgroundColor: palette.surface,
              foregroundColor: palette.ink,
              side: BorderSide(color: palette.border),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.close_rounded, size: 17),
            label: Text(
              state.isCancelling ? 'Đang hủy…' : OfflineUiText.cancel,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFirstDownloadCard(
    BuildContext context, {
    required CoastalPalette palette,
    required LiveOfflinePackageCubit cubit,
    required bool busy,
    required bool offlineReadOnly,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.download_for_offline_outlined,
                color: palette.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Tải gói ngoại tuyến',
                style: TextStyle(
                  fontFamily: AppTypography.displayFont,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Lưu lịch trình, thông tin điểm đến, tuyến đường rẽ từng chặng và bản đồ ngay trên máy. ${OfflineUiText.estimateUnknown}',
            style: TextStyle(
              fontSize: 13,
              color: palette.secondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: busy || offlineReadOnly
                ? null
                : () => _confirmAndDownload(
                    context,
                    cubit: cubit,
                    isUpdate: false,
                  ),
            style: FilledButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              minimumSize: const Size.fromHeight(46),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text(OfflineUiText.download),
          ),
        ],
      ),
    );
  }

  Widget _buildManagementCard(
    BuildContext context, {
    required CoastalPalette palette,
    required LiveOfflinePackageCubit cubit,
    required OfflineTripManifest manifest,
    required bool busy,
    required bool offlineReadOnly,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Text(
              'QUẢN LÝ DỮ LIỆU GÓI',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: palette.secondary,
              ),
            ),
          ),
          Divider(height: 1, color: palette.border),
          if (!manifest.locked) ...[
            _ManagementRow(
              icon: Icons.sync_rounded,
              iconColor: palette.primary,
              title: 'Kiểm tra phiên bản mới',
              subtitle: 'Cần kết nối mạng để kiểm tra',
              enabled: !busy && !offlineReadOnly,
              onTap: cubit.checkForUpdate,
            ),
            Divider(height: 1, color: palette.border),
            _ManagementRow(
              icon: Icons.download_outlined,
              iconColor: palette.primary,
              title: manifest.mapResourcesAvailable
                  ? OfflineUiText.update
                  : 'Tải lại gói bản đồ',
              subtitle: OfflineUiText.updateHint,
              enabled: !busy && !offlineReadOnly,
              onTap: () =>
                  _confirmAndDownload(context, cubit: cubit, isUpdate: true),
            ),
            Divider(height: 1, color: palette.border),
          ],
          _ManagementRow(
            icon: Icons.delete_outline_rounded,
            iconColor: palette.error,
            titleColor: palette.error,
            title: OfflineUiText.remove,
            subtitle:
                'Giải phóng ${OfflineUiText.bytes(manifest.totalBytes)} trên thiết bị',
            enabled: !busy,
            onTap: () async {
              if (await confirmOfflineAction(
                    context,
                    title: 'Xóa gói đã tải?',
                    description:
                        'Gói sẽ không còn dùng được khi mất mạng. Bạn có thể tải lại khi có kết nối.',
                    action: 'Xóa',
                  ) &&
                  context.mounted) {
                await cubit.remove();
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndDownload(
    BuildContext context, {
    required LiveOfflinePackageCubit cubit,
    required bool isUpdate,
  }) async {
    if (!await confirmOfflineAction(
      context,
      title: isUpdate
          ? 'Tải lại phiên bản mới nhất?'
          : 'Tải lịch trình để dùng ngoại tuyến?',
      description: isUpdate
          ? OfflineUiText.updateHint
          : 'Lưu lịch trình, điểm đến, tuyến đường và bản đồ trên điện thoại. Giới hạn mỗi gói là 150 MB.',
      action: isUpdate ? OfflineUiText.update : 'Tải xuống',
    )) {
      return;
    }
    if (context.mounted) {
      await cubit.download();
    }
  }

  static String _phase(OfflineTransferPhase? phase) => switch (phase) {
    OfflineTransferPhase.preparing ||
    null => 'Đang kiểm tra dung lượng và quyền truy cập…',
    OfflineTransferPhase.itinerary =>
      'Đang lưu lịch trình và thông tin điểm đến…',
    OfflineTransferPhase.maps => 'Đang tải bản đồ và tuyến đường…',
    OfflineTransferPhase.verifying => 'Đang xác minh dữ liệu đã tải…',
    OfflineTransferPhase.publishing => 'Đang lưu gói dữ liệu…',
  };

  static Widget _component(BuildContext context, String label, bool complete) {
    final c = context.tmColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            complete ? Icons.check_circle_rounded : Icons.more_horiz_rounded,
            size: 16,
            color: complete ? c.success : c.textMuted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '$label: ${complete ? 'đã tải' : 'đang chờ'}',
              style: TextStyle(
                fontSize: 12,
                color: complete ? c.textPrimary : c.textSecondary,
                fontWeight: complete ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManagementRow extends StatelessWidget {
  const _ManagementRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
    this.titleColor,
  });

  final IconData icon;
  final Color iconColor;
  final Color? titleColor;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: titleColor ?? palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: (titleColor ?? palette.secondary).withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
