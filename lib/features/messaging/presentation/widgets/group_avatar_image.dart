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
