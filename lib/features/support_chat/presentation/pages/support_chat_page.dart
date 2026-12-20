import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/support_chat/domain/entities/support_chat.dart';
import 'package:trip_mate_mobile/features/support_chat/presentation/cubit/support_chat_cubit.dart';
import 'package:trip_mate_mobile/features/support_chat/presentation/support_chat_navigation.dart';

class SupportChatPage extends StatefulWidget {
  const SupportChatPage({super.key});

  @override
  State<SupportChatPage> createState() => _SupportChatPageState();
}

class _SupportChatPageState extends State<SupportChatPage> {
  final _message = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _message.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final cubit = context.read<SupportChatCubit>();
    if (cubit.state.loading || _message.text.trim().isEmpty) return;
    final text = _message.text;
    unawaited(cubit.send(text));
    if (text.length <= 2000) _message.clear();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      unawaited(
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  void _performAction(SupportChatAction action) {
    final cubit = context.read<SupportChatCubit>();
    if (cubit.state.loading || !cubit.hasAction(action)) return;
    if (action.type == SupportChatActionType.selectContext) {
      unawaited(cubit.performAction(action));
      return;
    }
    final location = SupportChatNavigation.locationFor(action.url ?? '');
    if (location == null) return;
    FocusScope.of(context).unfocus();
    context.push(location);
  }

  static const _starterPrompts = [
    (
      label: '📸 Ảnh địa điểm Đà Nẵng',
      prompt: 'Gợi ý giúp mình vài địa điểm check-in đẹp ở Đà Nẵng',
    ),
    (
      label: '🗺️ Tour nổi bật',
      prompt: 'Tìm giúp mình các tour nổi bật hiện nay',
    ),
  ];

  bool _isPoiImageAction(SupportChatAction action) =>
      action.type == SupportChatActionType.navigate &&
      action.imageUrl != null &&
      action.imageUrl!.trim().isNotEmpty &&
      SupportChatNavigation.locationFor(action.url ?? '') != null;

  Widget? _actionButton(SupportChatAction action, SupportChatState state) {
    final location = action.type == SupportChatActionType.navigate
        ? SupportChatNavigation.locationFor(action.url ?? '')
        : null;
    if (action.type == SupportChatActionType.navigate && location == null) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, left: 36),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: AppColors.cardBackground,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            minimumSize: const Size.fromHeight(52),
            side: const BorderSide(color: AppColors.line),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: state.loading ? null : () => _performAction(action),
          child: Semantics(
            label: action.label,
            hint: action.description,
            excludeSemantics: true,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        action.label,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      if (action.description case final description?)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xxs),
                          child: Text(
                            description,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.muted,
                                  height: 1.45,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  action.type == SupportChatActionType.navigate
                      ? Icons.arrow_forward_rounded
                      : Icons.chat_bubble_outline_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _poiImagePlaceholder() => const ColoredBox(
    color: AppColors.primarySoft,
    child: Center(
      child: Icon(Icons.image_outlined, size: 28, color: AppColors.primary),
    ),
  );

  Widget _poiImageBox(String imageUrl, {required double height}) => SizedBox(
    width: double.infinity,
    height: height,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          imageUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _poiImagePlaceholder(),
        ),
        Positioned(
          top: 8,
          left: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'Địa điểm',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _featuredPoiCard(SupportChatAction action, SupportChatState state) =>
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs, left: 36),
        child: Material(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: state.loading ? null : () => _performAction(action),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.line),
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                label: action.label,
                button: true,
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _poiImageBox(action.imageUrl!, height: 124),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  action.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                        height: 1.3,
                                      ),
                                ),
                                if (action.description case final desc?)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      desc,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: AppColors.muted,
                                            fontSize: 12,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Xem →',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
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
          ),
        ),
      );

  Widget _poiCarousel(
    List<SupportChatAction> actions,
    SupportChatState state,
  ) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs, left: 36),
    child: SizedBox(
      height: 204,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: actions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final action = actions[index];
          return SizedBox(
            width: 204,
            child: Material(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: state.loading ? null : () => _performAction(action),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.line),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Semantics(
                    label: action.label,
                    button: true,
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _poiImageBox(action.imageUrl!, height: 104),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      action.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.ink,
                                            height: 1.25,
                                          ),
                                    ),
                                    if (action.description case final desc?)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          desc,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const Text(
                                  'Xem địa điểm →',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _utilityPillChips(
    List<SupportChatAction> actions,
    SupportChatState state,
  ) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs, left: 36),
    child: Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final action in actions)
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: state.loading ? null : () => _performAction(action),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFC5D9CE)),
              ),
              child: Semantics(
                label: action.label,
                button: true,
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        action.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );

  static String? _expectedPairedUrl(SupportChatContext context) =>
      switch (context.kind) {
        'tour' => '/tours/${context.id}',
        'itinerary' => '/itinerary/${context.id}',
        'refund' => '/bookings/${context.id}/refund',
        _ => null,
      };

  static (String askLabel, String viewLabel) _pairedActionLabels(String kind) =>
      switch (kind) {
        'tour' => ('Hỏi về tour', 'Xem tour'),
        'itinerary' => ('Hỏi về lịch trình', 'Xem lịch trình'),
        'refund' => ('Kiểm tra hoàn tiền', 'Xem hoàn tiền'),
        _ => ('Hỏi chi tiết', 'Xem chi tiết'),
      };

  List<Widget> _actions(
    List<SupportChatAction> actions,
    SupportChatState state,
  ) {
    final poiCards = <SupportChatAction>[];
    final utilityPills = <SupportChatAction>[];
    final trailingWidgets = <Widget>[];
    for (var index = 0; index < actions.length; index++) {
      final action = actions[index];
      final next = index + 1 < actions.length ? actions[index + 1] : null;
      final expectedUrl = action.context != null && action.context!.isValid
          ? _expectedPairedUrl(action.context!)
          : null;
      if (action.type == SupportChatActionType.selectContext &&
          expectedUrl != null &&
          next?.type == SupportChatActionType.navigate &&
          next?.url == expectedUrl &&
          SupportChatNavigation.locationFor(next!.url ?? '') != null) {
        trailingWidgets.add(_pairedActionCard(action, next, state));
        index++;
      } else if (_isPoiImageAction(action)) {
        poiCards.add(action);
      } else {
        final location = action.type == SupportChatActionType.navigate
            ? SupportChatNavigation.locationFor(action.url ?? '')
            : null;
        if (action.type == SupportChatActionType.navigate &&
            location != null &&
            poiCards.isNotEmpty &&
            action.description == null) {
          utilityPills.add(action);
        } else {
          final button = _actionButton(action, state);
          if (button != null) trailingWidgets.add(button);
        }
      }
    }
    return [
      if (poiCards.length == 1)
        _featuredPoiCard(poiCards.single, state)
      else if (poiCards.length > 1)
        _poiCarousel(poiCards, state),
      if (utilityPills.isNotEmpty) _utilityPillChips(utilityPills, state),
      ...trailingWidgets,
    ];
  }

  Widget _pairedActionCard(
    SupportChatAction choice,
    SupportChatAction navigation,
    SupportChatState state,
  ) {
    final kind = choice.context!.kind;
    final (askLabel, viewLabel) = _pairedActionLabels(kind);
    return Container(
      key: ValueKey('support-$kind-${choice.context!.id}'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              choice.label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (choice.description case final description?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              description,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              TextButton.icon(
                onPressed: state.loading ? null : () => _performAction(choice),
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: Text(askLabel),
              ),
              TextButton.icon(
                onPressed: state.loading
                    ? null
                    : () => _performAction(navigation),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: Text(viewLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static final _inlineBulletPattern = RegExp(r'([^\n•])\s*•\s+');
  static final _bulletLinePattern = RegExp(r'^(?:[•*-])\s+(.+)$');

  static String _normalizeAnswerText(String text) =>
      text.replaceAllMapped(_inlineBulletPattern, (m) => '${m[1]}\n• ');

  Widget _answerBody(String content, TextStyle? bodyStyle) {
    final normalized = _normalizeAnswerText(content);
    final lines = normalized.split('\n');
    final hasBullets = lines.any(
      (line) => _bulletLinePattern.hasMatch(line.trim()),
    );
    if (!hasBullets) {
      return SelectableText(normalized, style: bodyStyle);
    }
    final children = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty) {
        if (children.isNotEmpty) {
          children.add(const SizedBox(height: 8));
        }
        continue;
      }
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: 4));
      }
      final match = _bulletLinePattern.firstMatch(trimmed);
      if (match != null) {
        children.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  '•',
                  style: bodyStyle?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(child: SelectableText(match[1]!, style: bodyStyle)),
            ],
          ),
        );
      } else {
        children.add(SelectableText(trimmed, style: bodyStyle));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _aiMiniAvatar() => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: const Color(0xFFC5D9CE)),
    ),
    alignment: Alignment.center,
    child: const Icon(
      Icons.smart_toy_outlined,
      size: 15,
      color: AppColors.primary,
    ),
  );

  Widget _aiRoleLabel() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Flexible(
        child: Text(
          'Hỗ trợ TripMate',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ),
      const SizedBox(width: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0xFFC5D9CE)),
        ),
        child: const Text(
          'AI',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ),
    ],
  );

  Widget _messageBubble(SupportChatMessage entry) {
    final isUser = entry.role == 'user';
    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.80,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 4, bottom: 4),
                child: Text(
                  'Bạn',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(4),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x26174B4A),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: SelectableText(
                  entry.content,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 14.5,
                    height: 1.5,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: _aiMiniAvatar(),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 4),
                child: _aiRoleLabel(),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  border: Border.all(color: AppColors.line),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D103B39),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _answerBody(
                      entry.content,
                      Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 14.5,
                        height: 1.5,
                        color: AppColors.ink,
                      ),
                    ),
                    if (entry.sources.isNotEmpty)
                      ExpansionTile(
                        title: Text(
                          'Nguồn tham khảo (${entry.sources.length})',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: EdgeInsets.zero,
                        shape: const Border(),
                        collapsedShape: const Border(),
                        children: [
                          for (final source in entry.sources)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xs,
                                ),
                                child: Text(
                                  source.title,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.muted),
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _aiTypingBubble() => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: _aiMiniAvatar(),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 4),
              child: _aiRoleLabel(),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                border: Border.all(color: AppColors.line),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Đang kiểm tra…',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );

  String _contextKindLabel(String? kind) => switch (kind) {
    'tour' => 'tour',
    'refund' => 'hoàn tiền',
    'itinerary' => 'lịch trình',
    'booking' => 'đơn đặt tour',
    _ => kind ?? '',
  };

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<SupportChatCubit, SupportChatState>(
    listener: (_, state) {
      if (state.messages.isEmpty && state.failure == null) _message.clear();
      _scrollToLatest();
    },
    builder: (context, state) {
      final cubit = context.read<SupportChatCubit>();
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          titleSpacing: 4,
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF174B4A), Color(0xFF246A68)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.support_agent_rounded,
                  size: 19,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Trợ lý TripMate',
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFC5D9CE)),
                          ),
                          child: const Text(
                            'AI',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xFF0E7A56),
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox(width: 7, height: 7),
                        ),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Hỗ trợ tức thì',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.cardBackground,
          surfaceTintColor: Colors.transparent,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, thickness: 1, color: AppColors.line),
          ),
          actions: [
            IconButton(
              tooltip: 'Xóa cuộc trò chuyện',
              onPressed: cubit.reset,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (state.context != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.primarySoft,
                    border: Border(bottom: BorderSide(color: AppColors.line)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Đang chọn ${_contextKindLabel(state.context?.kind)} #${state.context?.id}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      if (state.context != null)
                        IconButton(
                          tooltip: 'Xóa ngữ cảnh',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => cubit.selectContext(null),
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              if (state.loading)
                Semantics(
                  label: 'Hỗ trợ đang phản hồi',
                  liveRegion: true,
                  child: const LinearProgressIndicator(),
                ),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    if (state.failure == null || state.messages.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 22),
                              child: _aiMiniAvatar(),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 2,
                                      bottom: 4,
                                    ),
                                    child: _aiRoleLabel(),
                                  ),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: AppColors.cardBackground,
                                      borderRadius: const BorderRadius.only(
                                        topLeft: Radius.circular(4),
                                        topRight: Radius.circular(18),
                                        bottomLeft: Radius.circular(18),
                                        bottomRight: Radius.circular(18),
                                      ),
                                      border: Border.all(color: AppColors.line),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Xin chào! Mình là trợ lý AI của TripMate. Mình có thể giúp gì cho bạn hôm nay?',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.ink,
                                                height: 1.4,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Hãy hỏi về tour, đơn đặt tour, hoàn tiền hoặc lịch trình.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.muted,
                                            height: 1.4,
                                          ),
                                        ),
                                        if (state.messages.isEmpty &&
                                            !state.loading &&
                                            state.failure == null) ...[
                                          const SizedBox(height: AppSpacing.sm),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              for (final item
                                                  in _starterPrompts)
                                                ActionChip(
                                                  label: Text(item.label),
                                                  labelStyle: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.ink,
                                                  ),
                                                  backgroundColor:
                                                      AppColors.surface,
                                                  side: const BorderSide(
                                                    color: AppColors.line,
                                                  ),
                                                  shape: const StadiumBorder(),
                                                  materialTapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                  onPressed: state.loading
                                                      ? null
                                                      : () => unawaited(
                                                          cubit.send(
                                                            item.prompt,
                                                          ),
                                                        ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    for (final entry in state.messages)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Semantics(
                          container: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _messageBubble(entry),
                              ..._actions(entry.actions, state),
                            ],
                          ),
                        ),
                      ),
                    if (state.loading) _aiTypingBubble(),
                    if (state.failure case final failure?)
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDEEEF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.error.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                failure.message,
                                style: const TextStyle(
                                  color: AppColors.error,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (state.canRetry)
                                TextButton(
                                  onPressed: cubit.retry,
                                  child: const Text('Thử lại'),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppColors.cardBackground,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _message,
                          decoration: const InputDecoration(
                            labelText: 'Tin nhắn',
                            filled: true,
                            fillColor: AppColors.surface,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(20),
                              ),
                            ),
                          ),
                          minLines: 1,
                          maxLines: 3,
                          maxLength: 2000,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          enabled: !state.loading,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: IconButton.filled(
                          tooltip: 'Gửi tin nhắn',
                          onPressed: state.loading ? null : _send,
                          icon: const Icon(Icons.send_rounded, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
