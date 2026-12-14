import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';

const _maxAvatarBytes = 2 * 1024 * 1024;
const _allowedExts = {'jpg', 'jpeg', 'png', 'webp'};

/// Picks a single JPEG/PNG/WEBP image up to 2 MB and returns raw bytes + Base64.
Future<({Uint8List bytes, String base64})?> pickGroupAvatarImage() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1024,
    imageQuality: 85,
  );
  if (file == null) return null;
  final ext = file.name.split('.').last.toLowerCase();
  if (!_allowedExts.contains(ext)) {
    throw const FormatException('Chỉ hỗ trợ ảnh JPG, PNG hoặc WEBP.');
  }
  final length = await file.length();
  if (length <= 0 || length > _maxAvatarBytes) {
    throw const FormatException('Ảnh đại diện nhóm không được vượt quá 2 MB.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty || bytes.length > _maxAvatarBytes) {
    throw const FormatException('Ảnh đại diện nhóm không được vượt quá 2 MB.');
  }
  return (bytes: bytes, base64: base64Encode(bytes));
}

Future<String?> uploadGroupAvatarBase64({
  required ChatKind kind,
  required int groupId,
  required String base64,
  DioClient? dioClient,
}) async {
  final client = dioClient ?? locateOptional<DioClient>();
  if (client == null || kind == ChatKind.direct) return null;
  final segment = kind == ChatKind.group ? 'travel-groups' : 'chat-groups';
  try {
    final response = await client.dio.put<Map<String, dynamic>>(
      '/api/v1/$segment/$groupId/avatar',
      data: {'base64': base64},
    );
    final url = response.data?['avatarUrl'] as String?;
    return url?.trim().isNotEmpty == true ? url!.trim() : null;
  } catch (error) {
    throw ErrorMapper.toFailure(error);
  }
}

Future<void> removeGroupAvatar({
  required ChatKind kind,
  required int groupId,
  DioClient? dioClient,
}) async {
  final client = dioClient ?? locateOptional<DioClient>();
  if (client == null || kind == ChatKind.direct) return;
  final segment = kind == ChatKind.group ? 'travel-groups' : 'chat-groups';
  try {
    await client.dio.delete<void>('/api/v1/$segment/$groupId/avatar');
  } catch (error) {
    throw ErrorMapper.toFailure(error);
  }
}

/// Renders a circular avatar from either an external URL or an authenticated
/// `/api/v1/...` group avatar endpoint via [DioClient], with cached bytes.
final class GroupAvatarCircle extends StatefulWidget {
  const GroupAvatarCircle({
    super.key,
    required this.avatarUrl,
    this.radius = 24,
    this.isDirect = false,
    this.backgroundColor = AppColors.primarySoft,
    this.iconColor = AppColors.primary,
  });

  final String? avatarUrl;
  final double radius;
  final bool isDirect;
  final Color backgroundColor;
  final Color iconColor;

  static final Map<String, Uint8List> _cache = <String, Uint8List>{};

  static void seedCache(String url, Uint8List bytes) {
    if (_cache.length >= 64) {
      _cache.remove(_cache.keys.first);
    }
    _cache[url] = bytes;
  }

  @override
  State<GroupAvatarCircle> createState() => _GroupAvatarCircleState();
}

final class _GroupAvatarCircleState extends State<GroupAvatarCircle> {
  Future<Uint8List?>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _syncFuture();
  }

  @override
  void didUpdateWidget(covariant GroupAvatarCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarUrl != widget.avatarUrl) {
      _syncFuture();
    }
  }

  void _syncFuture() {
    final url = widget.avatarUrl?.trim();
    if (url == null || url.isEmpty || !url.startsWith('/api/v1/')) {
      _bytesFuture = null;
      return;
    }
    final cached = GroupAvatarCircle._cache[url];
    if (cached != null) {
      _bytesFuture = Future.value(cached);
      return;
    }
    final client = locateOptional<DioClient>();
    if (client == null) {
      _bytesFuture = null;
      return;
    }
    _bytesFuture = client.dio
        .get<List<int>>(url, options: Options(responseType: ResponseType.bytes))
        .then<Uint8List?>((res) {
          final data = res.data;
          if (data == null || data.isEmpty) return null;
          final bytes = Uint8List.fromList(data);
          GroupAvatarCircle.seedCache(url, bytes);
          return bytes;
        })
        .catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.avatarUrl?.trim();
    final fallback = Icon(
      widget.isDirect ? Icons.person_outline : Icons.groups_outlined,
      color: widget.iconColor,
      size: widget.radius * 0.95,
    );

    if (url == null || url.isEmpty) {
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: widget.backgroundColor,
        child: fallback,
      );
    }

    if (url.startsWith('/api/v1/')) {
      final cached = GroupAvatarCircle._cache[url];
      if (cached != null) {
        return CircleAvatar(
          radius: widget.radius,
          backgroundColor: widget.backgroundColor,
          backgroundImage: MemoryImage(cached),
          onBackgroundImageError: (_, _) {},
        );
      }
      return FutureBuilder<Uint8List?>(
        future: _bytesFuture,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          return CircleAvatar(
            radius: widget.radius,
            backgroundColor: widget.backgroundColor,
            backgroundImage: bytes != null ? MemoryImage(bytes) : null,
            onBackgroundImageError: bytes != null ? (_, _) {} : null,
            child: bytes == null ? fallback : null,
          );
        },
      );
    }

    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: widget.backgroundColor,
      backgroundImage: NetworkImage(url),
      onBackgroundImageError: (_, _) {},
    );
  }
}

