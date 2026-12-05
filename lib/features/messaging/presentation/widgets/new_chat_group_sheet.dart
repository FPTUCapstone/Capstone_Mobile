import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';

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

  Future<void> _create() async {
    _debounce?.cancel();
    final cubit = context.read<MessengerCubit>();
    cubit.cancelContactSearch();
    setState(() => _creating = true);
    try {
      final thread = await cubit.createChatGroup(_name.text, _selected.keys);
      if (!mounted || thread == null) return;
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
