import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';

/// Shows a Coastal Heritage multi-select bottom sheet to pick accepted friends
/// and add them to a chat group or travel group.
/// Returns `true` if at least one friend was submitted successfully.
Future<bool> showAddFriendsToGroupSheet({
  required BuildContext context,
  required String title,
  required String subtitle,
  required Set<int> existingMemberUserIds,
  required FriendshipRepository friendshipRepository,
  required Future<void> Function(List<int> friendUserIds) onSubmit,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cardBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _AddFriendsToGroupSheet(
      title: title,
      subtitle: subtitle,
      existingMemberUserIds: existingMemberUserIds,
      friendshipRepository: friendshipRepository,
      onSubmit: onSubmit,
    ),
  );
  return result == true;
}

class _AddFriendsToGroupSheet extends StatefulWidget {
  const _AddFriendsToGroupSheet({
    required this.title,
    required this.subtitle,
    required this.existingMemberUserIds,
    required this.friendshipRepository,
    required this.onSubmit,
  });

  final String title;
  final String subtitle;
  final Set<int> existingMemberUserIds;
  final FriendshipRepository friendshipRepository;
  final Future<void> Function(List<int> friendUserIds) onSubmit;

  @override
  State<_AddFriendsToGroupSheet> createState() =>
      _AddFriendsToGroupSheetState();
}

class _AddFriendsToGroupSheetState extends State<_AddFriendsToGroupSheet> {
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _selectedIds = <int>{};
  List<Friendship> _friends = const [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = await widget.friendshipRepository.list();
      if (!mounted) return;
      final accepted =
          all.where((f) => f.status == FriendshipStatus.accepted).toList()
            ..sort((a, b) => a.displayName.compareTo(b.displayName));
      setState(() {
        _friends = accepted;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is Failure
            ? e.message
            : 'Không thể tải danh sách bạn bè lúc này.';
      });
    }
  }

  Future<void> _submit() async {
    if (_selectedIds.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_selectedIds.toList(growable: false));
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is Failure
            ? e.message
            : 'Không thể thêm bạn bè vào nhóm. Vui lòng thử lại.';
      });
    }
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchController.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _friends
        : _friends
              .where((f) => f.displayName.toLowerCase().contains(q))
              .toList(growable: false);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.pop(context, false),
                      child: const Text(
                        'Đóng',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  key: const Key('add_friends_search_input'),
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Tìm bạn bè theo tên…',
                    prefixIcon: const Icon(Icons.search, size: 19),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.error,
                      fontSize: 12,
                    ),
                  ),
                ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _friends.isEmpty
                                ? 'Bạn chưa có bạn bè nào. Hãy kết bạn trước để thêm nhanh vào nhóm.'
                                : 'Không tìm thấy bạn bè phù hợp.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final friend = filtered[index];
                          final alreadyInGroup = widget.existingMemberUserIds
                              .contains(friend.userId);
                          final selected = _selectedIds.contains(friend.userId);
                          return Material(
                            color: alreadyInGroup
                                ? AppColors.surface
                                : selected
                                ? AppColors.primarySoft
                                : AppColors.cardBackground,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.line,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: Key('pick_friend_${friend.userId}'),
                              onTap: alreadyInGroup || _submitting
                                  ? null
                                  : () => setState(() {
                                      if (selected) {
                                        _selectedIds.remove(friend.userId);
                                      } else {
                                        _selectedIds.add(friend.userId);
                                      }
                                    }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: AppColors.primarySoft,
                                      backgroundImage:
                                          friend.avatarUrl != null &&
                                              friend.avatarUrl!.isNotEmpty
                                          ? NetworkImage(friend.avatarUrl!)
                                          : null,
                                      onBackgroundImageError:
                                          friend.avatarUrl != null &&
                                              friend.avatarUrl!.isNotEmpty
                                          ? (_, _) {}
                                          : null,
                                      child:
                                          friend.avatarUrl == null ||
                                              friend.avatarUrl!.isEmpty
                                          ? Text(
                                              _initials(friend.displayName),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primary,
                                              ),
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            friend.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: alreadyInGroup
                                                      ? AppColors.muted
                                                      : AppColors.ink,
                                                ),
                                          ),
                                          Text(
                                            alreadyInGroup
                                                ? 'Đã ở trong nhóm'
                                                : 'Bạn bè',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: AppColors.muted,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!alreadyInGroup)
                                      Icon(
                                        selected
                                            ? Icons.check_box
                                            : Icons.check_box_outline_blank,
                                        color: selected
                                            ? AppColors.primary
                                            : AppColors.muted,
                                        size: 22,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: const BoxDecoration(
                  color: AppColors.cardBackground,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: FilledButton(
                  key: const Key('confirm_add_friends_button'),
                  onPressed: _selectedIds.isEmpty || _submitting
                      ? null
                      : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _selectedIds.isEmpty
                              ? 'Chọn bạn bè để thêm'
                              : 'Thêm ${_selectedIds.length} bạn bè vào nhóm',
                          style: const TextStyle(fontWeight: FontWeight.w700),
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