enum GroupAvatarSheetAction { pick, remove }

/// Tappable circular group avatar displaying a subtle camera badge when [onTap]
/// is provided so users can update or remove the avatar after creation.
final class EditableGroupAvatar extends StatelessWidget {
  const EditableGroupAvatar({
    super.key,
    required this.avatarUrl,
    this.radius = 24,
    this.isDirect = false,
    this.backgroundColor = AppColors.primarySoft,
    this.iconColor = AppColors.primary,
    this.onTap,
    this.semanticLabel = 'Đổi ảnh đại diện nhóm',
  });

  final String? avatarUrl;
  final double radius;
  final bool isDirect;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback? onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final avatar = GroupAvatarCircle(
      avatarUrl: avatarUrl,
      radius: radius,
      isDirect: isDirect,
      backgroundColor: backgroundColor,
      iconColor: iconColor,
    );
    if (onTap == null) return avatar;

    final badgeSize = (radius * 0.85).clamp(18.0, 24.0);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.primary, width: 1.4),
                  ),
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: badgeSize * 0.56,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a Coastal modal sheet showing the current group avatar with options
/// to choose a new photo or remove the current photo.
Future<GroupAvatarSheetAction?> showGroupAvatarActionSheet(
  BuildContext context, {
  required String? avatarUrl,
  bool isDirect = false,
}) {
  final hasAvatar = avatarUrl != null && avatarUrl.trim().isNotEmpty;
  final theme = Theme.of(context);
  return showModalBottomSheet<GroupAvatarSheetAction>(
    context: context,
    useSafeArea: true,
    backgroundColor: AppColors.cardBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD0D7D3),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Ảnh đại diện nhóm',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ảnh sẽ tự động cập nhật ở nhóm du lịch và phòng chat.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.line, width: 1.5),
              ),
              child: GroupAvatarCircle(
                avatarUrl: avatarUrl,
                radius: 38,
                isDirect: isDirect,
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('group_avatar_sheet_pick_button'),
            onPressed: () =>
                Navigator.of(sheetContext).pop(GroupAvatarSheetAction.pick),
            icon: const Icon(Icons.photo_camera_outlined, size: 18),
            label: const Text('Chọn ảnh mới từ thư viện'),
          ),
          if (hasAvatar) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('group_avatar_sheet_remove_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: Color(0xFFF2C6CE)),
              ),
              onPressed: () =>
                  Navigator.of(sheetContext).pop(GroupAvatarSheetAction.remove),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Xóa ảnh nhóm hiện tại'),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(sheetContext).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    ),
  );
}

/// Runs the shared avatar action sheet -> pick/upload or remove flow and returns
/// the resulting `({String? avatarUrl, String feedback})` or `null` if cancelled.
Future<({String? avatarUrl, String feedback})?> updateGroupAvatarViaSheet(
  BuildContext context, {
  required ChatKind kind,
  required int groupId,
  required String? currentAvatarUrl,
  DioClient? dioClient,
  VoidCallback? onBusyStart,
}) async {
  final action = await showGroupAvatarActionSheet(
    context,
    avatarUrl: currentAvatarUrl,
  );
  if (action == null) return null;

  if (action == GroupAvatarSheetAction.remove) {
    onBusyStart?.call();
    await removeGroupAvatar(kind: kind, groupId: groupId, dioClient: dioClient);
    return (avatarUrl: null, feedback: 'Đã xóa ảnh đại diện nhóm.');
  }

  final picked = await pickGroupAvatarImage();
  if (picked == null) return null;
  onBusyStart?.call();
  final url = await uploadGroupAvatarBase64(
    kind: kind,
    groupId: groupId,
    base64: picked.base64,
    dioClient: dioClient,
  );
  if (url != null) {
    GroupAvatarCircle.seedCache(url, picked.bytes);
  }
  return (
    avatarUrl: url ?? currentAvatarUrl,
    feedback: 'Đã cập nhật ảnh đại diện nhóm.',
  );
}
