import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';

/// Compact TripMate Coastal Heritage friend action chip/buttons supporting:
/// - Not friends -> "Kết bạn" (`request`)
/// - Sent request -> "Hủy lời mời" (`cancel`)
/// - Received request -> "Chấp nhận" (`accept`) / "Từ chối" (`decline`)
/// - Friends -> "Bạn bè" badge (with optional remove confirmation)
class FriendActionChip extends StatelessWidget {
  const FriendActionChip({
    super.key,
    required this.otherUserId,
    required this.currentUserId,
    required this.friendship,
    required this.busy,
    required this.onAction,
    this.compact = true,
  });

  final int otherUserId;
  final int currentUserId;
  final Friendship? friendship;
  final bool busy;
  final Future<void> Function(int otherUserId, FriendshipAction action)
  onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (otherUserId == currentUserId) return const SizedBox.shrink();

    final f = friendship;
    if (f != null && f.status == FriendshipStatus.accepted) {
      return Container(
        key: Key('friend_status_accepted_$otherUserId'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'Bạn bè',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.primary,
          ),
        ),
      );
    }

    if (f != null &&
        f.status == FriendshipStatus.pending &&
        f.requestedByUserId == currentUserId) {
      return OutlinedButton(
        key: Key('friend_cancel_$otherUserId'),
        onPressed: busy
            ? null
            : () => onAction(otherUserId, FriendshipAction.cancel),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.muted,
          side: const BorderSide(color: AppColors.line),
          backgroundColor: AppColors.surface,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 4 : 6,
          ),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: const Text(
          'Hủy lời mời',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      );
    }

    if (f != null &&
        f.status == FriendshipStatus.pending &&
        f.requestedByUserId == otherUserId) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            key: Key('friend_accept_$otherUserId'),
            onPressed: busy
                ? null
                : () => onAction(otherUserId, FriendshipAction.accept),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Chấp nhận',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton(
            key: Key('friend_decline_$otherUserId'),
            onPressed: busy
                ? null
                : () => onAction(otherUserId, FriendshipAction.decline),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.muted,
              side: const BorderSide(color: AppColors.line),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Từ chối',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    }

    return FilledButton(
      key: Key('friend_request_$otherUserId'),
      onPressed: busy
          ? null
          : () => onAction(otherUserId, FriendshipAction.request),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 5 : 7,
        ),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: const Text(
        'Kết bạn',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}
