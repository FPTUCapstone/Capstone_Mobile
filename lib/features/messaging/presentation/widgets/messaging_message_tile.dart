import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_message_actions.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_chat_image.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/itinerary_share_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/location_share_card.dart';

class MessagingMessageTile extends StatefulWidget {
  const MessagingMessageTile({
    super.key,
    required this.message,
    required this.thread,
    required this.userId,
    required this.busy,
    required this.onInteract,
    this.onOpenQr,
    this.onOpenLocationMap,
    this.locationShareRepository,
    this.mapboxAccessToken,
    this.onEdit,
    this.onVoters,
    this.showReadReceiptAvatar = false,
    this.otherAvatarUrl,
    this.senderAvatarUrl,
    this.showSenderName = true,
    this.showSenderAvatar = false,
    this.reserveSenderAvatarSpace = false,
    this.isFirstInCluster = true,
    this.isLastInCluster = true,
    this.presentation,
    this.reactions = '',
    this.onActions,
    this.searchQuery = '',
    this.isActiveSearchMatch = false,
  });

  final ChatMessage message;
  final ChatThread thread;
  final int userId;
  final bool busy;
  final Future<String?> Function(ChatInteraction action, int? optionIndex)
  onInteract;
  final void Function(ChatMessage message)? onOpenQr;
  final VoidCallback? onOpenLocationMap;
  final LocationShareRepository? locationShareRepository;
  final String? mapboxAccessToken;
  final void Function(ChatMessage message)? onEdit;
  final void Function(ChatMessage message)? onVoters;
  final bool showReadReceiptAvatar;
  final String? otherAvatarUrl;
  final String? senderAvatarUrl;
  final bool showSenderName;
  final bool showSenderAvatar;
  final bool reserveSenderAvatarSpace;
  final bool isFirstInCluster;
  final bool isLastInCluster;
  final Map<String, dynamic>? presentation;
  final String reactions;
  final VoidCallback? onActions;
  final String searchQuery;
  final bool isActiveSearchMatch;

  @override
  State<MessagingMessageTile> createState() => _MessagingMessageTileState();
}

class _MessagingMessageTileState extends State<MessagingMessageTile> {
  bool _showTime = false;

  ChatMessage get message => widget.message;
  ChatThread get thread => widget.thread;
  int get userId => widget.userId;
  bool get busy => widget.busy;
  Future<String?> Function(ChatInteraction action, int? optionIndex)
  get onInteract => widget.onInteract;
  void Function(ChatMessage message)? get onOpenQr => widget.onOpenQr;
  VoidCallback? get onOpenLocationMap => widget.onOpenLocationMap;
  LocationShareRepository? get locationShareRepository =>
      widget.locationShareRepository;
  String? get mapboxAccessToken => widget.mapboxAccessToken;
  void Function(ChatMessage message)? get onEdit => widget.onEdit;
  void Function(ChatMessage message)? get onVoters => widget.onVoters;
  bool get showReadReceiptAvatar => widget.showReadReceiptAvatar;
  String? get otherAvatarUrl => widget.otherAvatarUrl;
  String? get senderAvatarUrl => widget.senderAvatarUrl;
  bool get showSenderName => widget.showSenderName;
  bool get showSenderAvatar => widget.showSenderAvatar;
  bool get reserveSenderAvatarSpace => widget.reserveSenderAvatarSpace;
  bool get isFirstInCluster => widget.isFirstInCluster;
  bool get isLastInCluster => widget.isLastInCluster;
  Map<String, dynamic>? get presentation => widget.presentation;
  String get reactions => widget.reactions;
  VoidCallback? get onActions => widget.onActions;
  String get searchQuery => widget.searchQuery;
  bool get isActiveSearchMatch => widget.isActiveSearchMatch;

