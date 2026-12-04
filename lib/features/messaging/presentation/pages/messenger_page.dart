import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/friends_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/friends_panel.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_composer_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_group_info_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_card_editor.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/itinerary_share_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/messaging_message_tile.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/new_chat_group_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/viet_qr_sheet.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/session_identity_helper.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';

enum _ThreadFilter { all, unread, group, direct }

void _leaveMessagingRoute(BuildContext context, UserRole? role) {
  final router = GoRouter.maybeOf(context);
  if (router == null) {
    unawaited(Navigator.maybePop(context));
  } else if (router.canPop()) {
    router.pop();
  } else {
    router.go(
      role == UserRole.tourOperator ? AppRoutes.operator : AppRoutes.traveler,
    );
  }
}

/// Resolves the authoritative signed-in user ID before creating a route-scoped [MessengerCubit].
class MessengerRoutePage extends StatefulWidget {
  const MessengerRoutePage({super.key, this.initialGroupId, this.storage});

  final int? initialGroupId;
  final SecureStorageService? storage;

  @override
  State<MessengerRoutePage> createState() => _MessengerRoutePageState();
}

class _MessengerRoutePageState extends State<MessengerRoutePage> {
  late final Future<int?> _userIdFuture =
      SessionIdentityHelper.getCurrentUserId(widget.storage);

  @override
  Widget build(BuildContext context) {
    final role = context.select<AuthSessionCubit, UserRole?>(
      (cubit) => cubit.state.role,
    );

    return FutureBuilder<int?>(
      future: _userIdFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final userId = snapshot.data;
        if (userId == null || userId <= 0) {
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Quay lại',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => _leaveMessagingRoute(context, role),
              ),
              title: const Text('Tin nhắn'),
            ),
            body: ErrorView(
              message:
                  'Phiên đăng nhập không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.',
              retryLabel: 'Đăng nhập',
              onRetry: () {
                final router = GoRouter.maybeOf(context);
                if (router != null) {
                  router.go(AppRoutes.login);
                }
              },
            ),
          );
        }

        return BlocProvider<MessengerCubit>(
          key: ValueKey(userId),
          create: (_) =>
              serviceLocator<MessengerCubit>(param1: userId)
                ..initialize(initialGroupId: widget.initialGroupId),
          child: MessengerPage(
            userId: userId,
            userRole: role,
            initialGroupId: widget.initialGroupId,
          ),
        );
      },
    );
  }
}

class MessengerPage extends StatefulWidget {
  const MessengerPage({
    super.key,
    required this.userId,
    this.userRole,
    this.displayName = 'Bạn',
    this.initialGroupId,
  });

  final int userId;
  final UserRole? userRole;
  final String displayName;
  final int? initialGroupId;

  @override
  State<MessengerPage> createState() => _MessengerPageState();
}

