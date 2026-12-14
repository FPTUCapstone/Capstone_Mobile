import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/friends_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/friends_panel.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_composer_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_group_info_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_message_actions.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/friend_action_chip.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_avatar_image.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_card_editor.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_chat_image.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/itinerary_share_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/messaging_message_tile.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/new_chat_group_sheet.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/viet_qr_sheet.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/session_identity_helper.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';
import 'package:uuid/uuid.dart';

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
  const MessengerRoutePage({
    super.key,
    this.initialGroupId,
    this.initialThread,
    this.storage,
  });

  final int? initialGroupId;
  final ChatThreadRef? initialThread;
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
              serviceLocator<MessengerCubit>(param1: userId)..initialize(
                initialGroupId: widget.initialGroupId,
                initialThread: widget.initialThread,
              ),
          child: MessengerPage(
            userId: userId,
            userRole: role,
            initialGroupId: widget.initialGroupId,
            initialThread: widget.initialThread,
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
    this.initialThread,
  });

  final int userId;
  final UserRole? userRole;
  final String displayName;
  final int? initialGroupId;
  final ChatThreadRef? initialThread;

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
  late bool _showThreadOnlyOnMobile =
      widget.initialGroupId != null || widget.initialThread != null;
  bool _sharingLocation = false;
  int _currentSearchMatch = 0;
  final Map<int, GlobalKey> _msgKeys = {};
  Map<int, Friendship> _friendships = const {};
  bool _friendshipsLoaded = false;
  bool _friendActionBusy = false;

  FriendshipRepository? get _friendshipRepo =>
      locateOptional<FriendshipRepository>();

  MessengerCubit get _cubit => context.read<MessengerCubit>();

  bool _showScrollToBottom = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_handleStreamScroll);
    unawaited(_loadFriendships());
  }

  void _handleStreamScroll() {
    if (!_scrollController.hasClients) return;
    final farFromBottom = _scrollController.offset > 220;
    if (farFromBottom != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = farFromBottom);
    }
  }

  Future<void> _loadFriendships() async {
    final repo = _friendshipRepo;
    if (repo == null) return;
    try {
      final list = await repo.list();
      if (!mounted) return;
      setState(() {
        _friendships = {for (final f in list) f.userId: f};
        _friendshipsLoaded = true;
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
    if (repo == null || _friendActionBusy) return;
    setState(() => _friendActionBusy = true);
    try {
      await repo.update(otherUserId, action);
      await _loadFriendships();
    } catch (e) {
      if (!mounted) return;
      final msg = e is Failure ? e.message : 'Không thể cập nhật kết bạn.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _friendActionBusy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_handleStreamScroll);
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
      final preview = formatChatMessagePreview(t.lastMessage, fallback: '');
      return t.title.toLowerCase().contains(q) ||
          preview.toLowerCase().contains(q);
    }).toList();
  }

  List<ChatMessage> _filteredMessages(List<ChatMessage> all) => all;

  List<int> _computeMatchIndices(List<ChatMessage> messages) {
    final q = _messageQuery.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return [
      for (int i = 0; i < messages.length; i++)
        if (formatChatMessagePreview(
          messages[i].content,
          fallback: '',
        ).toLowerCase().contains(q))
          i,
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
        // In reversed ListView oldest (index 0) = top = maxScrollExtent,
        // newest (length - 1) = bottom = 0.
        final msgs = _cubit.state.messages;
        final fraction = msgs.length <= 1
            ? 0.0
            : 1.0 - (matchIndices[clamped] / (msgs.length - 1));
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
      useSafeArea: true,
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
              _messageSearchController.clear();
              _showMessageSearch = false;
              _currentSearchMatch = 0;
              _msgKeys.clear();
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
    _cubit.clearSelection();
    setState(() {
      _showThreadOnlyOnMobile = false;
      _messageQuery = '';
      _messageSearchController.clear();
      _showMessageSearch = false;
      _currentSearchMatch = 0;
      _msgKeys.clear();
    });
  }

  Future<void> _openConversationLocationMap(ChatThread selected) async {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    await router.push(
      AppRoutes.conversationLocationPath(
        conversationKindApiName(selected.kind),
        selected.id,
      ),
      extra: selected.title,
    );
  }

  Future<void> _shareLiveLocation(ChatThread selected) async {
    if (_sharingLocation) return;
    final repo = locateOptional<LocationShareRepository>();
    final publisher = locateOptional<GroupLocationPublisher>();
    if (repo == null || publisher == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tính năng chia sẻ vị trí hiện chưa khả dụng.'),
          ),
        );
      }
      return;
    }
    setState(() => _sharingLocation = true);
    try {
      final permitted = await publisher.ensurePermission(request: true);
      if (!permitted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Cần cấp quyền vị trí để chia sẻ vị trí trực tiếp.',
              ),
              action: SnackBarAction(
                label: 'Cài đặt',
                onPressed: () => unawaited(publisher.openSettings()),
              ),
            ),
          );
        }
        return;
      }
      final position = await publisher.currentPosition();
      await repo.share(
        conversation: selected.ref,
        latitude: position.latitude,
        longitude: position.longitude,
        clientRequestId: const Uuid().v4(),
      );
      try {
        await publisher.startConversation(selected.ref);
      } catch (_) {
        // The share card is already persisted; next refresh retries publishing.
      }
      if (mounted && !_cubit.isClosed) {
        await _cubit.refresh();
      }
    } catch (error) {
      if (mounted) {
        final msg = error is Failure
            ? error.message
            : 'Không thể chia sẻ vị trí lúc này. Vui lòng thử lại.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => _sharingLocation = false);
    }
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

    final kindHint = switch (selected.kind) {
      ChatKind.direct => 'Cuộc trò chuyện 1–1',
      ChatKind.group => 'Nhóm chuyến đi',
      ChatKind.chatGroup => 'Nhóm trò chuyện',
    };

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tiện ích đoạn chat',
                          style: Theme.of(sheetContext).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          kindHint,
                          style: Theme.of(sheetContext).textTheme.bodySmall
                              ?.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text(
                      'Đóng',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ToolSheetTile(
                key: const Key('tool_share_location'),
                icon: Icons.share_location_outlined,
                title: 'Chia sẻ vị trí trực tiếp',
                subtitle: _sharingLocation
                    ? 'Đang lấy vị trí hiện tại…'
                    : 'Gửi thẻ bản đồ cập nhật theo thời gian thực',
                highlighted: true,
                enabled: !_sharingLocation,
                onTap: _sharingLocation
                    ? null
                    : () {
                        Navigator.pop(sheetContext);
                        unawaited(_shareLiveLocation(selected));
                      },
              ),
              const SizedBox(height: 8),
              _ToolSheetTile(
                key: const Key('tool_share_itinerary'),
                icon: Icons.route_outlined,
                title: 'Chia sẻ lịch trình',
                subtitle: 'Gửi bản xem chỉ đọc cho người trong chat',
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(_openItineraryShare(selected.ref));
                },
              ),
              if (isTravelGroup) ...[
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppColors.line),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    'DÀNH RIÊNG CHO NHÓM CHUYẾN ĐI',
                    style: Theme.of(sheetContext).textTheme.labelSmall
                        ?.copyWith(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                  ),
                ),
                _ToolSheetTile(
                  key: const Key('tool_create_poll'),
                  icon: Icons.poll_outlined,
                  title: 'Tạo bình chọn',
                  subtitle:
                      'Tạo hội ý nhanh cho các thành viên trong chuyến đi',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _openComposerSheet(state, GroupComposerKind.poll);
                  },
                ),
                const SizedBox(height: 8),
                _ToolSheetTile(
                  key: const Key('tool_create_expense'),
                  icon: Icons.receipt_long_outlined,
                  title: 'Chia tiền (VietQR)',
                  enabled:
                      state.members.isNotEmpty || state.membersError != null,
                  subtitle: state.members.isNotEmpty
                      ? 'Tạo phiếu chia chi phí và mã chuyển khoản nhanh'
                      : state.membersError != null
                      ? 'Chưa tải được danh sách thành viên. Nhấn để thử lại.'
                      : 'Đang tải danh sách thành viên…',
                  onTap: state.members.isNotEmpty
                      ? () {
                          Navigator.pop(sheetContext);
                          _openComposerSheet(
                            state,
                            GroupComposerKind.splitBill,
                          );
                        }
                      : state.membersError != null
                      ? () {
                          Navigator.pop(sheetContext);
                          unawaited(_cubit.reloadMembers());
                        }
                      : null,
                ),
                if (canManage) ...[
                  const SizedBox(height: 8),
                  _ToolSheetTile(
                    key: const Key('tool_create_broadcast'),
                    icon: Icons.campaign_outlined,
                    title: 'Phát thông báo nhóm',
                    subtitle: 'Gửi thông báo quan trọng tới toàn bộ thành viên',
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _openComposerSheet(state, GroupComposerKind.broadcast);
                    },
                  ),
                  const SizedBox(height: 8),
                  _ToolSheetTile(
                    key: const Key('tool_create_roll_call'),
                    icon: Icons.how_to_reg_outlined,
                    title: 'Tạo điểm danh',
                    subtitle: 'Kiểm tra trạng thái tập trung của nhóm',
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _openComposerSheet(state, GroupComposerKind.rollCall);
                    },
                  ),
                ],
              ],
              if (hasLocation) ...[
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppColors.line),
                const SizedBox(height: 10),
                for (final entry in [
                  (
                    action: 'location',
                    label: 'Thiết lập chia sẻ vị trí',
                    subtitle: 'Bật/tắt chia sẻ vị trí của nhóm chuyến đi',
                    icon: Icons.location_on_outlined,
                  ),
                  (
                    action: 'live',
                    label: 'GPS trực tiếp chuyến đi',
                    subtitle: 'Mở bản đồ trực tiếp theo dõi hành trình',
                    icon: Icons.my_location,
                  ),
                  if (selected.hostUserId == widget.userId)
                    (
                      action: 'invite',
                      label: 'Mời thành viên',
                      subtitle: 'Chia sẻ mã mời tham gia nhóm chuyến đi',
                      icon: Icons.person_add_outlined,
                    ),
                ]) ...[
                  _ToolSheetTile(
                    key: Key('tool_${entry.action}'),
                    icon: entry.icon,
                    title: entry.label,
                    subtitle: entry.subtitle,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      unawaited(_openTravelControl(entry.action, selected));
                    },
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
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

  bool _isSameMessageCluster(
    List<ChatMessage> messages,
    int olderIndex,
    int newerIndex,
  ) {
    if (olderIndex < 0 || newerIndex >= messages.length) return false;
    final older = messages[olderIndex];
    final newer = messages[newerIndex];
    if (older.senderUserId != newer.senderUserId) return false;
    if (older.type != ChatMessageType.text ||
        newer.type != ChatMessageType.text) {
      return false;
    }
    return newer.createdAtUtc.difference(older.createdAtUtc).abs() <=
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

  String _formatThreadTime(DateTime utc) {
    final local = utc.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    if (msgDay == today) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    return '${local.day}/${local.month}';
  }

  Widget _buildDirectFriendStrip(BuildContext context, int otherUserId) {
    final f = _friendships[otherUserId];
    final isOutgoing =
        f != null &&
        f.status == FriendshipStatus.pending &&
        f.requestedByUserId == widget.userId;
    final isIncoming =
        f != null &&
        f.status == FriendshipStatus.pending &&
        f.requestedByUserId == otherUserId;
    final title = isOutgoing
        ? 'Đã gửi lời mời kết bạn'
        : isIncoming
        ? 'Người này đã gửi lời mời kết bạn'
        : 'Hai bạn chưa kết bạn trên TripMate';

    return Container(
      key: const Key('dm_friend_action_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FriendActionChip(
            otherUserId: otherUserId,
            currentUserId: widget.userId,
            friendship: f,
            busy: _friendActionBusy,
            onAction: _handleFriendAction,
          ),
        ],
      ),
    );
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

  ({String threadKey, String quote, int id})? _reply;
  final _reactionVersions = <String, int>{};

  Future<void> _openMessageActions(
    ChatThread thread,
    ChatMessage message,
  ) async {
    Map<String, dynamic> details;
    try {
      details = await chatMessageDetails(thread, message.id);
    } catch (_) {
      return;
    }
    if (!mounted || details['recalled'] == true) return;
    final content = details['content'] as String? ?? message.content;
    final editable =
        message.type == ChatMessageType.text &&
        !content.startsWith('tripmate:');
    final own = message.senderUserId == widget.userId;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (own && editable)
              ListTile(
                title: const Text('Sửa tin'),
                onTap: () => Navigator.pop(sheet, 'edit'),
              ),
            if (own)
              ListTile(
                title: const Text('Thu hồi'),
                onTap: () => Navigator.pop(sheet, 'recall'),
              ),
            ListTile(
              title: Text(details['pinned'] == true ? 'Bỏ ghim' : 'Ghim tin'),
              onTap: () => Navigator.pop(
                sheet,
                details['pinned'] == true ? 'unpin' : 'pin',
              ),
            ),
            if (editable || parseChatReply(content) != null)
              ListTile(
                title: const Text('Chuyển tiếp'),
                onTap: () => Navigator.pop(sheet, 'forward'),
              ),
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Trả lời'),
              onTap: () => Navigator.pop(sheet, 'reply'),
            ),
            Wrap(
              children: [
                for (final emoji in chatReactions)
                  TextButton(
                    onPressed: () => Navigator.pop(sheet, emoji),
                    child: Text(emoji),
                  ),
              ],
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet, 'remove'),
              child: const Text('Gỡ cảm xúc'),
            ),
          ],
        ),
      ),
    );
    if (!mounted ||
        action == null ||
        _cubit.state.selected?.key != thread.key) {
      return;
    }
    if (action == 'reply') {
      final body = parseChatReply(message.content)?.body ?? message.content;
      setState(
        () => _reply = (
          threadKey: thread.key,
          id: message.id,
          quote: formatChatMessagePreview(body),
        ),
      );
      return;
    }
    try {
      if (action == 'forward') {
        final friends =
            await _friendshipRepo?.list().catchError(
              (Object _) => <Friendship>[],
            ) ??
            [];
        if (!mounted || _cubit.state.selected?.key != thread.key) return;
        final destinations = _cubit.state.threads
            .where(
              (item) =>
                  item.key != thread.key &&
                  !item.isReadOnly &&
                  (thread.otherUserId == null ||
                      item.otherUserId != thread.otherUserId),
            )
            .toList();
        final extraFriends = friends.where(
          (friend) =>
              friend.status == FriendshipStatus.accepted &&
              friend.userId != thread.otherUserId &&
              !destinations.any((item) => item.otherUserId == friend.userId),
        );
        final recipient =
            await showModalBottomSheet<({ChatThread? thread, int? userId})>(
              context: context,
              builder: (sheet) => SafeArea(
                child: ListView(
                  children: [
                    const ListTile(title: Text('Chuyển tiếp đến')),
                    if (destinations.isEmpty && extraFriends.isEmpty)
                      const ListTile(title: Text('Chưa có người nhận phù hợp')),
                    for (final item in destinations)
                      ListTile(
                        title: Text(item.title),
                        onTap: () =>
                            Navigator.pop(sheet, (thread: item, userId: null)),
                      ),
                    for (final friend in extraFriends)
                      ListTile(
                        title: Text(friend.displayName),
                        onTap: () => Navigator.pop(sheet, (
                          thread: null,
                          userId: friend.userId,
                        )),
                      ),
                  ],
                ),
              ),
            );
        if (recipient == null ||
            !mounted ||
            _cubit.state.selected?.key != thread.key) {
          return;
        }
        final destination =
            recipient.thread ?? await _cubit.openDirect(recipient.userId!);
        if (destination == null || !mounted || destination.key == thread.key) {
          return;
        }
        if (!await _cubit.forwardText(
          destination,
          parseChatReply(content)?.body ?? content,
        )) {
          throw StateError('Forward failed');
        }
      } else if (action == 'edit' || action == 'recall') {
        var draft = content;
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(
              action == 'edit' ? 'Sửa tin nhắn' : 'Thu hồi tin nhắn?',
            ),
            content: action == 'edit'
                ? TextFormField(
                    initialValue: content,
                    maxLength: 4000,
                    maxLines: 4,
                    onChanged: (value) => draft = value,
                  )
                : const Text(
                    'Tin sẽ được đánh dấu đã thu hồi trong cuộc trò chuyện.',
                  ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Xác nhận'),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
        await updateChatMessage(
          thread,
          message.id,
          action,
          action == 'edit' ? draft : null,
        );
      } else if (action == 'pin' || action == 'unpin') {
        await updateChatMessage(thread, message.id, action);
      } else {
        await setChatReaction(
          thread,
          message.id,
          action == 'remove' ? null : action,
        );
      }
      if (mounted) {
        final key = '${thread.key}:${message.id}';
        setState(
          () => _reactionVersions[key] = (_reactionVersions[key] ?? 0) + 1,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thực hiện được thao tác.')),
        );
      }
    }
  }

  Future<void> _sendTextDraft() async {
    final text = _draftController.text;
    final reply = _reply;
    final quote = reply != null && reply.threadKey == _cubit.state.selected?.key
        ? 'tripmate:reply:${reply.id}\n'
        : '';
    if (text.trim().isEmpty || quote.length + text.trim().length > 4000) return;
    final ok = await _cubit.send(ChatMessageType.text, '$quote${text.trim()}');
    if (ok && mounted) {
      _draftController.clear();
      if (_reply == reply) setState(() => _reply = null);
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
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppColors.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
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
                        for (final item in [
                          (_ThreadFilter.all, 'Tất cả', 0),
                          (
                            _ThreadFilter.unread,
                            'Chưa đọc',
                            state.threads
                                .where((t) => t.unreadCount > 0)
                                .length,
                          ),
                          (_ThreadFilter.group, 'Nhóm', 0),
                          (_ThreadFilter.direct, 'Riêng tư', 0),
                        ]) ...[
                          ChoiceChip(
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(item.$2),
                                if (item.$3 > 0) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    '(${item.$3})',
                                    style: TextStyle(
                                      color: _filter == item.$1
                                          ? AppColors.primary
                                          : AppColors.muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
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
                ? const _ThreadListSkeleton()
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
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            itemCount:
                                threads.length + (state.hasMoreThreads ? 1 : 0),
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
                              final selected =
                                  isSplitView && state.selected?.key == t.key;
                              final hasUnread = t.unreadCount > 0;
                              final preview = formatChatMessagePreview(
                                t.lastMessage,
                              );
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: ListTile(
                                  key: Key('thread_${t.key}'),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: const BorderSide(
                                      color: AppColors.line,
                                    ),
                                  ),
                                  tileColor: selected
                                      ? AppColors.primarySoft
                                      : AppColors.cardBackground,
                                  selected: selected,
                                  leading: GroupAvatarCircle(
                                    avatarUrl: t.avatarUrl,
                                    radius: 24,
                                    isDirect: t.kind == ChatKind.direct,
                                  ),
                                  title: Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: hasUnread
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '$preview${t.isReadOnly ? ' · Đã đóng' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: hasUnread
                                          ? AppColors.ink
                                          : AppColors.muted,
                                      fontWeight: hasUnread
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (t.lastMessageAtUtc != null)
                                        Text(
                                          _formatThreadTime(
                                            t.lastMessageAtUtc!,
                                          ),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: hasUnread
                                                ? const Color(0xFFD92D20)
                                                : AppColors.muted,
                                            fontWeight: hasUnread
                                                ? FontWeight.w700
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      if (hasUnread) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          key: Key('unread_badge_${t.key}'),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFD92D20),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Text(
                                            t.unreadCount > 99
                                                ? '99+'
                                                : '${t.unreadCount}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  onTap: () {
                                    unawaited(_cubit.select(t));
                                    setState(() {
                                      _showThreadOnlyOnMobile = true;
                                      _messageQuery = '';
                                      _messageSearchController.clear();
                                      _showMessageSearch = false;
                                      _currentSearchMatch = 0;
                                      _msgKeys.clear();
                                    });
                                  },
                                ),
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
            ? Row(
                children: [
                  GroupAvatarCircle(avatarUrl: selected.avatarUrl, radius: 17),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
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
                          if (widget.userRole != UserRole.tourOperator)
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
                            )
                          else
                            Text(
                              '$memberCount thành viên',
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
                  ),
                ],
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
                child: Row(
                  children: [
                    GroupAvatarCircle(
                      avatarUrl: selected.avatarUrl,
                      radius: 17,
                      isDirect: selected.kind == ChatKind.direct,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selected.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  selected.kind != ChatKind.direct
                                      ? '$memberCount thành viên · ${selected.kind == ChatKind.group ? 'Nhóm chuyến đi' : 'Nhóm trò chuyện'}'
                                      : 'Tin nhắn riêng 1–1',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: selected.kind == ChatKind.chatGroup
                                        ? AppColors.primary
                                        : AppColors.muted,
                                    fontWeight:
                                        selected.kind == ChatKind.chatGroup
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (selected.kind == ChatKind.chatGroup) ...[
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.chevron_right,
                                  size: 15,
                                  color: AppColors.primary,
                                ),
                              ],
                            ],
                          ),
                        ],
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
          if (selected.kind == ChatKind.chatGroup)
            IconButton(
              key: const Key('open_chat_group_info_button'),
              tooltip: 'Thông tin nhóm trò chuyện',
              icon: const Icon(Icons.info_outline),
              onPressed: state.accessRevoked
                  ? null
                  : () => unawaited(_openMembers(selected)),
            ),
          IconButton(
            tooltip: 'Tin đã ghim',
            icon: const Icon(Icons.push_pin_outlined),
            onPressed: () async {
              try {
                final items = await pinnedChatMessages(selected);
                if (!mounted) return;
                await showModalBottomSheet<void>(
                  context: context,
                  builder: (sheet) => SafeArea(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        const ListTile(title: Text('Tin đã ghim')),
                        if (items.isEmpty)
                          const ListTile(title: Text('Chưa có tin đã ghim')),
                        for (final item in items)
                          ListTile(
                            title: Text(
                              formatChatMessagePreview(
                                item['content'] as String?,
                              ),
                            ),
                            subtitle: Text(item['senderName'] as String? ?? ''),
                            onTap: () {
                              Navigator.pop(sheet);
                              final target =
                                  _msgKeys[item['id']]?.currentContext;
                              if (target != null) {
                                unawaited(
                                  Scrollable.ensureVisible(
                                    target,
                                    alignment: .5,
                                  ),
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                );
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Không tải được tin đã ghim.'),
                    ),
                  );
                }
              }
            },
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
          if (selected.kind == ChatKind.direct &&
              selected.otherUserId != null &&
              _friendshipRepo != null &&
              _friendshipsLoaded &&
              _friendships[selected.otherUserId!]?.status !=
                  FriendshipStatus.accepted)
            _buildDirectFriendStrip(context, selected.otherUserId!),
          if (selected.kind == ChatKind.group)
            InkWell(
              key: const Key('important_messages_button'),
              onTap: state.accessRevoked ? null : _openImportant,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardBackground,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Text(
                        'Ghim',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _importantPreview(state),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ],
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
            child: Stack(
              children: [
                Positioned.fill(
                  child: state.loadingMessages && state.messages.isEmpty
                      ? const _MessageStreamSkeleton()
                      : messages.isEmpty
                      ? const Center(
                          child: Text(
                            'Chưa có tin nhắn. Hãy bắt đầu cuộc trò chuyện.',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        )
                      : Builder(
                          builder: (context) {
                            final lastReadIdx = selected.kind == ChatKind.direct
                                ? _lastReadMessageIndex(messages)
                                : -1;
                            final matchIndices = _computeMatchIndices(messages);
                            final safeMatchIdx = matchIndices.isEmpty
                                ? -1
                                : _currentSearchMatch.clamp(
                                    0,
                                    matchIndices.length - 1,
                                  );
                            final memberAvatars = <int, String?>{
                              for (final m in state.members)
                                m.userId: m.avatarUrl,
                            };
                            return ListView.builder(
                              controller: _scrollController,
                              reverse: true,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount:
                                  messages.length + (state.hasOlder ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (state.hasOlder &&
                                    index == messages.length) {
                                  return Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Center(
                                      child: OutlinedButton(
                                        onPressed: state.loadingOlder
                                            ? null
                                            : () =>
                                                  unawaited(_cubit.loadOlder()),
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
                                final showReceipt =
                                    selected.kind == ChatKind.direct &&
                                    msgIndex == lastReadIdx;
                                final showSep = _showTimeSeparator(
                                  messages,
                                  msgIndex,
                                );
                                final isFirstInCluster =
                                    showSep ||
                                    !_isSameMessageCluster(
                                      messages,
                                      msgIndex - 1,
                                      msgIndex,
                                    );
                                final nextHasSep =
                                    msgIndex + 1 < messages.length &&
                                    _showTimeSeparator(messages, msgIndex + 1);
                                final isLastInCluster =
                                    nextHasSep ||
                                    !_isSameMessageCluster(
                                      messages,
                                      msgIndex,
                                      msgIndex + 1,
                                    );
                                final isIncomingText =
                                    msg.senderUserId != widget.userId &&
                                    msg.type == ChatMessageType.text;
                                final senderAvatarUrl =
                                    selected.kind == ChatKind.direct
                                    ? selected.avatarUrl
                                    : memberAvatars[msg.senderUserId];
                                final tileKey = _msgKeys[msg.id] ??=
                                    GlobalKey();
                                final isActiveMatch =
                                    safeMatchIdx >= 0 &&
                                    matchIndices[safeMatchIdx] == msgIndex;
                                return Column(
                                  key: tileKey,
                                  children: [
                                    if (showSep)
                                      _buildSeparator(
                                        context,
                                        msg.createdAtUtc,
                                      ),
                                    GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onLongPress: cannotSend
                                          ? null
                                          : () => _openMessageActions(
                                              selected,
                                              msg,
                                            ),
                                      child: ChatMessageContext(
                                        key: ValueKey(
                                          '${selected.key}:${msg.id}:${_reactionVersions['${selected.key}:${msg.id}'] ?? 0}',
                                        ),
                                        thread: selected,
                                        id: msg.id,
                                        content: msg.content,
                                        own: msg.senderUserId == widget.userId,
                                        onJump: (id) {
                                          final target =
                                              _msgKeys[id]?.currentContext;
                                          if (target != null) {
                                            unawaited(
                                              Scrollable.ensureVisible(
                                                target,
                                                alignment: .5,
                                                duration: const Duration(
                                                  milliseconds: 250,
                                                ),
                                              ),
                                            );
                                            return true;
                                          }
                                          final idx = messages.indexWhere(
                                            (item) => item.id == id,
                                          );
                                          if (idx < 0 ||
                                              !_scrollController.hasClients) {
                                            return false;
                                          }
                                          final fraction = messages.length <= 1
                                              ? 0.0
                                              : 1.0 -
                                                    (idx /
                                                        (messages.length - 1));
                                          unawaited(
                                            _scrollController.animateTo(
                                              _scrollController
                                                      .position
                                                      .maxScrollExtent *
                                                  fraction,
                                              duration: const Duration(
                                                milliseconds: 300,
                                              ),
                                              curve: Curves.easeInOut,
                                            ),
                                          );
                                          return true;
                                        },
                                        child: (reactions, details) =>
                                            MessagingMessageTile(
                                              reactions: reactions,
                                              presentation: details,
                                              onActions: cannotSend
                                                  ? null
                                                  : () => _openMessageActions(
                                                      selected,
                                                      msg,
                                                    ),
                                              message: msg,
                                              onEdit: _openCardEditor,
                                              onVoters: _openVoters,
                                              onOpenLocationMap: () => unawaited(
                                                _openConversationLocationMap(
                                                  selected,
                                                ),
                                              ),
                                              thread: selected,
                                              userId: widget.userId,
                                              busy: state.busy || state.blocked,
                                              showReadReceiptAvatar:
                                                  showReceipt,
                                              otherAvatarUrl:
                                                  selected.avatarUrl,
                                              senderAvatarUrl: senderAvatarUrl,
                                              showSenderName: isFirstInCluster,
                                              showSenderAvatar:
                                                  isIncomingText &&
                                                  isLastInCluster,
                                              reserveSenderAvatarSpace:
                                                  isIncomingText,
                                              isFirstInCluster:
                                                  isFirstInCluster,
                                              isLastInCluster: isLastInCluster,
                                              searchQuery: _messageQuery.trim(),
                                              isActiveSearchMatch:
                                                  isActiveMatch,
                                              onOpenQr: (m) => _openVietQrSheet(
                                                m,
                                                selected.isReadOnly,
                                              ),
                                              onInteract: (action, optionIndex) async {
                                                final ok = await _cubit
                                                    .interact(
                                                      msg,
                                                      action,
                                                      optionIndex: optionIndex,
                                                      isPaid:
                                                          action ==
                                                              ChatInteraction
                                                                  .togglePayment
                                                          ? true
                                                          : null,
                                                    );
                                                if (ok) return null;
                                                return _cubit.state.error ??
                                                    'Không thể hoàn tất thao tác.';
                                              },
                                            ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                ),
                if (_showScrollToBottom)
                  Positioned(
                    right: 14,
                    bottom: 12,
                    child: Material(
                      color: AppColors.cardBackground,
                      elevation: 3,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: const BorderSide(color: AppColors.line),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          if (_scrollController.hasClients) {
                            unawaited(
                              _scrollController.animateTo(
                                0,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              ),
                            );
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(
                                Icons.arrow_downward,
                                size: 15,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Xuống cuối',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_reply?.threadKey == selected.key)
                      Container(
                        key: const Key('reply_preview_bar'),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                          border: Border(
                            left: BorderSide(
                              color: AppColors.primary,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Đang trả lời',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  Text(
                                    _reply!.quote.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Bỏ trích dẫn',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _reply = null),
                              icon: const Icon(
                                Icons.close,
                                size: 18,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ChatImageDraft(
                      key: ValueKey(selected.key),
                      thread: selected,
                      disabled:
                          cannotSend || state.busy || state.loadingMessages,
                      send: (content) async {
                        if (!mounted ||
                            _cubit.state.selected?.key != selected.key) {
                          return false;
                        }
                        return _cubit.send(ChatMessageType.text, content);
                      },
                      composer: (pickImage, imageCount, sendImages) => Row(
                        children: [
                          IconButton(
                            key: const Key('fixed_chat_tools_button'),
                            tooltip: 'Thêm tiện ích',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 38,
                              height: 38,
                            ),
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.primarySoft,
                              foregroundColor: AppColors.primary,
                            ),
                            onPressed:
                                cannotSend ||
                                    state.busy ||
                                    state.loadingMessages
                                ? null
                                : () => _openToolsMenu(state),
                            icon: const Icon(Icons.add),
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
                              decoration: InputDecoration(
                                hintText: 'Nhập tin nhắn...',
                                counterText: '',
                                isDense: true,
                                filled: true,
                                fillColor: AppColors.surface,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: const BorderSide(
                                    color: AppColors.line,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: const BorderSide(
                                    color: AppColors.line,
                                  ),
                                ),
                              ),
                              onChanged: _cubit.setDraft,
                            ),
                          ),
                          IconButton(
                            key: const Key('composer_share_location_button'),
                            tooltip: 'Chia sẻ vị trí',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.share_location_outlined),
                            color: AppColors.primary,
                            onPressed:
                                cannotSend ||
                                    state.busy ||
                                    state.loadingMessages ||
                                    _sharingLocation
                                ? null
                                : () => unawaited(_shareLiveLocation(selected)),
                          ),
                          IconButton(
                            tooltip: 'Chọn ảnh',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.image_outlined),
                            color: AppColors.primary,
                            onPressed: pickImage,
                          ),
                          IconButton.filled(
                            key: const Key('chat_send_button'),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 38,
                              height: 38,
                            ),
                            tooltip: imageCount > 0
                                ? 'Gửi ảnh'
                                : 'Gửi tin nhắn',
                            onPressed: imageCount > 0
                                ? sendImages
                                : cannotSend ||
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
  bool _hasSearched = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    setState(() => _hasSearched = true);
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Cuộc trò chuyện mới',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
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
                else if (_hasSearched &&
                    state.searchResults.isEmpty &&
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
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (locateOptional<FriendshipRepository>() !=
                                  null)
                                _InlineSearchFriendButton(userId: user.userId),
                              const SizedBox(width: 6),
                              const Text(
                                'Nhắn tin',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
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

class _ToolSheetTile extends StatelessWidget {
  const _ToolSheetTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.highlighted = false,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool highlighted;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = highlighted ? AppColors.primarySoft : AppColors.surface;
    final titleColor = highlighted ? AppColors.primary : AppColors.ink;

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: highlighted
              ? BorderSide.none
              : const BorderSide(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: highlighted
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.muted),
                        ),
                      ],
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
}

class _InlineSearchFriendButton extends StatefulWidget {
  const _InlineSearchFriendButton({required this.userId});

  final int userId;

  @override
  State<_InlineSearchFriendButton> createState() =>
      _InlineSearchFriendButtonState();
}

class _InlineSearchFriendButtonState extends State<_InlineSearchFriendButton> {
  Friendship? _friendship;
  bool _loaded = false;
  bool _busy = false;

  FriendshipRepository? get _repo => locateOptional<FriendshipRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final list = await repo.list();
      if (!mounted) return;
      Friendship? match;
      for (final f in list) {
        if (f.userId == widget.userId) {
          match = f;
          break;
        }
      }
      setState(() {
        _friendship = match;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _update(FriendshipAction action) async {
    final repo = _repo;
    if (repo == null || _busy) return;
    setState(() => _busy = true);
    try {
      await repo.update(widget.userId, action);
      await _load();
    } catch (e) {
      if (!mounted) return;
      final msg = e is Failure ? e.message : 'Không thể cập nhật kết bạn.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final f = _friendship;
    if (f != null && f.status == FriendshipStatus.accepted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(8),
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
    if (f != null && f.status == FriendshipStatus.pending) {
      final isIncoming = f.requestedByUserId == widget.userId;
      return OutlinedButton(
        onPressed: _busy
            ? null
            : () => _update(
                isIncoming ? FriendshipAction.accept : FriendshipAction.cancel,
              ),
        style: OutlinedButton.styleFrom(
          foregroundColor: isIncoming ? AppColors.primary : AppColors.muted,
          side: const BorderSide(color: AppColors.line),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(
          isIncoming ? 'Chấp nhận' : 'Hủy lời mời',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      );
    }
    return FilledButton(
      onPressed: _busy ? null : () => _update(FriendshipAction.request),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: const Text(
        'Kết bạn',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _ThreadListSkeleton extends StatelessWidget {
  const _ThreadListSkeleton();

  @override
  Widget build(BuildContext context) {
    final base = context.tmColors.shimmerBase;
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: 5,
      itemBuilder: (_, _) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: base, shape: BoxShape.circle),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 130,
                      height: 13,
                      decoration: BoxDecoration(
                        color: base,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 200,
                      height: 11,
                      decoration: BoxDecoration(
                        color: base,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageStreamSkeleton extends StatelessWidget {
  const _MessageStreamSkeleton();

  @override
  Widget build(BuildContext context) {
    final base = context.tmColors.shimmerBase;
    Widget bubble({required bool mine, required double width, double h = 38}) =>
        Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: width,
            height: h,
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        bubble(mine: false, width: 210),
        bubble(mine: false, width: 160),
        bubble(mine: true, width: 190),
        bubble(mine: false, width: 230, h: 68),
        bubble(mine: true, width: 140),
      ],
    );
  }
}
