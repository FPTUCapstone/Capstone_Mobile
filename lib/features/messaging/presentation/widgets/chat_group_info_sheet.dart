import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/group_friend_invite_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/add_friends_to_group_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/friend_action_chip.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_avatar_image.dart';

/// Group info, friend-adding, and host management bottom sheet for independent chat groups.
final class ChatGroupInfoSheet extends StatefulWidget {
  const ChatGroupInfoSheet({
    super.key,
    required this.userId,
    this.onLeftGroup,
    this.friendshipRepository,
    this.inviteRepository,
  });

  final int userId;
  final VoidCallback? onLeftGroup;
  final FriendshipRepository? friendshipRepository;
  final GroupFriendInviteRepository? inviteRepository;

  @override
  State<ChatGroupInfoSheet> createState() => _ChatGroupInfoSheetState();
}

final class _ChatGroupInfoSheetState extends State<ChatGroupInfoSheet> {
  Map<int, Friendship> _friendships = const {};
  bool _friendBusy = false;
  bool _avatarBusy = false;

  FriendshipRepository? get _friendshipRepo =>
      widget.friendshipRepository ?? locateOptional<FriendshipRepository>();

  GroupFriendInviteRepository? get _inviteRepo =>
      widget.inviteRepository ?? locateOptional<GroupFriendInviteRepository>();

  int get userId => widget.userId;
  VoidCallback? get onLeftGroup => widget.onLeftGroup;

  @override
  void initState() {
    super.initState();
    _loadFriendships();
  }

  Future<void> _loadFriendships() async {
    final repo = _friendshipRepo;
    if (repo == null) return;
    try {
      final list = await repo.list();
      if (!mounted) return;
      setState(() {
        _friendships = {for (final f in list) f.userId: f};
      });
    } catch (_) {
      // Non-fatal: keep existing friendship map.
    }
  }

  Future<void> _handleFriendAction(
    int otherUserId,
    FriendshipAction action,
  ) async {
    final repo = _friendshipRepo;
    if (repo == null || _friendBusy) return;
    setState(() => _friendBusy = true);
    try {
      await repo.update(otherUserId, action);
      await _loadFriendships();
    } catch (e) {
      if (!mounted) return;
      final msg = e is Failure ? e.message : 'Không thể cập nhật kết bạn.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _friendBusy = false);
    }
  }

