import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/travel_group_details_route_args.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_avatar_image.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_travel_group_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_travel_group_state.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_button.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_page_scaffold.dart';
import 'package:trip_mate_mobile/shared/widgets/app_section_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_text_field.dart';

/// Page for UC-17 Create Travel Group.
///
/// Input: [CreateTravelGroupCubit] provided by router via BlocProvider.
/// Output: shows MSG54 and opens the newly created travel group on success.
class CreateTravelGroupPage extends StatefulWidget {
  const CreateTravelGroupPage({
    super.key,
    required this.itineraryId,
    required this.itineraryTitle,
    this.destination,
    this.dateRange,
    this.friendshipRepository,
  });

  final int itineraryId;
  final String itineraryTitle;
  final String? destination;
  final String? dateRange;
  final FriendshipRepository? friendshipRepository;

  @override
  State<CreateTravelGroupPage> createState() => _CreateTravelGroupPageState();
}

class _CreateTravelGroupPageState extends State<CreateTravelGroupPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  late final TextEditingController _itineraryController;
  String? _nameError;
  String? _itineraryError;
  String? _friendsError;
  ({Uint8List bytes, String base64})? _avatar;
  String? _avatarError;
  List<Friendship> _friends = const [];
  final Set<int> _selectedFriendIds = <int>{};
  bool _loadingFriends = false;
  String? _friendsLoadError;
  String _friendQuery = '';

  FriendshipRepository? get _friendshipRepo =>
      widget.friendshipRepository ?? locateOptional<FriendshipRepository>();

  @override
  void initState() {
    super.initState();
    _itineraryController = TextEditingController(text: widget.itineraryTitle);
    _nameController.addListener(() {
      if (_nameError != null) {
        setState(() => _nameError = null);
      }
    });
    unawaited(_loadFriends());
  }

  Future<void> _loadFriends() async {
    final repo = _friendshipRepo;
    if (repo == null) return;
    setState(() {
      _loadingFriends = true;
      _friendsLoadError = null;
    });
    try {
      final list = await repo.list();
      if (!mounted) return;
      final accepted =
          list.where((f) => f.status == FriendshipStatus.accepted).toList()
            ..sort((a, b) => a.displayName.compareTo(b.displayName));
      setState(() {
        _friends = accepted;
        _loadingFriends = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingFriends = false;
        _friendsLoadError = error is Failure
            ? error.message
            : 'Không thể tải danh sách bạn bè.';
      });
    }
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

  Future<void> _handleGroupCreated(
    BuildContext context,
    TravelGroup createdGroup,
  ) async {
    final router = GoRouter.maybeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final c = context.tmColors;
    var resolvedGroup = createdGroup;
    final pickedAvatar = _avatar;
    if (pickedAvatar != null) {
      try {
        final uploadedUrl = await uploadGroupAvatarBase64(
          kind: ChatKind.group,
          groupId: createdGroup.id,
          base64: pickedAvatar.base64,
        );
        if (uploadedUrl != null) {
          GroupAvatarCircle.seedCache(uploadedUrl, pickedAvatar.bytes);
          resolvedGroup = TravelGroup(
            id: createdGroup.id,
            name: createdGroup.name,
            inviteCode: createdGroup.inviteCode,
            itineraryId: createdGroup.itineraryId,
            avatarUrl: uploadedUrl,
          );
        }
      } catch (error) {
        if (mounted) {
          final msg = error is Failure
              ? error.message
              : 'Đã tạo nhóm nhưng chưa tải lên được ảnh đại diện.';
          messenger.showSnackBar(SnackBar(content: Text(msg)));
        }
      }
    }
    if (!context.mounted || router == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Tạo nhóm du lịch thành công! Bạn là Trưởng nhóm.'),
        backgroundColor: c.success,
        duration: const Duration(seconds: 3),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!context.mounted) return;
    unawaited(
      router.pushReplacementNamed(
        AppRouteNames.travelGroupDetails,
        pathParameters: {'groupId': resolvedGroup.id.toString()},
        extra: TravelGroupDetailsRouteArgs(group: resolvedGroup, isHost: true),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _itineraryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return BlocConsumer<CreateTravelGroupCubit, CreateTravelGroupState>(
      listener: (context, state) {
        switch (state.status) {
          case CreateTravelGroupStatus.validationFailure:
            final error = state.errorMessage;
            if (error == 'Vui lòng chọn một lịch trình.') {
              setState(() {
                _itineraryError = error;
                _nameError = null;
                _friendsError = null;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(error ?? 'Vui lòng chọn một lịch trình.'),
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
              );
            } else if (error != null && error.contains('bạn bè')) {
              setState(() {
                _friendsError = error;
                _nameError = null;
                _itineraryError = null;
              });
            } else {
              setState(() {
                _nameError = error;
                _itineraryError = null;
                _friendsError = null;
              });
            }
            _formKey.currentState?.validate();
          case CreateTravelGroupStatus.initial:
            break;
          case CreateTravelGroupStatus.success:
            setState(() {
              _nameError = null;
              _itineraryError = null;
              _friendsError = null;
            });
            final group = state.result;
            if (group != null) {
              unawaited(_handleGroupCreated(context, group));
            }
          case CreateTravelGroupStatus.failure:
            setState(() {
              _nameError = null;
              _itineraryError = null;
            });
          case CreateTravelGroupStatus.submitting:
            setState(() {
              _nameError = null;
              _itineraryError = null;
              _friendsError = null;
            });
        }
      },
      builder: (context, state) {
        final isSubmitting = state.status == CreateTravelGroupStatus.submitting;
        final isSuccess = state.status == CreateTravelGroupStatus.success;
        final isDisabled = isSubmitting || isSuccess;

        final hasMeta =
            (widget.destination != null && widget.destination!.isNotEmpty) ||
            (widget.dateRange != null && widget.dateRange!.isNotEmpty);

        return Stack(
          children: [
            AppPageScaffold(
              title: 'Tạo nhóm du lịch',
              content: [
                if (state.status == CreateTravelGroupStatus.failure) ...[
                  AppAlert(
                    message:
                        state.errorMessage ??
                        'TripMate tạm thời không thể xử lý yêu cầu của bạn. Vui lòng kiểm tra kết nối mạng và thử lại.',
                    type: AppAlertType.error,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (isSuccess) ...[
                  const AppAlert(
                    message: 'Tạo nhóm du lịch thành công! Bạn là Trưởng nhóm.',
                    type: AppAlertType.success,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (hasMeta) ...[
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: c.tealSoftContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.map_outlined,
                                size: 18,
                                color: c.brandTeal,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                widget.itineraryTitle,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: c.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (widget.destination != null &&
                            widget.destination!.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: c.textMuted,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  widget.destination!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: c.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (widget.dateRange != null &&
                            widget.dateRange!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 15,
                                color: c.textMuted,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                widget.dateRange!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppSectionCard(
                  title: 'Thông tin nhóm',
                  icon: Icons.groups_outlined,
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: c.tealSoftContainer,
                              backgroundImage: _avatar != null
                                  ? MemoryImage(_avatar!.bytes)
                                  : null,
                              child: _avatar == null
                                  ? Icon(
                                      Icons.groups_outlined,
                                      color: c.brandTeal,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  OutlinedButton.icon(
                                    key: const Key(
                                      'travel_group_pick_avatar_button',
                                    ),
                                    onPressed: isDisabled ? null : _pickAvatar,
                                    icon: const Icon(
                                      Icons.photo_camera_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _avatar == null
                                          ? 'Chọn ảnh nhóm'
                                          : 'Đổi ảnh nhóm',
                                    ),
                                  ),
                                  if (_avatar != null)
                                    TextButton(
                                      onPressed: isDisabled
                                          ? null
                                          : () =>
                                                setState(() => _avatar = null),
                                      child: const Text('Bỏ ảnh'),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_avatarError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _avatarError!,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          label: 'Tên nhóm',
                          controller: _nameController,
                          enabled: !isDisabled,
                          validator: (val) {
                            if (_nameError != null) return _nameError;
                            if (val == null || val.trim().isEmpty) {
                              return 'Trường này là bắt buộc.';
                            }
                            if (val.trim().length > 150) {
                              return 'Tên nhóm không được vượt quá 150 ký tự.';
                            }
                            return null;
                          },
                          helperText: 'Tối đa 150 ký tự',
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          label: 'Lịch trình',
                          controller: _itineraryController,
                          enabled: !isDisabled,
                          readOnly: true,
                          validator: (_) => _itineraryError,
                          helperText: 'Lịch trình hợp lệ đã chọn',
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: c.tealSoftContainer,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: c.brandTeal.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.stars_rounded,
                                size: 18,
                                color: c.brandTeal,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  'Bạn sẽ trở thành Trưởng nhóm của nhóm du lịch này.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: c.brandTeal,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppSectionCard(
                  title: 'Mời bạn bè (${_selectedFriendIds.length})',
                  icon: Icons.person_add_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Cần mời ít nhất 1 bạn bè để tạo nhóm du lịch.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_loadingFriends)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: LinearProgressIndicator(),
                        )
                      else if (_friendsLoadError != null)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _friendsLoadError!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: isDisabled ? null : _loadFriends,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        )
                      else if (_friends.isEmpty)
                        Text(
                          'Bạn chưa có bạn bè nào. Hãy kết bạn trong mục Tin nhắn trước khi tạo nhóm du lịch.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textSecondary,
                          ),
                        )
                      else ...[
                        if (_friends.length > 5) ...[
                          TextField(
                            onChanged: (v) =>
                                setState(() => _friendQuery = v.trim()),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'Tìm bạn theo tên...',
                              prefixIcon: Icon(Icons.search, size: 18),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        for (final friend in _friends.where(
                          (f) =>
                              _friendQuery.isEmpty ||
                              f.displayName.toLowerCase().contains(
                                _friendQuery.toLowerCase(),
                              ),
                        ))
                          Material(
                            type: MaterialType.transparency,
                            child: CheckboxListTile(
                              key: Key('travel_group_friend_${friend.userId}'),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              value: _selectedFriendIds.contains(friend.userId),
                              onChanged: isDisabled
                                  ? null
                                  : (checked) {
                                      setState(() {
                                        if (checked == true) {
                                          _selectedFriendIds.add(friend.userId);
                                        } else {
                                          _selectedFriendIds.remove(
                                            friend.userId,
                                          );
                                        }
                                        if (_selectedFriendIds.isNotEmpty) {
                                          _friendsError = null;
                                        }
                                      });
                                    },
                              secondary: GroupAvatarCircle(
                                avatarUrl: friend.avatarUrl,
                                radius: 18,
                                isDirect: true,
                              ),
                              title: Text(
                                friend.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                      if (_friendsError != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          _friendsError!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Tạo nhóm',
                  onPressed: isDisabled
                      ? null
                      : () {
                          if (_formKey.currentState?.validate() ?? false) {
                            context.read<CreateTravelGroupCubit>().submit(
                              name: _nameController.text,
                              itineraryId: widget.itineraryId,
                              memberUserIds: _selectedFriendIds.toList(),
                            );
                          }
                        },
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  key: const Key('cancel_button'),
                  onPressed: isDisabled
                      ? null
                      : () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go(AppRoutes.traveler);
                          }
                        },
                  child: const Text('Hủy'),
                ),
              ],
            ),
            if (isSubmitting)
              ColoredBox(
                color: Colors.black26,
                child: Center(
                  child: CircularProgressIndicator(color: c.brandTeal),
                ),
              ),
          ],
        );
      },
    );
  }
}