class _MessengerPageState extends State<MessengerPage>
    with WidgetsBindingObserver {
  final _threadSearchController = TextEditingController();
  final _messageSearchController = TextEditingController();
  final _draftController = TextEditingController();
  final _scrollController = ScrollController();
  String? _scrolledThreadKey;
  ItineraryShareCubit? _shareCubit;

  _ThreadFilter _filter = _ThreadFilter.all;
  String _threadQuery = '';
  String _messageQuery = '';
  bool _showMessageSearch = false;
  late bool _showThreadOnlyOnMobile = widget.initialGroupId != null;
  int _currentSearchMatch = 0;
  final Map<int, GlobalKey> _msgKeys = {};

  MessengerCubit get _cubit => context.read<MessengerCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _threadSearchController.dispose();
    _messageSearchController.dispose();
    _draftController.dispose();
    _scrollController.dispose();
    unawaited(_shareCubit?.close());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    unawaited(_cubit.setAppActive(active));
  }

  List<ChatThread> _filteredThreads(List<ChatThread> all) {
    final q = _threadQuery.trim().toLowerCase();
    return all.where((t) {
      final matchesFilter = switch (_filter) {
        _ThreadFilter.all => true,
        _ThreadFilter.unread => t.unreadCount > 0,
        _ThreadFilter.group => t.kind != ChatKind.direct,
        _ThreadFilter.direct => t.kind == ChatKind.direct,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          (t.lastMessage?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  List<ChatMessage> _filteredMessages(List<ChatMessage> all) => all;

  List<int> _computeMatchIndices(List<ChatMessage> messages) {
    final q = _messageQuery.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return [
      for (int i = 0; i < messages.length; i++)
        if (messages[i].content.toLowerCase().contains(q)) i,
    ];
  }

  void _navigateToMatch(List<int> matchIndices, int targetIndex) {
    if (matchIndices.isEmpty) return;
    final clamped = targetIndex.clamp(0, matchIndices.length - 1);
    setState(() => _currentSearchMatch = clamped);
    final msgId = _cubit.state.messages[matchIndices[clamped]].id;
    final key = _msgKeys[msgId];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: 0.5,
        );
      } else if (_scrollController.hasClients) {
        // Item not yet built — scroll toward its estimated position.
        // In reversed ListView oldest=top=maxScrollExtent, newest=bottom=0.
        final msgs = _cubit.state.messages;
        final fraction = msgs.isEmpty
            ? 0.0
            : matchIndices[clamped] / msgs.length;
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent * fraction,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  bool _canManageNotices(ChatThread selected) {
    return widget.userRole == UserRole.tourOperator ||
        (selected.kind == ChatKind.group &&
            selected.hostUserId == widget.userId);
  }

  String _currentSenderName(MessengerState state) {
    for (final m in state.members) {
      if (m.userId == widget.userId && m.displayName.trim().isNotEmpty) {
        return m.displayName;
      }
    }
    return widget.displayName;
  }

  Future<void> _openNewDirectDialog() async {
    final cubit = _cubit;
    cubit.cancelContactSearch();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => BlocProvider.value(
        value: _cubit,
        child: _NewDirectSheet(
          onSelectUser: (user) async {
            final thread = await _cubit.openDirect(user.userId);
            if (!mounted || !sheetContext.mounted || thread == null) return;
            await _cubit.select(thread);
            if (!mounted) return;
            if (sheetContext.mounted && Navigator.canPop(sheetContext)) {
              Navigator.pop(sheetContext);
            }
            setState(() {
              _showThreadOnlyOnMobile = true;
              _messageQuery = '';
              _showMessageSearch = false;
            });
          },
        ),
      ),
    );
    cubit.cancelContactSearch();
  }

  void _leaveMessaging() {
    _leaveMessagingRoute(context, widget.userRole);
  }

  Future<void> _openNewGroup() async {
    final cubit = _cubit;
    cubit.cancelContactSearch();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BlocProvider.value(
        value: cubit,
        child: NewChatGroupSheet(
          onCreated: (thread) async {
            if (!mounted || !sheetContext.mounted) return;
            await cubit.select(thread);
            if (!mounted || !sheetContext.mounted) return;
            Navigator.pop(sheetContext);
            setState(() {
              _showThreadOnlyOnMobile = true;
              _messageQuery = '';
              _messageSearchController.clear();
              _showMessageSearch = false;
            });
          },
        ),
      ),
    );
    cubit.cancelContactSearch();
  }

  Future<void> _openMembers(ChatThread thread) async {
    if (thread.kind == ChatKind.group) {
      if (widget.userRole == UserRole.tourOperator) return;
      await context.pushNamed(
        AppRouteNames.travelGroupMembers,
        pathParameters: {'groupId': '${thread.id}'},
      );
      if (mounted) {
        await _cubit.refresh();
        await _cubit.reloadMembers();
      }
      return;
    }
    if (thread.kind != ChatKind.chatGroup) return;
    final cubit = _cubit;
    cubit.clearGroupActionError();
    unawaited(cubit.reloadMembers());
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BlocProvider.value(
        value: cubit,
        child: ChatGroupInfoSheet(
          userId: widget.userId,
          onLeftGroup: () {
            if (sheetContext.mounted && Navigator.canPop(sheetContext)) {
              Navigator.pop(sheetContext);
            }
            if (mounted) {
              setState(() => _showThreadOnlyOnMobile = false);
            }
          },
        ),
      ),
    );
    cubit.clearGroupActionError();
  }

  void _openImportant() {
    final cubit = _cubit;
    unawaited(cubit.loadImportant());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: BlocProvider.value(
          value: cubit,
          child: BlocBuilder<MessengerCubit, MessengerState>(
            builder: (context, state) {
              final thread = state.selected;
              return Column(
                children: [
                  ListTile(
                    title: const Text('Quan trọng'),
                    subtitle: const Text('Bình chọn, thông báo và điểm danh'),
                    trailing: IconButton(
                      tooltip: 'Tải lại',
                      icon: const Icon(Icons.refresh),
                      onPressed: state.loadingImportant
                          ? null
                          : () => cubit.loadImportant(),
                    ),
                  ),
                  if (state.loadingImportant) const LinearProgressIndicator(),
                  if (state.importantError != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(state.importantError!),
                    ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: cubit.loadImportant,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          if (!state.loadingImportant &&
                              state.importantMessages.isEmpty &&
                              state.importantError == null)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('Chưa có nội dung quan trọng.'),
                            ),
                          if (thread != null)
                            for (final message in state.importantMessages)
                              MessagingMessageTile(
                                message: message,
                                onEdit: _openCardEditor,
                                onVoters: _openVoters,
                                thread: thread,
                                userId: widget.userId,
                                busy: state.busy || state.blocked,
                                onInteract: (action, option) async {
                                  final ok = await cubit.interact(
                                    message,
                                    action,
                                    optionIndex: option,
                                  );
                                  return ok
                                      ? null
                                      : cubit.state.error ??
                                            'Không thể hoàn tất thao tác.';
                                },
                              ),
                          if (state.hasMoreImportant)
                            TextButton(
                              onPressed: state.loadingImportant
                                  ? null
                                  : () => cubit.loadImportant(more: true),
                              child: const Text('Tải thêm nội dung quan trọng'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openTravelControl(String action, ChatThread thread) async {
    if (thread.kind != ChatKind.group ||
        thread.itineraryId == null ||
        thread.itineraryId! <= 0 ||
        _cubit.state.selected?.ref != thread.ref ||
        _cubit.state.selected!.isReadOnly ||
        _cubit.state.blocked ||
        (action == 'invite' && thread.hostUserId != widget.userId) ||
        widget.userRole != UserRole.traveler) {
      return;
    }
    switch (action) {
      case 'location':
        await context.push(
          AppRoutes.groupLocationSharingPath(thread.id),
          extra: thread.title,
        );
      case 'live':
        final itineraryId = thread.itineraryId;
        if (itineraryId != null) {
          await context.push(
            AppRoutes.activeTripLive(itineraryId),
            extra: thread.itineraryTitle,
          );
        }
      case 'invite':
        await context.pushNamed(
          AppRouteNames.inviteGroupMembers,
          pathParameters: {'groupId': '${thread.id}'},
        );
    }
  }

  Future<void> _openCardEditor(ChatMessage message) async {
    final cubit = _cubit;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocBuilder<MessengerCubit, MessengerState>(
        bloc: cubit,
        builder: (_, state) => GroupCardEditor(
          message: message,
          busy: state.busy,
          error: state.error,
          onSave: (content, metadata) =>
              cubit.editCard(message, content, metadata),
        ),
      ),
    );
  }

  Future<void> _openVoters(ChatMessage message) async {
    final cubit = _cubit;
    unawaited(cubit.loadVoters(message));
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => BlocBuilder<MessengerCubit, MessengerState>(
        bloc: cubit,
        builder: (_, state) => SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.7,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Người bình chọn',
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Làm mới người bình chọn',
                      onPressed: state.loadingVoters
                          ? null
                          : () => cubit.loadVoters(message),
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      tooltip: 'Đóng người bình chọn',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (state.loadingVoters) const LinearProgressIndicator(),
                if (state.votersError != null)
                  Text(
                    state.votersError!,
                    style: TextStyle(
                      color: Theme.of(sheetContext).colorScheme.error,
                    ),
                  ),
                Expanded(
                  child: ListView(
                    children: [
                      if (!state.loadingVoters &&
                          state.votersError == null &&
                          state.pollVoters.isEmpty)
                        const ListTile(title: Text('Chưa có ai bình chọn.')),
                      for (final voter in state.pollVoters)
                        ListTile(
                          title: Text(voter.displayName),
                          subtitle: Text(
                            voter.optionIndex <
                                    (message.metadata?.pollOptions.length ?? 0)
                                ? message.metadata!.pollOptions[voter
                                      .optionIndex]
                                : 'Lựa chọn ${voter.optionIndex + 1}',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _backToThreads() {
    setState(() => _showThreadOnlyOnMobile = false);
  }

  Future<void> _openFriends() async {
    final cubit = _cubit;
    cubit.cancelContactSearch();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.95,
        child: BlocProvider(
          create: (_) =>
              serviceLocator<FriendsCubit>(param1: widget.userId)..load(),
          child: FriendsPanel(
            onMessage: (user) async {
              final thread = await cubit.openDirect(user.userId);
              if (!mounted || !sheetContext.mounted) return null;
              if (thread == null) {
                return cubit.state.searchError ??
                    'Không thể mở hội thoại. Chọn Nhắn tin để thử lại.';
              }
              await cubit.select(thread);
              if (!mounted || !sheetContext.mounted) return null;
              Navigator.pop(sheetContext);
              setState(() {
                _showThreadOnlyOnMobile = true;
                _messageQuery = '';
                _messageSearchController.clear();
                _showMessageSearch = false;
              });
              return null;
            },
          ),
        ),
      ),
    );
    cubit.cancelContactSearch();
  }

  Future<void> _openItineraryShare(ChatThreadRef conversation) async {
    final messenger = _cubit;
    bool canShare(ChatThreadRef ref) =>
        !messenger.isClosed &&
        messenger.state.selected?.ref == ref &&
        messenger.state.selected?.isReadOnly == false &&
        !messenger.state.needsSignIn &&
        !messenger.state.blocked &&
        !messenger.state.busy;
    if (!canShare(conversation)) return;
    final shareCubit = _shareCubit ??= ItineraryShareCubit(
      serviceLocator<ItineraryShareRepository>(),
      serviceLocator<ItineraryListRepository>(),
      retryStore: serviceLocator<ItineraryShareRetryStore>(),
      userId: widget.userId,
      canShare: canShare,
    );
    unawaited(shareCubit.open(conversation));
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => ItinerarySharePicker(cubit: shareCubit),
    );
    if (sent == true && !messenger.isClosed) await messenger.refresh();
  }

  void _openToolsMenu(MessengerState state) {
    final selected = state.selected;
    if (selected == null ||
        selected.isReadOnly ||
        state.blocked ||
        state.busy) {
      return;
    }
    final isTravelGroup = selected.kind == ChatKind.group;
    final canManage = isTravelGroup && _canManageNotices(selected);
    final hasLocation =
        isTravelGroup &&
        (selected.itineraryId ?? 0) > 0 &&
        widget.userRole == UserRole.traveler;
    FocusScope.of(context).unfocus();

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  key: const Key('tool_share_itinerary'),
                  leading: const Icon(Icons.route_outlined),
                  title: const Text('Chia sẻ lịch trình'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    unawaited(_openItineraryShare(selected.ref));
                  },
                ),
                if (isTravelGroup) ...[
                  ListTile(
                    key: const Key('tool_create_poll'),
                    leading: const Icon(Icons.poll_outlined),
                    title: const Text('Tạo bình chọn'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _openComposerSheet(state, GroupComposerKind.poll);
                    },
                  ),
                  ListTile(
                    key: const Key('tool_create_expense'),
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: const Text('Chia tiền (VietQR)'),
                    enabled: state.members.isNotEmpty,
                    subtitle: state.members.isEmpty
                        ? const Text('Đang tải danh sách thành viên…')
                        : null,
                    onTap: state.members.isEmpty
                        ? null
                        : () {
                            Navigator.pop(sheetContext);
                            _openComposerSheet(
                              state,
                              GroupComposerKind.splitBill,
                            );
                          },
                  ),
                  if (canManage) ...[
                    ListTile(
                      key: const Key('tool_create_broadcast'),
                      leading: const Icon(Icons.campaign_outlined),
                      title: const Text('Phát thông báo nhóm'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openComposerSheet(state, GroupComposerKind.broadcast);
                      },
                    ),
                    ListTile(
                      key: const Key('tool_create_roll_call'),
                      leading: const Icon(Icons.how_to_reg_outlined),
                      title: const Text('Tạo điểm danh'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openComposerSheet(state, GroupComposerKind.rollCall);
                      },
                    ),
                  ],
                ],
                if (hasLocation) ...[
                  const Divider(),
                  for (final entry in [
                    (
                      action: 'location',
                      label: 'Thiết lập chia sẻ vị trí',
                      icon: Icons.location_on_outlined,
                    ),
                    (
                      action: 'live',
                      label: 'GPS trực tiếp chuyến đi',
                      icon: Icons.my_location,
                    ),
                    if (selected.hostUserId == widget.userId)
                      (
                        action: 'invite',
                        label: 'Mời thành viên',
                        icon: Icons.person_add_outlined,
                      ),
                  ])
                    ListTile(
                      key: Key('tool_${entry.action}'),
                      leading: Icon(entry.icon),
                      title: Text(entry.label),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        unawaited(_openTravelControl(entry.action, selected));
                      },
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openGroupDetails(ChatThread selected) async {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    await router.push('${AppRoutes.travelerTravelGroups}/${selected.id}');
    if (!mounted) return;
    await _cubit.refresh();
    final updated = _cubit.state.selected;
    if (mounted &&
        updated != null &&
        updated.kind == ChatKind.group &&
        !updated.isReadOnly) {
      unawaited(_cubit.select(updated));
    }
  }

  void _openComposerSheet(MessengerState state, GroupComposerKind kind) {
    final selected = state.selected;
    if (selected == null ||
        selected.isReadOnly ||
        state.blocked ||
        state.busy) {
      return;
    }
    final participants = state.members
        .map<ChatParticipant>(
          (m) => (userId: m.userId, displayName: m.displayName),
        )
        .toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ChatComposerSheet(
        kind: kind,
        participants: participants,
        senderName: _currentSenderName(state),
        onSubmit: (typeName, content, rawMeta) async {
          if (_cubit.state.selected?.ref != selected.ref ||
              _cubit.state.selected?.isReadOnly != false ||
              _cubit.state.blocked) {
            return 'Bạn không thể gửi vào cuộc trò chuyện này.';
          }
          final msgType = switch (typeName) {
            'poll' => ChatMessageType.poll,
            'broadcast' => ChatMessageType.broadcast,
            'roll_call' => ChatMessageType.rollCall,
            'split_bill' => ChatMessageType.splitBill,
            _ => ChatMessageType.text,
          };
          final metadata = _mapComposerMetadata(msgType, rawMeta);
          final ok = await _cubit.send(msgType, content, metadata);
          if (ok) return null;
          return _cubit.state.error ??
              'Chưa lưu được nội dung. Vui lòng thử lại.';
        },
      ),
    );
  }

  ChatMetadata _mapComposerMetadata(
    ChatMessageType type,
    Map<String, Object?> raw,
  ) {
    final pollOptions = switch (raw['options']) {
      final List<dynamic> list =>
        list
            .whereType<Map>()
            .map((item) => item['text']?.toString() ?? '')
            .where((t) => t.trim().isNotEmpty)
            .toList(),
      _ => const <String>[],
    };
    final shares = switch (raw['participants']) {
      final List<dynamic> list => list.whereType<Map>().map((item) {
        return ChatExpenseShare(
          userId: item['userId'] as int,
          displayName: item['displayName'] as String,
          amountVnd: item['amount'] as int,
        );
      }).toList(),
      _ => const <ChatExpenseShare>[],
    };
    return ChatMetadata(
      pollOptions: pollOptions,
      totalAmountVnd: raw['totalAmount'] as int?,
      shares: shares,
      bankCode: raw['payerBankName'] as String?,
      accountNumber: raw['payerBankAccount'] as String?,
      accountName: raw['payerName'] as String?,
      title: raw['title'] as String?,
      content: raw['content'] as String?,
    );
  }

  void _openVietQrSheet(ChatMessage message, bool readOnly) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => VietQrSheet(
        message: message,
        userId: widget.userId,
        readOnly: readOnly,
        onMarkPaid: () async {
          final ok = await _cubit.interact(
            message,
            ChatInteraction.togglePayment,
            isPaid: true,
          );
          if (ok) return null;
          return _cubit.state.error ??
              'Không thể cập nhật trạng thái thanh toán.';
        },
      ),
    );
  }

  int _lastReadMessageIndex(List<ChatMessage> messages) {
    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (m.senderUserId == widget.userId && m.isReadByOther == true) return i;
    }
    return -1;
  }

  bool _showTimeSeparator(List<ChatMessage> messages, int msgIndex) {
    if (msgIndex == 0) return true;
    final curr = messages[msgIndex];
    final older = messages[msgIndex - 1];
    return curr.createdAtUtc.difference(older.createdAtUtc) >
        const Duration(minutes: 5);
  }

  String _formatSeparatorTime(DateTime utc) {
    final local = utc.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    final hhmm =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    if (msgDay == today) return 'Hôm nay $hhmm';
    final yesterday = today.subtract(const Duration(days: 1));
    if (msgDay == yesterday) return 'Hôm qua $hhmm';
    return '${local.day}/${local.month}/${local.year} $hhmm';
  }

  Widget _buildSeparator(BuildContext context, DateTime utc) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              _formatSeparatorTime(utc),
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: AppColors.muted),
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }

  Future<void> _sendTextDraft() async {
    final text = _draftController.text;
    final ok = await _cubit.send(ChatMessageType.text, text);
    if (ok && mounted) {
      _draftController.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        unawaited(
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobileThread =
        MediaQuery.sizeOf(context).width < 760 && _showThreadOnlyOnMobile;
    return PopScope(
      canPop: !mobileThread && (GoRouter.maybeOf(context)?.canPop() ?? true),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (mobileThread) {
          _backToThreads();
        } else {
          _leaveMessaging();
        }
      },
      child: BlocConsumer<MessengerCubit, MessengerState>(
        listenWhen: (prev, curr) =>
            prev.needsSignIn != curr.needsSignIn ||
            prev.selected?.key != curr.selected?.key ||
            prev.draft != curr.draft ||
            (prev.loadingMessages && !curr.loadingMessages),
        listener: (context, state) {
          if (state.needsSignIn) _shareCubit?.clearPendingRequests();
          if (_draftController.text != state.draft) {
            _draftController.value = TextEditingValue(
              text: state.draft,
              selection: TextSelection.collapsed(offset: state.draft.length),
            );
          }
          if (!state.loadingMessages &&
              state.selected != null &&
              state.messages.isNotEmpty &&
              _scrolledThreadKey != state.selected!.key) {
            _scrolledThreadKey = state.selected!.key;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _scrollController.hasClients) {
                _scrollController.jumpTo(0);
              }
            });
          }
        },
        builder: (context, state) {
          if (state.needsSignIn) {
            return Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  tooltip: 'Quay lại',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _leaveMessaging,
                ),
                title: const Text('Tin nhắn'),
              ),
              body: ErrorView(
                message:
                    state.error ??
                    'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
                retryLabel: 'Đăng nhập lại',
                onRetry: () {
                  final router = GoRouter.maybeOf(context);
                  if (router != null) {
                    router.go(AppRoutes.login);
                  }
                },
              ),
            );
          }

          final isWide = MediaQuery.sizeOf(context).width >= 760;
          if (isWide) {
            return Scaffold(
              body: Row(
                children: [
                  SizedBox(
                    width: 340,
                    child: _buildListPane(state, isSplitView: true),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildThreadPane(state, isSplitView: true)),
                ],
              ),
            );
          }

          return _showThreadOnlyOnMobile
              ? _buildThreadPane(state, isSplitView: false)
              : _buildListPane(state, isSplitView: false);
        },
      ),
    );
  }

  Widget _buildListPane(MessengerState state, {required bool isSplitView}) {
    final threads = _filteredThreads(state.threads);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('messenger_back'),
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back),
          onPressed: _leaveMessaging,
        ),
        title: const Text('Tin nhắn'),
        backgroundColor: AppColors.cardBackground,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppColors.line),
        ),
        actions: [
          IconButton(
            key: const Key('friends_button'),
            tooltip: 'Bạn bè',
            icon: const Icon(Icons.people_outline),
            onPressed: _openFriends,
          ),
          IconButton(
            key: const Key('new_dm_button'),
            tooltip: 'Cuộc trò chuyện mới',
            icon: const Icon(Icons.edit_square),
            onPressed: _openNewDirectDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.cardBackground,
              border: Border(bottom: BorderSide(color: AppColors.line)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: TextField(
                    key: const Key('thread_search_input'),
                    controller: _threadSearchController,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: 'Tìm hội thoại đã tải…',
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.line),
                      ),
                    ),
                    onChanged: (value) => setState(() => _threadQuery = value),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                    child: Row(
                      children: [
                        for (final item in const [
                          (_ThreadFilter.all, 'Tất cả'),
                          (_ThreadFilter.unread, 'Chưa đọc'),
                          (_ThreadFilter.group, 'Nhóm'),
                          (_ThreadFilter.direct, 'Riêng tư'),
                        ]) ...[
                          ChoiceChip(
                            label: Text(item.$2),
                            selected: _filter == item.$1,
                            onSelected: (_) =>
                                setState(() => _filter = item.$1),
                          ),
                          if (item.$1 != _ThreadFilter.direct)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    key: const Key('new_chat_group_button'),
                    onPressed: _openNewGroup,
                    icon: const Icon(Icons.group_add_outlined, size: 20),
                    label: const Text('Tạo nhóm'),
                  ),
                ),
                if (widget.userRole != UserRole.tourOperator)
                  Expanded(
                    child: TextButton.icon(
                      key: const Key('join_group_code_button'),
                      onPressed: () async {
                        await context.pushNamed(AppRouteNames.joinTravelGroup);
                        if (mounted) await _cubit.refresh();
                      },
                      icon: const Icon(Icons.key_outlined, size: 20),
                      label: const Text('Nhập mã mời'),
                    ),
                  ),
              ],
            ),
          ),
          if (state.listError != null)
            MaterialBanner(
              content: Text(state.listError!),
              actions: [
                TextButton(
                  onPressed: () => unawaited(_cubit.refresh()),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          Expanded(
            child: state.loading && state.threads.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _cubit.refresh,
                    child: threads.isEmpty
                        ? ListView(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _filter == _ThreadFilter.unread
                                      ? 'Không có hội thoại chưa đọc phù hợp.'
                                      : _threadQuery.trim().isNotEmpty
                                      ? 'Không tìm thấy hội thoại phù hợp.'
                                      : 'Chưa có cuộc trò chuyện. Tham gia nhóm hoặc bắt đầu tin nhắn riêng.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            itemCount:
                                threads.length + (state.hasMoreThreads ? 1 : 0),
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              if (index >= threads.length) {
                                return Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: OutlinedButton(
                                    onPressed: state.loadingMoreThreads
                                        ? null
                                        : () => unawaited(
                                            _cubit.loadMoreThreads(),
                                          ),
                                    child: Text(
                                      state.loadingMoreThreads
                                          ? 'Đang tải…'
                                          : 'Tải thêm hội thoại',
                                    ),
                                  ),
                                );
                              }
                              final t = threads[index];
                              final selected = state.selected?.key == t.key;
                              return ListTile(
                                key: Key('thread_${t.key}'),
                                tileColor: selected
                                    ? AppColors.primarySoft
                                    : AppColors.cardBackground,
                                selected: selected,
                                leading: CircleAvatar(
                                  backgroundColor: AppColors.primarySoft,
                                  backgroundImage: t.avatarUrl != null
                                      ? NetworkImage(t.avatarUrl!)
                                      : null,
                                  onBackgroundImageError: t.avatarUrl != null
                                      ? (_, _) {}
                                      : null,
                                  child: t.avatarUrl == null
                                      ? Icon(
                                          t.kind == ChatKind.direct
                                              ? Icons.person_outline
                                              : Icons.groups_outlined,
                                          color: AppColors.primary,
                                        )
                                      : null,
                                ),
                                title: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                subtitle: Text(
                                  '${itineraryShareId(t.lastMessage ?? '') != null ? 'Đã chia sẻ lịch trình' : t.lastMessage ?? 'Chưa có tin nhắn'}${t.isReadOnly ? ' · Đã đóng' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                  ),
                                ),
                                trailing: t.unreadCount > 0
                                    ? Badge.count(
                                        count: t.unreadCount,
                                        backgroundColor: AppColors.accent,
                                      )
                                    : null,
                                onTap: () {
                                  unawaited(_cubit.select(t));
                                  setState(() {
                                    _showThreadOnlyOnMobile = true;
                                    _messageQuery = '';
                                    _showMessageSearch = false;
                                  });
                                },
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  String _importantPreview(MessengerState state) {
    final byId = <int, ChatMessage>{};
    // At equal content revisions, history has the most recent live vote state.
    for (final message in [...state.importantMessages, ...state.messages]) {
      final previous = byId[message.id];
      if (previous == null || message.revision >= previous.revision) {
        byId[message.id] = message;
      }
    }
    final candidates =
        byId.values
            .where(
              (message) => const [
                ChatMessageType.poll,
                ChatMessageType.broadcast,
                ChatMessageType.rollCall,
              ].contains(message.type),
            )
            .toList()
          ..sort((a, b) {
            final byTime = b.createdAtUtc.compareTo(a.createdAtUtc);
            return byTime != 0 ? byTime : b.id.compareTo(a.id);
          });
    if (candidates.isEmpty) return 'Quan trọng';
    final latest = candidates.first;
    final title = latest.metadata?.title;
    final content = title?.trim().isNotEmpty == true ? title! : latest.content;
    if (latest.type == ChatMessageType.poll) {
      final options = latest.metadata?.pollOptions ?? const <String>[];
      final votes = latest.groupState?.pollVoteCounts ?? const <int, int>{};
      final counts = [
        for (var i = 0; i < options.length; i++)
          '${options[i]} (${votes[i] ?? 0})',
      ].join(' · ');
      return counts.isEmpty ? content : '$content\n$counts';
    }
    final snippet = latest.metadata?.content?.trim();
    return snippet == null || snippet.isEmpty || snippet == content
        ? content
        : '$content\n$snippet';
  }

  Widget _buildThreadPane(MessengerState state, {required bool isSplitView}) {
    final selected = state.selected;
    if (selected == null) {
      return Scaffold(
        appBar: isSplitView
            ? null
            : AppBar(
                leading: IconButton(
                  tooltip: 'Quay lại danh sách',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _backToThreads,
                ),
                title: const Text('Tin nhắn'),
              ),
        body: const Center(
          child: Text(
            'Chọn một cuộc trò chuyện để xem tin nhắn.',
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      );
    }

    final messages = _filteredMessages(state.messages);
    final cannotSend = selected.isReadOnly || state.blocked;
    final canOpenGroupDetails =
        selected.kind == ChatKind.group && !selected.isReadOnly;
    final memberCount = state.members.isNotEmpty
        ? state.members.length
        : (selected.memberCount ?? 0);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.cardBackground,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppColors.line),
        ),
        leading: isSplitView
            ? null
            : IconButton(
                key: const Key('back_to_threads_button'),
                tooltip: 'Quay lại danh sách',
                icon: const Icon(Icons.arrow_back),
                onPressed: _backToThreads,
              ),
        title: canOpenGroupDetails
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      key: const Key('group_chat_header_button'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => unawaited(_openGroupDetails(selected)),
                      child: Text(
                        selected.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    InkWell(
                      key: const Key('conversation_members_title'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: state.accessRevoked || state.blocked
                          ? null
                          : () => _openMembers(selected),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              '$memberCount thành viên',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.chevron_right,
                            size: 15,
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            : InkWell(
                key: const Key('conversation_members_title'),
                borderRadius: BorderRadius.circular(8),
                onTap:
                    selected.kind == ChatKind.direct ||
                        state.accessRevoked ||
                        (selected.kind == ChatKind.group && state.blocked)
                    ? null
                    : () => _openMembers(selected),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      selected.kind != ChatKind.direct
                          ? '$memberCount thành viên · ${selected.kind == ChatKind.group ? 'Nhóm chuyến đi' : 'Nhóm trò chuyện'}'
                          : 'Tin nhắn riêng 1–1',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
        actions: [
          if (canOpenGroupDetails)
            IconButton(
              key: const Key('open_group_details_button'),
              tooltip: 'Thông tin & thành viên nhóm',
              icon: const Icon(Icons.group_outlined),
              onPressed: () => unawaited(_openGroupDetails(selected)),
            ),
          if (!isSplitView && widget.initialGroupId != null)
            IconButton(
              tooltip: 'Danh sách hội thoại',
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => setState(() => _showThreadOnlyOnMobile = false),
            ),
          IconButton(
            key: const Key('toggle_message_search_button'),
            tooltip: 'Tìm tin nhắn',
            icon: Icon(_showMessageSearch ? Icons.search_off : Icons.search),
            onPressed: () => setState(() {
              _showMessageSearch = !_showMessageSearch;
              if (!_showMessageSearch) {
                _messageSearchController.clear();
                _messageQuery = '';
                _currentSearchMatch = 0;
              }
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          if (selected.kind == ChatKind.group)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton.icon(
                key: const Key('important_messages_button'),
                onPressed: cannotSend ? null : _openImportant,
                icon: const Icon(Icons.push_pin_outlined, size: 18),
                label: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _importantPreview(state),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          if (_showMessageSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Builder(
                builder: (ctx) {
                  final matchIndices = _computeMatchIndices(state.messages);
                  final count = matchIndices.length;
                  final cur = count == 0 ? 0 : _currentSearchMatch + 1;
                  return Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('message_search_input'),
                          controller: _messageSearchController,
                          autofocus: true,
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search, size: 18),
                            hintText: 'Tìm trong tin nhắn…',
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 8,
                            ),
                          ),
                          onChanged: (v) {
                            setState(() {
                              _messageQuery = v;
                              _currentSearchMatch = 0;
                            });
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              final idx = _computeMatchIndices(
                                _cubit.state.messages,
                              );
                              if (idx.isNotEmpty) _navigateToMatch(idx, 0);
                            });
                          },
                        ),
                      ),
                      if (_messageQuery.trim().isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Text(
                          '$cur/$count',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tin nhắn trước',
                          icon: const Icon(Icons.keyboard_arrow_up),
                          iconSize: 20,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: count == 0
                              ? null
                              : () => _navigateToMatch(
                                  matchIndices,
                                  _currentSearchMatch - 1,
                                ),
                        ),
                        IconButton(
                          tooltip: 'Tin nhắn tiếp theo',
                          icon: const Icon(Icons.keyboard_arrow_down),
                          iconSize: 20,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: count == 0
                              ? null
                              : () => _navigateToMatch(
                                  matchIndices,
                                  _currentSearchMatch + 1,
                                ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          if (selected.isReadOnly)
            Container(
              key: const Key('thread_readonly_banner'),
              width: double.infinity,
              color: AppColors.primarySoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                selected.kind == ChatKind.chatGroup
                    ? 'Nhóm đã giải tán / chỉ đọc. Bạn chỉ có thể xem lịch sử và danh sách thành viên.'
                    : 'Nhóm đã đóng. Bạn chỉ có thể xem lịch sử.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (state.error != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFEE2E2),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      state.error!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_cubit.select(selected)),
                    child: const Text('Tải lại'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: state.loadingMessages && state.messages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : messages.isEmpty
                ? Center(
                    child: Text(
                      'Chưa có tin nhắn. Hãy bắt đầu cuộc trò chuyện.',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: messages.length + (state.hasOlder ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (state.hasOlder && index == messages.length) {
                        return Padding(
                          padding: const EdgeInsets.all(8),
                          child: Center(
                            child: OutlinedButton(
                              onPressed: state.loadingOlder
                                  ? null
                                  : () => unawaited(_cubit.loadOlder()),
                              child: Text(
                                state.loadingOlder
                                    ? 'Đang tải…'
                                    : 'Tải tin nhắn trước',
                              ),
                            ),
                          ),
                        );
                      }
                      final msgIndex = messages.length - 1 - index;
                      final msg = messages[msgIndex];
                      final lastReadIdx = selected.kind == ChatKind.direct
                          ? _lastReadMessageIndex(messages)
                          : -1;
                      final showReceipt =
                          selected.kind == ChatKind.direct &&
                          msgIndex == lastReadIdx;
                      final showSep = _showTimeSeparator(messages, msgIndex);
                      final tileKey = _msgKeys[msg.id] ??= GlobalKey();
                      final matchIndices = _computeMatchIndices(messages);
                      final isActiveMatch =
                          matchIndices.isNotEmpty &&
                          matchIndices[_currentSearchMatch] == msgIndex;
                      return Column(
                        key: tileKey,
                        children: [
                          if (showSep)
                            _buildSeparator(context, msg.createdAtUtc),
                          MessagingMessageTile(
                            message: msg,
                            onEdit: _openCardEditor,
                            onVoters: _openVoters,
                            thread: selected,
                            userId: widget.userId,
                            busy: state.busy || state.blocked,
                            showReadReceiptAvatar: showReceipt,
                            otherAvatarUrl: selected.avatarUrl,
                            searchQuery: _messageQuery.trim(),
                            isActiveSearchMatch: isActiveMatch,
                            onOpenQr: (m) =>
                                _openVietQrSheet(m, selected.isReadOnly),
                            onInteract: (action, optionIndex) async {
                              final ok = await _cubit.interact(
                                msg,
                                action,
                                optionIndex: optionIndex,
                                isPaid: action == ChatInteraction.togglePayment
                                    ? true
                                    : null,
                              );
                              if (ok) return null;
                              return _cubit.state.error ??
                                  'Không thể hoàn tất thao tác.';
                            },
                          ),
                        ],
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('fixed_chat_tools_button'),
                      tooltip: 'Thêm tiện ích',
                      onPressed:
                          cannotSend || state.busy || state.loadingMessages
                          ? null
                          : () => _openToolsMenu(state),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        key: const Key('chat_draft_input'),
                        controller: _draftController,
                        enabled: !cannotSend,
                        maxLength: 4000,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Nhập tin nhắn...',
                          counterText: '',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: _cubit.setDraft,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      key: const Key('chat_send_button'),
                      tooltip: 'Gửi tin nhắn',
                      onPressed:
                          cannotSend ||
                              state.busy ||
                              state.loadingMessages ||
                              _draftController.text.trim().isEmpty
                          ? null
                          : _sendTextDraft,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewDirectSheet extends StatefulWidget {
  const _NewDirectSheet({required this.onSelectUser});

  final Future<void> Function(ChatUser user) onSelectUser;

  @override
  State<_NewDirectSheet> createState() => _NewDirectSheetState();
}

class _NewDirectSheetState extends State<_NewDirectSheet> {
  final _controller = TextEditingController();
  bool _opening = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    context.read<MessengerCubit>().cancelContactSearch();
    unawaited(context.read<MessengerCubit>().searchUsers(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: BlocBuilder<MessengerCubit, MessengerState>(
          builder: (context, state) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Cuộc trò chuyện mới',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('dm_user_search_input'),
                        controller: _controller,
                        enabled: !_opening,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.phone_outlined),
                          hintText: 'Nhập số điện thoại…',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _search(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _opening || state.searching ? null : _search,
                      child: const Text('Tìm'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (state.searching)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (state.searchError != null)
                  MaterialBanner(
                    content: Text(state.searchError!),
                    actions: [
                      TextButton(
                        onPressed: () => context
                            .read<MessengerCubit>()
                            .searchUsers(_controller.text),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  )
                else if (state.searchResults.isEmpty &&
                    _controller.text.trim().isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Không tìm thấy người dùng với số điện thoại này.',
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: state.searchResults.length,
                      itemBuilder: (context, index) {
                        final user = state.searchResults[index];
                        return ListTile(
                          key: Key('dm_user_${user.userId}'),
                          leading: CircleAvatar(
                            backgroundColor: AppColors.primarySoft,
                            backgroundImage: user.avatarUrl != null
                                ? NetworkImage(user.avatarUrl!)
                                : null,
                            onBackgroundImageError: user.avatarUrl != null
                                ? (_, _) {}
                                : null,
                            child: user.avatarUrl == null
                                ? const Icon(Icons.person_outline)
                                : null,
                          ),
                          title: Text(user.displayName),
                          trailing: const Text('Nhắn tin'),
                          onTap: _opening
                              ? null
                              : () async {
                                  setState(() => _opening = true);
                                  try {
                                    await widget.onSelectUser(user);
                                  } finally {
                                    if (mounted) {
                                      setState(() => _opening = false);
                                    }
                                  }
                                },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
