import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_avatar_image.dart';

class NewChatGroupSheet extends StatefulWidget {
  const NewChatGroupSheet({super.key, required this.onCreated});
  final Future<void> Function(ChatThread) onCreated;

  @override
  State<NewChatGroupSheet> createState() => _NewChatGroupSheetState();
}

class _NewChatGroupSheetState extends State<NewChatGroupSheet> {
  final _name = TextEditingController();
  final _query = TextEditingController();
  final _selected = <int, ChatUser>{};
  Timer? _debounce;
  bool _creating = false;
  ({Uint8List bytes, String base64})? _avatar;
  String? _avatarError;

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _query.dispose();
    super.dispose();
  }

  void _search(String query) {
    _debounce?.cancel();
    final cubit = context.read<MessengerCubit>();
    cubit.cancelContactSearch();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) unawaited(cubit.searchUsers(query));
    });
  }

  Future<void> _pickAvatar() async {
    try {
      final picked = await pickGroupAvatarImage();
      if (!mounted || picked == null) return;
      setState(() {
        _avatar = picked;
        _avatarError = null;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => _avatarError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _avatarError = 'Không thể chọn ảnh đại diện lúc này.');
      }
    }
  }

  Future<void> _create() async {
    _debounce?.cancel();
    final cubit = context.read<MessengerCubit>();
    cubit.cancelContactSearch();
    setState(() => _creating = true);
    try {
      final created = await cubit.createChatGroup(_name.text, _selected.keys);
      if (!mounted || created == null) return;
      var thread = created;
      final pickedAvatar = _avatar;
      if (pickedAvatar != null) {
        try {
          final uploadedUrl = await uploadGroupAvatarBase64(
            kind: ChatKind.chatGroup,
            groupId: thread.id,
            base64: pickedAvatar.base64,
          );
          if (uploadedUrl != null) {
            GroupAvatarCircle.seedCache(uploadedUrl, pickedAvatar.bytes);
            await cubit.updateThreadAvatar(thread.ref, uploadedUrl);
            thread = cubit.state.threads.firstWhere(
              (t) => t.ref == thread.ref,
              orElse: () => thread,
            );
          }
        } catch (error) {
          if (mounted) {
            final msg = error is Failure
                ? error.message
                : 'Đã tạo nhóm nhưng chưa tải lên được ảnh đại diện.';
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(msg)));
          }
        }
      }
      if (!mounted) return;
      await widget.onCreated(thread);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: BlocBuilder<MessengerCubit, MessengerState>(
        builder: (context, state) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tạo nhóm trò chuyện',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'Chọn 2–49 người khác. Nhóm trò chuyện không gắn với lịch trình.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppColors.primarySoft,
                  backgroundImage: _avatar != null
                      ? MemoryImage(_avatar!.bytes)
                      : null,
                  child: _avatar == null
                      ? const Icon(
                          Icons.groups_outlined,
                          color: AppColors.primary,
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('chat_group_pick_avatar_button'),
                        onPressed: _creating ? null : _pickAvatar,
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: Text(
                          _avatar == null ? 'Chọn ảnh nhóm' : 'Đổi ảnh nhóm',
                        ),
                      ),
                      if (_avatar != null)
                        TextButton(
                          onPressed: _creating
                              ? null
                              : () => setState(() => _avatar = null),
                          child: const Text('Bỏ ảnh'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (_avatarError != null) ...[
              const SizedBox(height: 4),
              Text(
                _avatarError!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('chat_group_name'),
              controller: _name,
              enabled: !_creating,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Tên nhóm',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final user in _selected.values)
                  InputChip(
                    label: Text(user.displayName),
                    onDeleted: _creating
                        ? null
                        : () => setState(() => _selected.remove(user.userId)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('chat_group_user_search'),
              controller: _query,
              enabled: !_creating,
              keyboardType: TextInputType.phone,
              onChanged: _search,
              decoration: const InputDecoration(
                labelText: 'Tìm theo số điện thoại (10–11 chữ số)',
                prefixIcon: Icon(Icons.phone_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            if (state.searching) const LinearProgressIndicator(),
            if (state.searchError != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  state.searchError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (!state.searching &&
                RegExp(r'^\d{10,11}$').hasMatch(_query.text.trim()) &&
                state.searchResults.isEmpty &&
                state.searchError == null)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Không tìm thấy người dùng với số điện thoại này.'),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final user in state.searchResults)
                    CheckboxListTile(
                      key: Key('chat_group_user_${user.userId}'),
                      title: Text(user.displayName),
                      value: _selected.containsKey(user.userId),
                      onChanged:
                          _creating ||
                              (!_selected.containsKey(user.userId) &&
                                  _selected.length >= 49)
                          ? null
                          : (checked) => setState(() {
                              if (checked == true) {
                                _selected[user.userId] = user;
                              } else {
                                _selected.remove(user.userId);
                              }
                            }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('create_chat_group_submit'),
              onPressed:
                  _creating || _name.text.trim().isEmpty || _selected.length < 2
                  ? null
                  : _create,
              child: Text(
                _creating
                    ? 'Đang tạo…'
                    : 'Tạo nhóm (${_selected.length + 1} thành viên)',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
