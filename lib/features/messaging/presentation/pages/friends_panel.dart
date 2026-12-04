import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/friends_cubit.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';

enum _FriendsTab { friends, incoming, outgoing, discover }

class FriendsPanel extends StatefulWidget {
  const FriendsPanel({super.key, required this.onMessage});
  final Future<String?> Function(ChatUser user) onMessage;
  @override
  State<FriendsPanel> createState() => _FriendsPanelState();
}

class _FriendsPanelState extends State<FriendsPanel> {
  _FriendsTab _tab = _FriendsTab.friends;
  final _searchController = TextEditingController();
  bool _opening = false;
  String? _messageError;
  ChatUser? _messageRecipient;
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _message(ChatUser user) async {
    setState(() {
      _opening = true;
      _messageError = null;
      _messageRecipient = user;
    });
    final error = await widget.onMessage(user);
    if (!mounted) return;
    setState(() {
      _opening = false;
      _messageError = error;
    });
  }

  Future<void> _update(ChatUser user, FriendshipAction action) async {
    if (action == FriendshipAction.remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hủy kết bạn?'),
          content: Text(
            'Hủy kết bạn với ${user.displayName}? Lịch sử trò chuyện vẫn được giữ và bạn vẫn có thể nhắn tin.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Giữ bạn bè'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hủy kết bạn'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    await context.read<FriendsCubit>().update(user, action);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<FriendsCubit, FriendsState>(
    builder: (context, state) {
      final cubit = context.read<FriendsCubit>();
      final busy = _opening || state.busyUserId != null;
      final rows = state.friendships
          .where(
            (row) => switch (_tab) {
              _FriendsTab.friends => row.status == FriendshipStatus.accepted,
              _FriendsTab.incoming =>
                row.status == FriendshipStatus.pending &&
                    row.requestedByUserId != cubit.userId,
              _FriendsTab.outgoing =>
                row.status == FriendshipStatus.pending &&
                    row.requestedByUserId == cubit.userId,
              _FriendsTab.discover => false,
            },
          )
          .map(
            (r) => ChatUser(
              userId: r.userId,
              displayName: r.displayName,
              avatarUrl: r.avatarUrl,
            ),
          )
          .toList();
      final users = _tab == _FriendsTab.discover ? state.results : rows;
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Quay lại tin nhắn',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('Bạn bè'),
        ),
        body: state.needsSignIn
            ? ErrorView(
                message:
                    state.error ??
                    state.actionError ??
                    state.searchError ??
                    'Vui lòng đăng nhập lại.',
                retryLabel: 'Đăng nhập lại',
                onRetry: () => context.go(AppRoutes.login),
              )
            : SafeArea(
                top: false,
                child: RefreshIndicator(
                  onRefresh: cubit.load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            for (final tab in _FriendsTab.values)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(switch (tab) {
                                    _FriendsTab.friends => 'Bạn bè',
                                    _FriendsTab.incoming => 'Lời mời nhận',
                                    _FriendsTab.outgoing => 'Đã gửi',
                                    _FriendsTab.discover => 'Tìm bạn',
                                  }),
                                  selected: _tab == tab,
                                  onSelected: (_) => setState(() => _tab = tab),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_tab == _FriendsTab.discover)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('friend_search'),
                                  controller: _searchController,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.phone_outlined),
                                    hintText: 'Nhập số điện thoại…',
                                    border: OutlineInputBorder(),
                                  ),
                                  onSubmitted: (_) =>
                                      cubit.search(_searchController.text),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: state.searching
                                    ? null
                                    : () =>
                                          cubit.search(_searchController.text),
                                child: const Text('Tìm'),
                              ),
                            ],
                          ),
                        ),
                      if (state.error != null || state.actionError != null)
                        MaterialBanner(
                          content: Text(state.error ?? state.actionError!),
                          actions: [
                            TextButton(
                              onPressed: busy ? null : cubit.load,
                              child: const Text('Tải lại danh sách'),
                            ),
                          ],
                        ),
                      if (_messageError != null)
                        MaterialBanner(
                          content: Text(_messageError!),
                          actions: [
                            TextButton(
                              onPressed: busy || _messageRecipient == null
                                  ? null
                                  : () => _message(_messageRecipient!),
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      if (_tab == _FriendsTab.discover &&
                          state.searchError != null)
                        MaterialBanner(
                          content: Text(state.searchError!),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  cubit.search(_searchController.text),
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      if (busy ||
                          state.loading ||
                          (_tab == _FriendsTab.discover && state.searching))
                        const LinearProgressIndicator(),
                      if (users.isEmpty &&
                          !state.loading &&
                          !state.searching &&
                          state.error == null &&
                          state.searchError == null)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(switch (_tab) {
                            _FriendsTab.friends =>
                              'Chưa có bạn bè. Chọn Tìm bạn để gửi lời mời.',
                            _FriendsTab.incoming => 'Chưa có lời mời kết bạn.',
                            _FriendsTab.outgoing => 'Chưa có lời mời đã gửi.',
                            _FriendsTab.discover =>
                              !RegExp(r'^\d{10,11}$').hasMatch(state.query)
                                  ? 'Nhập số điện thoại 10–11 chữ số để tìm bạn.'
                                  : 'Không tìm thấy người dùng với số điện thoại này.',
                          }, style: Theme.of(context).textTheme.bodyMedium),
                        ),
                      for (final user in users)
                        _FriendRow(
                          user: user,
                          friendship: cubit.friendshipFor(user.userId),
                          currentUserId: cubit.userId,
                          canUpdate: !busy && state.loaded && !state.loading,
                          canMessage: !busy,
                          onMessage: () => _message(user),
                          onAction: (action) => _update(user, action),
                        ),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({
    required this.user,
    required this.friendship,
    required this.currentUserId,
    required this.canUpdate,
    required this.canMessage,
    required this.onMessage,
    required this.onAction,
  });
  final ChatUser user;
  final Friendship? friendship;
  final int currentUserId;
  final bool canUpdate, canMessage;
  final VoidCallback onMessage;
  final ValueChanged<FriendshipAction> onAction;
  @override
  Widget build(BuildContext context) {
    final actions =
        friendship?.actionsFor(currentUserId) ??
        const [FriendshipAction.request];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  child: user.avatarUrl == null
                      ? const Icon(Icons.person_outline)
                      : ClipOval(
                          child: Image.network(
                            user.avatarUrl!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.person_outline),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (friendship != null)
                        Text(
                          friendship!.status == FriendshipStatus.accepted
                              ? 'Bạn bè'
                              : friendship!.requestedByUserId == currentUserId
                              ? 'Đã gửi lời mời'
                              : 'Muốn kết bạn với bạn',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton(
                  onPressed: canMessage ? onMessage : null,
                  child: const Text('Nhắn tin'),
                ),
                for (final action in actions)
                  TextButton(
                    key: Key('friend_${action.name}_${user.userId}'),
                    onPressed: canUpdate ? () => onAction(action) : null,
                    child: Text(switch (action) {
                      FriendshipAction.request => 'Kết bạn',
                      FriendshipAction.accept => 'Chấp nhận',
                      FriendshipAction.decline => 'Từ chối',
                      FriendshipAction.cancel => 'Hủy lời mời',
                      FriendshipAction.remove => 'Hủy kết bạn',
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
