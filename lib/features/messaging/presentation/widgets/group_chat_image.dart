import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

const _prefix = 'tripmate:chat-image:';
final _idPattern = RegExp(
  r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$',
  caseSensitive: false,
);

List<String> chatImageIds(String content) {
  if (!content.startsWith(_prefix)) return [];
  final ids = content.substring(_prefix.length).split(',');
  return ids.length <= 5 && ids.every(_idPattern.hasMatch) ? ids : [];
}

String _path(ChatThread thread) {
  final kind = switch (thread.kind) {
    ChatKind.direct => 'direct-conversations',
    ChatKind.chatGroup => 'chat-groups',
    ChatKind.group => 'travel-groups',
  };
  return '/api/v1/$kind/${thread.id}/chat-images';
}

class ChatImageDraft extends StatefulWidget {
  const ChatImageDraft({
    required this.thread,
    required this.disabled,
    required this.send,
    required this.composer,
    super.key,
  });
  final ChatThread thread;
  final bool disabled;
  final Future<bool> Function(String) send;
  final Widget Function(
    VoidCallback? pickImage,
    int imageCount,
    VoidCallback? sendImages,
  )
  composer;

  @override
  State<ChatImageDraft> createState() => _ChatImageDraftState();
}

class _ChatImageDraftState extends State<ChatImageDraft> {
  final _images = <Uint8List>[];
  final _uploaded = <String>[];
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final files = await ImagePicker().pickMultiImage(limit: 5);
      if (!mounted || files.isEmpty) return;
      final images = await Future.wait(
        files.map((file) async {
          if (await file.length() > 2 * 1024 * 1024) return Uint8List(0);
          return file.readAsBytes();
        }),
      );
      if (!mounted) return;
      final total = [
        ..._images,
        ...images,
      ].fold(0, (size, bytes) => size + bytes.length);
      if (_images.length + images.length > 5 ||
          total > 6 * 1024 * 1024 ||
          images.any(
            (bytes) => bytes.isEmpty || bytes.length > 2 * 1024 * 1024,
          ) ||
          files.any(
            (file) => ![
              'jpg',
              'jpeg',
              'png',
              'webp',
            ].contains(file.name.split('.').last.toLowerCase()),
          )) {
        setState(
          () => _error =
              'Tối đa 5 ảnh JPEG, PNG hoặc WebP, mỗi ảnh 2 MB và tổng 6 MB.',
        );
        return;
      }
      setState(() => _images.addAll(images));
    } catch (_) {
      if (mounted) setState(() => _error = 'Không mở được ảnh.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_uploaded.length < _images.length) {
        final response = await serviceLocator<DioClient>().dio
            .post<Map<String, dynamic>>(
              '${_path(widget.thread)}/batch',
              data: {
                'images': _images
                    .skip(_uploaded.length)
                    .map(base64Encode)
                    .toList(),
              },
            );
        final ids = response.data?['imageIds'];
        if (ids is! List ||
            ids.length != _images.length - _uploaded.length ||
            ids.any((id) => id is! String || !_idPattern.hasMatch(id))) {
          throw const FormatException();
        }
        _uploaded.addAll(ids.cast<String>());
      }
      if (!mounted || !await widget.send(_prefix + _uploaded.join(','))) {
        throw StateError('Image message not sent');
      }
      if (mounted) {
        setState(() {
          _images.clear();
          _uploaded.clear();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không gửi được ảnh. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_images.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _images.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) => Stack(
                  alignment: Alignment.topRight,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _images[index],
                        width: 76,
                        height: 76,
                        fit: BoxFit.cover,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bỏ ảnh ${index + 1}',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                      ),
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _images.removeAt(index);
                              if (index < _uploaded.length) {
                                _uploaded.removeAt(index);
                              }
                            }),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              ),
            ),
          ),
        widget.composer(
          _busy || widget.disabled || _images.length >= 5 ? null : _pick,
          _images.length,
          _busy || widget.disabled || _images.isEmpty ? null : _send,
        ),
        if (_error case final error?) Text(error),
      ],
    ),
  );
}

class GroupChatImage extends StatefulWidget {
  const GroupChatImage({required this.thread, required this.id, super.key});
  final ChatThread thread;
  final String id;

  @override
  State<GroupChatImage> createState() => _GroupChatImageState();
}

class _GroupChatImageState extends State<GroupChatImage> {
  late final Future<Uint8List> _bytes = _load();

  Future<Uint8List> _load() async {
    final response = await serviceLocator<DioClient>().dio.get<List<int>>(
      '${_path(widget.thread)}/${widget.id}',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      if (bytes == null) {
        return Text(
          snapshot.hasError ? 'Không tải được ảnh.' : 'Đang tải ảnh…',
        );
      }
      return Semantics(
        button: true,
        label: 'Xem ảnh lớn',
        child: InkWell(
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (viewer) => Scaffold(
                appBar: AppBar(
                  leading: IconButton(
                    tooltip: 'Đóng ảnh',
                    onPressed: () => Navigator.pop(viewer),
                    icon: const Icon(Icons.close),
                  ),
                ),
                body: SizedBox.expand(
                  child: InteractiveViewer(
                    child: Center(
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              bytes,
              height: 150,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Text('Không hiển thị được ảnh.'),
            ),
          ),
        ),
      );
    },
  );
}