  BorderRadius _clusterBorderRadius() => BorderRadius.only(
    topLeft: Radius.circular(!_isMine && !isFirstInCluster ? 6 : 20),
    topRight: Radius.circular(_isMine && !isFirstInCluster ? 6 : 20),
    bottomLeft: Radius.circular(
      !_isMine && !isLastInCluster ? 6 : (_isMine ? 20 : 6),
    ),
    bottomRight: Radius.circular(
      _isMine && !isLastInCluster ? 6 : (_isMine ? 6 : 20),
    ),
  );

  Widget _buildManagedText(BuildContext context, bool recalled, bool edited) {
    if (recalled) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: _clusterBorderRadius(),
          border: Border.all(color: AppColors.line),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            'Tin nhắn đã được thu hồi',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.muted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      );
    }

    final bg = _isMine ? AppColors.primary : AppColors.cardBackground;
    final fg = _isMine ? Colors.white : AppColors.ink;
    final body = presentation?['content'] as String? ?? message.content;

    return _withOptionalReadReceipt(
      GestureDetector(
        onTap: () => setState(() => _showTime = !_showTime),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: _clusterBorderRadius(),
            border: _isMine ? null : Border.all(color: AppColors.line),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (searchQuery.isEmpty)
                  Text(
                    body,
                    softWrap: true,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: fg),
                  )
                else
                  _buildHighlightedText(context, body, fg),
                const SizedBox(height: 3),
                Text(
                  'Đã chỉnh sửa',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: _isMine ? Colors.white70 : AppColors.muted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _isMine => message.senderUserId == userId;

  @override
  Widget build(BuildContext context) {
    final isStructured = message.type != ChatMessageType.text;
    final align = _isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final hasAvatarGutter =
        !_isMine && (showSenderAvatar || reserveSenderAvatarSpace);
    const avatarSize = 28.0;
    const avatarGap = 8.0;
    final shouldShowHeader =
        showSenderName &&
        (!_isMine || isStructured || thread.kind != ChatKind.direct);

    final recalled = presentation?['recalled'] == true;
    final edited = presentation?['edited'] == true;
    final imageIds = chatImageIds(message.content);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final structuredMax = screenWidth * (hasAvatarGutter ? 0.72 : 0.80);
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: isStructured
            ? (structuredMax < 520 ? structuredMax : 520)
            : screenWidth * (hasAvatarGutter ? 0.68 : 0.75),
      ),
      child: recalled || edited
          ? _buildManagedText(context, recalled, edited)
          : switch (message.type) {
              ChatMessageType.text =>
                imageIds.isEmpty
                    ? _buildTextCard(context)
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final id in imageIds)
                            GroupChatImage(
                              key: ValueKey(id),
                              thread: thread,
                              id: id,
                            ),
                        ],
                      ),
              ChatMessageType.poll => _buildPollCard(context),
              ChatMessageType.broadcast => _buildBroadcastCard(context),
              ChatMessageType.rollCall => _buildRollCallCard(context),
              ChatMessageType.splitBill => _buildSplitBillCard(context),
            },
    );

    final reactionBadge = Stack(
      clipBehavior: Clip.none,
      children: [
        bubble,
        if (!recalled && reactions.isNotEmpty)
          Positioned(
            left: 3,
            bottom: -9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                child: Text(
                  reactions,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
          ),
      ],
    );
    final contentWidget = reactionBadge;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        isFirstInCluster ? 6 : 1.5,
        12,
        reactions.isNotEmpty ? 11 : (isLastInCluster ? 6 : 1.5),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: align,
          children: [
            if (shouldShowHeader)
              Padding(
                padding: EdgeInsets.only(
                  bottom: 4,
                  left: _isMine
                      ? 0
                      : (hasAvatarGutter ? avatarSize + avatarGap + 4 : 4),
                  right: _isMine ? 4 : 0,
                ),
                child: Text(
                  _senderHeader(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (hasAvatarGutter)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: avatarSize,
                    height: avatarSize,
                    child: showSenderAvatar
                        ? _SenderAvatar(
                            key: Key('sender_avatar_${message.id}'),
                            avatarUrl: senderAvatarUrl,
                            displayName: message.senderName,
                          )
                        : null,
                  ),
                  const SizedBox(width: avatarGap),
                  Flexible(child: contentWidget),
                ],
              )
            else
              contentWidget,
            if (isStructured && !recalled)
              Wrap(
                alignment: _isMine ? WrapAlignment.end : WrapAlignment.start,
                spacing: 8,
                children: [
                  if (message.type == ChatMessageType.poll && onVoters != null)
                    TextButton(
                      onPressed: () => onVoters!(message),
                      child: const Text('Xem người bình chọn'),
                    ),
                  if (_isMine &&
                      message.metadata != null &&
                      !thread.isReadOnly &&
                      onEdit != null &&
                      [
                        ChatMessageType.poll,
                        ChatMessageType.broadcast,
                        ChatMessageType.splitBill,
                      ].contains(message.type))
                    TextButton(
                      onPressed: busy ? null : () => onEdit!(message),
                      child: const Text('Chỉnh sửa'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHighlightedText(BuildContext context, String text, Color fg) {
    final q = searchQuery.toLowerCase();
    final lower = text.toLowerCase();
    final base =
        Theme.of(context).textTheme.bodyMedium?.copyWith(color: fg) ??
        TextStyle(color: fg);
    final spans = <TextSpan>[];
    int start = 0;
    while (start < text.length) {
      final idx = lower.indexOf(q, start);
      if (idx < 0) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (idx > start) spans.add(TextSpan(text: text.substring(start, idx)));
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + q.length),
          style: TextStyle(
            backgroundColor: isActiveSearchMatch
                ? const Color(0xFFFF6D00)
                : const Color(0xFFFFE082),
            color: Colors.black,
            fontWeight: isActiveSearchMatch
                ? FontWeight.bold
                : FontWeight.normal,
          ),
        ),
      );
      start = idx + q.length;
    }
    return RichText(
      text: TextSpan(style: base, children: spans),
      softWrap: true,
    );
  }

  String _senderHeader() {
    if (thread.kind != ChatKind.direct &&
        thread.hostUserId != null &&
        message.senderUserId == thread.hostUserId) {
      return '${message.senderName} · Trưởng nhóm';
    }
    return message.senderName;
  }

  Widget _withOptionalReadReceipt(Widget bubble) {
    if (!showReadReceiptAvatar) return bubble;
    return Column(
      crossAxisAlignment: _isMine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        bubble,
        const SizedBox(height: 2),
        _ReadReceiptAvatar(avatarUrl: otherAvatarUrl),
      ],
    );
  }

  Widget _buildTextCard(BuildContext context) {
    final shareId = itineraryShareId(message.content);
    if (shareId != null) {
      return _withOptionalReadReceipt(
        Card(
          child: ListTile(
            key: Key('itinerary_share_${message.id}'),
            leading: const Icon(Icons.route_outlined),
            title: const Text('Lịch trình được chia sẻ'),
            subtitle: Text(
              'Xem bản chỉ đọc · ${_formatTime(message.createdAtUtc)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => ItinerarySnapshotSheet(
                shareId: shareId,
                repository: serviceLocator<ItineraryShareRepository>(),
              ),
            ),
          ),
        ),
      );
    }
    final locShareId = locationShareId(message.content);
    if (locShareId != null) {
      return _withOptionalReadReceipt(
        LocationShareCard(
          shareId: locShareId,
          messageId: message.id,
          fallbackSenderName: message.senderName,
          timeLabel: _formatTime(message.createdAtUtc),
          repository: locationShareRepository,
          mapboxAccessToken: mapboxAccessToken,
          onTap: () => onOpenLocationMap?.call(),
        ),
      );
    }
    final bg = _isMine ? AppColors.primary : AppColors.cardBackground;
    final fg = _isMine ? Colors.white : AppColors.ink;

    return _withOptionalReadReceipt(
      GestureDetector(
        onTap: () => setState(() => _showTime = !_showTime),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: _clusterBorderRadius(),
            border: _isMine ? null : Border.all(color: AppColors.line),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (searchQuery.isEmpty)
                  Text(
                    parseChatReply(message.content)?.body ?? message.content,
                    softWrap: true,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: fg),
                  )
                else
                  _buildHighlightedText(
                    context,
                    parseChatReply(message.content)?.body ?? message.content,
                    fg,
                  ),
                if (_showTime) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${_formatTime(message.createdAtUtc)}${_isMine && thread.kind == ChatKind.direct ? (message.isReadByOther == true ? ' · Đã xem' : ' · Đã gửi') : ''}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: _isMine ? Colors.white70 : AppColors.muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPollCard(BuildContext context) {
    final meta = message.metadata;
    final groupState = message.groupState;
    final options = meta?.pollOptions ?? const <String>[];
    final counts = groupState?.pollVoteCounts ?? const <int, int>{};
    final totalVotes = counts.values.fold<int>(0, (sum, c) => sum + c);
    final myVote = groupState?.myPollVoteOption;
    final disabled = busy || thread.isReadOnly;

    return _StructuredCard(
      badgeText: 'BÌNH CHỌN',
      badgeBg: AppColors.primarySoft,
      badgeFg: AppColors.primary,
      title: meta?.title?.trim().isNotEmpty == true
          ? meta!.title!
          : (parseChatReply(message.content)?.body ?? message.content),
      timeLabel: _formatTime(message.createdAtUtc),
      children: [
        for (var i = 0; i < options.length; i++) ...[
          const SizedBox(height: 8),
          InkWell(
            key: Key('vote_${message.id}_$i'),
            onTap: disabled
                ? null
                : () => onInteract(ChatInteraction.vote, myVote == i ? -1 : i),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: myVote == i ? AppColors.primarySoft : AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: myVote == i ? AppColors.secondary : AppColors.line,
                  width: myVote == i ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    myVote == i
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: myVote == i ? AppColors.secondary : AppColors.muted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      options[i],
                      softWrap: true,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${counts[i] ?? 0} phiếu',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Tổng cộng $totalVotes lượt bình chọn',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _buildBroadcastCard(BuildContext context) {
    final meta = message.metadata;
    final state = message.groupState;
    final title = meta?.title?.trim().isNotEmpty == true
        ? meta!.title!
        : message.content;
    final body = meta?.content?.trim() ?? '';
    final isReadByMe = state?.isReadByMe ?? false;
    final readCount = state?.readByCount ?? 0;

    return _StructuredCard(
      badgeText: 'THÔNG BÁO NHÓM',
      badgeBg: const Color(0xFFFEE2E2),
      badgeFg: const Color(0xFF991B1B),
      title: title,
      timeLabel: _formatTime(message.createdAtUtc),
      children: [
        if (body.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            body,
            softWrap: true,
            style: const TextStyle(color: AppColors.ink),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonal(
              key: Key('ack_${message.id}'),
              onPressed: busy || thread.isReadOnly || isReadByMe
                  ? null
                  : () => onInteract(ChatInteraction.acknowledge, null),
              child: Text(isReadByMe ? 'Đã xác nhận đã đọc' : 'Tôi đã đọc'),
            ),
            Text(
              '$readCount người đã xác nhận',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRollCallCard(BuildContext context) {
    final meta = message.metadata;
    final state = message.groupState;
    final title = meta?.title?.trim().isNotEmpty == true
        ? meta!.title!
        : message.content;
    final isPresent = state?.isPresentByMe ?? false;
    final presentCount = state?.presentCount ?? 0;

    return _StructuredCard(
      badgeText: 'ĐIỂM DANH',
      badgeBg: AppColors.primarySoft,
      badgeFg: AppColors.secondaryDark,
      title: title,
      timeLabel: _formatTime(message.createdAtUtc),
      children: [
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              key: Key('checkin_${message.id}'),
              onPressed: busy || thread.isReadOnly || isPresent
                  ? null
                  : () => onInteract(ChatInteraction.checkin, null),
              child: Text(isPresent ? 'Đã có mặt' : 'Tôi có mặt'),
            ),
            Text(
              '$presentCount người đã có mặt',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSplitBillCard(BuildContext context) {
    final meta = message.metadata;
    final state = message.groupState;
    final shares = meta?.shares ?? const <ChatExpenseShare>[];
    final totalVnd = meta?.totalAmountVnd;
    final hasValidSplit =
        totalVnd != null &&
        totalVnd > 0 &&
        shares.isNotEmpty &&
        (meta?.accountNumber?.trim().isNotEmpty ?? false) &&
        (meta?.bankCode?.trim().isNotEmpty ?? false);

    final paidIds = state?.paidUserIds ?? const <int>[];
    final isPaidByMe = paidIds.contains(userId);
    final myShares = shares.where((s) => s.userId == userId).toList();
    final title = meta?.title?.trim().isNotEmpty == true
        ? meta!.title!
        : message.content;

    return _StructuredCard(
      badgeText: 'CHIA TIỀN (VIETQR)',
      badgeBg: const Color(0xFFDCFCE7),
      badgeFg: const Color(0xFF166534),
      title: title,
      timeLabel: _formatTime(message.createdAtUtc),
      children: [
        const SizedBox(height: 8),
        if (!hasValidSplit)
          Text(
            'Không có phần chia hợp lệ cho khoản chi này.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.error),
          )
        else ...[
          Text(
            'Tổng chi: ${formatVnd(totalVnd)} · ${shares.length} thành viên',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          if (myShares.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Phần của bạn: ${formatVnd(myShares.first.amountVnd)}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.secondary,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Đã thanh toán: ${paidIds.length}/${shares.length}',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('open_qr_${message.id}'),
                onPressed: onOpenQr == null ? null : () => onOpenQr!(message),
                icon: const Icon(Icons.qr_code_2, size: 18),
                label: const Text('Quét VietQR'),
              ),
              FilledButton(
                key: Key('mark_paid_${message.id}'),
                onPressed: busy || thread.isReadOnly || isPaidByMe
                    ? null
                    : () => onInteract(ChatInteraction.togglePayment, null),
                child: Text(
                  isPaidByMe ? 'Đã chuyển tiền' : 'Tôi đã chuyển tiền',
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StructuredCard extends StatelessWidget {
  const _StructuredCard({
    required this.badgeText,
    required this.badgeBg,
    required this.badgeFg,
    required this.title,
    required this.timeLabel,
    required this.children,
  });

  final String badgeText;
  final Color badgeBg;
  final Color badgeFg;
  final String title;
  final String timeLabel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      badgeText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: badgeFg,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Text(
                  timeLabel,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              softWrap: true,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

String formatVnd(int amount) {
  final raw = amount.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(raw[i]);
  }
  return '$buffer đ';
}

String _formatTime(DateTime utc) {
  final local = utc.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

class _SenderAvatar extends StatelessWidget {
  const _SenderAvatar({super.key, this.avatarUrl, required this.displayName});

  final String? avatarUrl;
  final String displayName;

  String _initials() {
    final parts = displayName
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
    final cleanUrl = avatarUrl?.trim();
    final hasUrl = cleanUrl != null && cleanUrl.isNotEmpty;
    return CircleAvatar(
      radius: 14,
      backgroundColor: AppColors.primarySoft,
      backgroundImage: hasUrl ? NetworkImage(cleanUrl) : null,
      onBackgroundImageError: hasUrl ? (_, _) {} : null,
      child: hasUrl
          ? null
          : Text(
              _initials(),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
    );
  }
}

class _ReadReceiptAvatar extends StatelessWidget {
  const _ReadReceiptAvatar({this.avatarUrl});
  final String? avatarUrl;
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Đã xem',
      child: CircleAvatar(
        radius: 9,
        backgroundColor: AppColors.primarySoft,
        backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl!) : null,
        onBackgroundImageError: avatarUrl != null ? (_, _) {} : null,
        child: avatarUrl == null
            ? const Icon(
                Icons.person_outline,
                size: 11,
                color: AppColors.primary,
              )
            : null,
      ),
    );
  }
}