  Future<void> _openAddFriends(
    BuildContext context,
    MessengerCubit cubit,
    ChatThread thread,
    List<ChatMember> members,
  ) async {
    final friendRepo = _friendshipRepo;
    final inviteRepo = _inviteRepo;
    if (friendRepo == null || inviteRepo == null) return;
    final existing = {for (final m in members) m.userId, userId};
    final added = await showAddFriendsToGroupSheet(
      context: context,
      title: 'Thêm bạn bè vào nhóm chat',
      subtitle: thread.title,
      existingMemberUserIds: existing,
      friendshipRepository: friendRepo,
      onSubmit: (ids) => inviteRepo.addChatGroupMembers(
        groupId: thread.id,
        memberUserIds: ids,
      ),
    );
    if (added && mounted) {
      await cubit.reloadMembers();
      await cubit.refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã thêm bạn bè vào nhóm trò chuyện.')),
        );
      }
    }
  }

  Future<void> _changeGroupAvatar(
    BuildContext context,
    MessengerCubit cubit,
    ChatThread thread,
  ) async {
    if (_avatarBusy) return;
    try {
      final outcome = await updateGroupAvatarViaSheet(
        context,
        kind: ChatKind.chatGroup,
        groupId: thread.id,
        currentAvatarUrl: thread.avatarUrl,
        onBusyStart: () {
          if (mounted) setState(() => _avatarBusy = true);
        },
      );
      if (!mounted || outcome == null) return;
      await cubit.updateThreadAvatar(thread.ref, outcome.avatarUrl);
      await cubit.refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(outcome.feedback)));
      }
    } on FormatException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (context.mounted) {
        final msg = e is Failure
            ? e.message
            : 'Không thể cập nhật ảnh đại diện nhóm.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MessengerCubit, MessengerState>(
      builder: (context, state) {
        final cubit = context.read<MessengerCubit>();
        final thread = state.selected;
        if (thread == null || thread.kind != ChatKind.chatGroup) {
          return const SafeArea(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Cuộc trò chuyện không còn khả dụng.'),
            ),
          );
        }

        final isHost = state.members.isNotEmpty
            ? state.members.any((m) => m.userId == userId && m.isHost)
            : thread.hostUserId == userId;
        final isReadOnly = thread.isReadOnly;
        final canHostManage = isHost && !isReadOnly && !state.accessRevoked;
        final canLeave = !isReadOnly && !state.accessRevoked;
        final memberCount = state.members.isNotEmpty
            ? state.members.length
            : (thread.memberCount ?? 0);
        final theme = Theme.of(context);

        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EditableGroupAvatar(
                        key: const Key('chat_group_avatar_button'),
                        avatarUrl: thread.avatarUrl,
                        radius: 24,
                        onTap: _avatarBusy || isReadOnly || state.accessRevoked
                            ? null
                            : () => _changeGroupAvatar(context, cubit, thread),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              thread.title,
                              key: const Key('chat_group_info_title'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$memberCount thành viên · Nhóm trò chuyện',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (!isReadOnly && !state.accessRevoked)
                              TextButton.icon(
                                key: const Key('chat_group_edit_avatar_button'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: _avatarBusy
                                    ? null
                                    : () => _changeGroupAvatar(
                                        context,
                                        cubit,
                                        thread,
                                      ),
                                icon: const Icon(
                                  Icons.photo_camera_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  _avatarBusy
                                      ? 'Đang tải ảnh…'
                                      : 'Đổi ảnh nhóm',
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('chat_group_refresh_members_button'),
                        tooltip: 'Tải lại thành viên',
                        icon: const Icon(Icons.refresh),
                        onPressed: state.loadingMembers || state.managingGroup
                            ? null
                            : cubit.reloadMembers,
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                if (isReadOnly)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Container(
                      key: const Key('chat_group_readonly_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Nhóm đã giải tán / chỉ đọc',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (state.loadingMembers || state.managingGroup)
                  const LinearProgressIndicator(),
                if (state.groupActionError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Container(
                      key: const Key('chat_group_action_error'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        state.groupActionError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                if (state.membersError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            state.membersError!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: state.loadingMembers
                              ? null
                              : cubit.reloadMembers,
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  ),
                if (canHostManage || canLeave)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (canLeave &&
                            _friendshipRepo != null &&
                            _inviteRepo != null)
                          FilledButton.icon(
                            key: const Key('chat_group_add_friends_button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: state.managingGroup
                                ? null
                                : () => _openAddFriends(
                                    context,
                                    cubit,
                                    thread,
                                    state.members,
                                  ),
                            icon: const Icon(
                              Icons.person_add_alt_1_outlined,
                              size: 18,
                            ),
                            label: const Text('Thêm bạn bè'),
                          ),
                        if (canHostManage)
                          OutlinedButton.icon(
                            key: const Key('chat_group_rename_button'),
                            onPressed: state.managingGroup
                                ? null
                                : () => _openRenameDialog(
                                    context,
                                    cubit,
                                    thread.title,
                                  ),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Đổi tên nhóm'),
                          ),
                        if (canLeave)
                          OutlinedButton.icon(
                            key: const Key('chat_group_leave_button'),
                            onPressed: state.managingGroup
                                ? null
                                : () => _openLeaveDialog(
                                    context,
                                    cubit,
                                    thread,
                                    state.members,
                                    isHost: isHost,
                                  ),
                            icon: const Icon(Icons.logout, size: 18),
                            label: const Text('Rời nhóm'),
                          ),
                        if (canHostManage)
                          OutlinedButton.icon(
                            key: const Key('chat_group_dissolve_button'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: theme.colorScheme.error,
                              side: BorderSide(color: theme.colorScheme.error),
                            ),
                            onPressed: state.managingGroup
                                ? null
                                : () => _confirmDissolve(
                                    context,
                                    cubit,
                                    thread.title,
                                  ),
                            icon: const Icon(
                              Icons.delete_forever_outlined,
                              size: 18,
                            ),
                            label: const Text('Giải tán nhóm'),
                          ),
                      ],
                    ),
                  ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Text(
                    'Thành viên ($memberCount)',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: state.members.isEmpty && !state.loadingMembers
                      ? const Center(
                          child: Text('Không có dữ liệu thành viên.'),
                        )
                      : ListView.builder(
                          itemCount: state.members.length,
                          itemBuilder: (context, index) {
                            final member = state.members[index];
                            final isSelf = member.userId == userId;
                            final showKick =
                                canHostManage && !member.isHost && !isSelf;
                            return ListTile(
                              key: Key('chat_group_member_${member.userId}'),
                              leading: CircleAvatar(
                                backgroundColor: AppColors.primarySoft,
                                child: const Icon(Icons.person_outline),
                              ),
                              title: Text(
                                member.displayName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: member.isHost
                                  ? const Text('Trưởng nhóm')
                                  : isSelf
                                  ? const Text('Bạn')
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!isSelf && _friendshipRepo != null)
                                    FriendActionChip(
                                      otherUserId: member.userId,
                                      currentUserId: userId,
                                      friendship: _friendships[member.userId],
                                      busy: _friendBusy,
                                      onAction: _handleFriendAction,
                                    ),
                                  if (showKick) ...[
                                    const SizedBox(width: 4),
                                    TextButton(
                                      key: Key(
                                        'chat_group_kick_member_${member.userId}',
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            theme.colorScheme.error,
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: state.managingGroup
                                          ? null
                                          : () => _confirmKick(
                                              context,
                                              cubit,
                                              thread.title,
                                              member,
                                            ),
                                      child: const Text('Xóa'),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openRenameDialog(
    BuildContext context,
    MessengerCubit cubit,
    String currentTitle,
  ) async {
    cubit.clearGroupActionError();
    await showDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _RenameChatGroupDialog(initialName: currentTitle),
      ),
    );
  }

  Future<void> _confirmKick(
    BuildContext context,
    MessengerCubit cubit,
    String groupName,
    ChatMember member,
  ) async {
    cubit.clearGroupActionError();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          key: const Key('chat_group_kick_dialog'),
          icon: Icon(
            Icons.person_remove_outlined,
            color: theme.colorScheme.error,
          ),
          title: const Text('Xóa thành viên khỏi nhóm?'),
          content: SingleChildScrollView(
            child: Text(
              'Bạn có chắc chắn muốn xóa ${member.displayName} khỏi nhóm "$groupName"?',
            ),
          ),
          actions: [
            TextButton(
              key: const Key('chat_group_kick_cancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              key: const Key('chat_group_kick_confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Xóa thành viên'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await cubit.kickChatGroupMember(member.userId);
    }
  }

  Future<void> _confirmDissolve(
    BuildContext context,
    MessengerCubit cubit,
    String groupName,
  ) async {
    cubit.clearGroupActionError();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          key: const Key('chat_group_dissolve_dialog'),
          icon: Icon(
            Icons.warning_amber_rounded,
            color: theme.colorScheme.error,
          ),
          title: const Text('Giải tán nhóm trò chuyện?'),
          content: SingleChildScrollView(
            child: Text(
              'Bạn có chắc chắn muốn giải tán "$groupName"? '
              'Lịch sử tin nhắn và danh sách thành viên vẫn được giữ ở chế độ chỉ đọc, '
              'nhưng mọi hoạt động nhắn tin và quản lý nhóm sẽ bị khóa.',
            ),
          ),
          actions: [
            TextButton(
              key: const Key('chat_group_dissolve_cancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              key: const Key('chat_group_dissolve_confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Giải tán nhóm'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await cubit.dissolveChatGroup();
    }
  }

  Future<void> _openLeaveDialog(
    BuildContext context,
    MessengerCubit cubit,
    ChatThread thread,
    List<ChatMember> members, {
    required bool isHost,
  }) async {
    cubit.clearGroupActionError();
    final left = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _LeaveChatGroupDialog(
          groupName: thread.title,
          userId: userId,
          isHost: isHost,
          members: members,
        ),
      ),
    );
    if (left == true) {
      onLeftGroup?.call();
    }
  }
}

final class _RenameChatGroupDialog extends StatefulWidget {
  const _RenameChatGroupDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameChatGroupDialog> createState() => _RenameChatGroupDialogState();
}

final class _RenameChatGroupDialogState extends State<_RenameChatGroupDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _validationError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty || trimmed.length > 100) {
      setState(() {
        _validationError = 'Tên nhóm cần từ 1 đến 100 ký tự.';
      });
      return;
    }
    setState(() => _validationError = null);
    final ok = await context.read<MessengerCubit>().renameChatGroup(trimmed);
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MessengerCubit, MessengerState>(
      builder: (context, state) {
        final theme = Theme.of(context);
        final errorText = _validationError ?? state.groupActionError;
        return PopScope(
          canPop: !state.managingGroup,
          child: AlertDialog(
            key: const Key('chat_group_rename_dialog'),
            title: const Text('Đổi tên nhóm'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('chat_group_rename_input'),
                    controller: _controller,
                    enabled: !state.managingGroup,
                    maxLength: 100,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Tên nhóm mới',
                      border: const OutlineInputBorder(),
                      errorText: _validationError,
                    ),
                    onChanged: (_) {
                      if (_validationError != null) {
                        setState(() => _validationError = null);
                      }
                    },
                  ),
                  if (state.managingGroup) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                  if (errorText != null && _validationError == null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                key: const Key('chat_group_rename_cancel'),
                onPressed: state.managingGroup
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text('Hủy'),
              ),
              FilledButton(
                key: const Key('chat_group_rename_save'),
                onPressed: state.managingGroup ? null : _submit,
                child: const Text('Lưu'),
              ),
            ],
          ),
        );
      },
    );
  }
}

final class _LeaveChatGroupDialog extends StatefulWidget {
  const _LeaveChatGroupDialog({
    required this.groupName,
    required this.userId,
    required this.isHost,
    required this.members,
  });

  final String groupName;
  final int userId;
  final bool isHost;
  final List<ChatMember> members;

  @override
  State<_LeaveChatGroupDialog> createState() => _LeaveChatGroupDialogState();
}

final class _LeaveChatGroupDialogState extends State<_LeaveChatGroupDialog> {
  int? _selectedReplacementHostId;

  Future<void> _confirm() async {
    final cubit = context.read<MessengerCubit>();
    final ok = await cubit.leaveChatGroup(
      replacementHostUserId: widget.isHost ? _selectedReplacementHostId : null,
    );
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MessengerCubit, MessengerState>(
      builder: (context, state) {
        final theme = Theme.of(context);
        final currentMembers = state.members.isNotEmpty
            ? state.members
            : widget.members;
        final eligible = currentMembers
            .where(
              (m) => m.canReceiveHost && !m.isHost && m.userId != widget.userId,
            )
            .toList();
        if (_selectedReplacementHostId != null &&
            !eligible.any((m) => m.userId == _selectedReplacementHostId)) {
          _selectedReplacementHostId = null;
        }
        final canConfirm =
            !state.managingGroup &&
            (!widget.isHost || _selectedReplacementHostId != null);

        return PopScope(
          canPop: !state.managingGroup,
          child: AlertDialog(
            key: const Key('chat_group_leave_dialog'),
            icon: Icon(Icons.logout, color: theme.colorScheme.error),
            title: Text(
              widget.isHost
                  ? 'Chuyển quyền trưởng nhóm và rời nhóm'
                  : 'Rời nhóm trò chuyện?',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.isHost)
                      Text(
                        'Bạn có chắc chắn muốn rời khỏi nhóm "${widget.groupName}"?',
                      )
                    else if (eligible.isEmpty)
                      Text(
                        'Hiện không có thành viên hợp lệ để nhận quyền trưởng nhóm. '
                        'Vui lòng chọn thành viên khác khi có thành viên hoạt động hoặc giải tán nhóm.',
                        key: const Key('chat_group_no_eligible_host'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      )
                    else ...[
                      Text(
                        'Chọn một thành viên làm trưởng nhóm mới trước khi rời khỏi "${widget.groupName}":',
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: eligible.length,
                          itemBuilder: (context, index) {
                            final member = eligible[index];
                            final selected =
                                _selectedReplacementHostId == member.userId;
                            return ListTile(
                              key: Key('replacement_host_${member.userId}'),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                selected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                color: selected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(
                                member.displayName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: state.managingGroup
                                  ? null
                                  : () => setState(
                                      () => _selectedReplacementHostId =
                                          member.userId,
                                    ),
                            );
                          },
                        ),
                      ),
                    ],
                    if (state.managingGroup) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(),
                    ],
                    if (state.groupActionError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        state.groupActionError!,
                        key: const Key('chat_group_leave_error'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                key: const Key('chat_group_leave_cancel'),
                onPressed: state.managingGroup
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                key: const Key('chat_group_leave_confirm'),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: canConfirm ? _confirm : null,
                child: Text(
                  state.groupActionError != null ? 'Thử lại' : 'Rời nhóm',
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
