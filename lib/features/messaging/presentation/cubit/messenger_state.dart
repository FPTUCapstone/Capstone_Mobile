import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

const _unchanged = Object();

/// A route owns this state for exactly one authenticated account.
final class MessengerState {
  MessengerState({
    List<ChatThread> threads = const [],
    this.selected,
    List<ChatMessage> messages = const [],
    List<ChatMember> members = const [],
    this.draft = '',
    this.error,
    this.listError,
    this.searchError,
    this.membersError,
    this.loadingMembers = false,
    this.importantError,
    this.loadingImportant = false,
    this.hasMoreImportant = false,
    this.loadingVoters = false,
    this.votersError,
    List<ChatPollVoter> pollVoters = const [],
    List<ChatMessage> importantMessages = const [],
    this.loading = false,
    this.loadingMessages = false,
    this.loadingOlder = false,
    this.hasOlder = false,
    this.loadingMoreThreads = false,
    this.hasMoreThreads = false,
    List<ChatUser> searchResults = const [],
    this.searching = false,
    this.busy = false,
    this.managingGroup = false,
    this.groupActionError,
    this.blocked = false,
    this.accessRevoked = false,
    this.needsSignIn = false,
    this.appActive = true,
  }) : threads = List.unmodifiable(threads),
       messages = List.unmodifiable(messages),
       members = List.unmodifiable(members),
       importantMessages = List.unmodifiable(importantMessages),
       pollVoters = List.unmodifiable(pollVoters),
       searchResults = List.unmodifiable(searchResults);

  final List<ChatThread> threads;
  final ChatThread? selected;
  final List<ChatMessage> messages;
  final List<ChatMember> members;
  final String draft;
  final String? error, listError, searchError;
  final String? membersError, importantError;
  final bool loadingMembers, loadingImportant, hasMoreImportant;
  final List<ChatMessage> importantMessages;
  final List<ChatPollVoter> pollVoters;
  final bool loadingVoters;
  final String? votersError;
  final bool loading, loadingMessages, loadingOlder, hasOlder;
  final bool loadingMoreThreads, hasMoreThreads;
  final List<ChatUser> searchResults;
  final bool searching, busy, managingGroup, blocked, accessRevoked;
  final String? groupActionError;
  final bool needsSignIn, appActive;

  MessengerState copyWith({
    List<ChatThread>? threads,
    Object? selected = _unchanged,
    List<ChatMessage>? messages,
    List<ChatMember>? members,
    String? draft,
    Object? error = _unchanged,
    Object? listError = _unchanged,
    Object? searchError = _unchanged,
    Object? membersError = _unchanged,
    bool? loadingMembers,
    Object? importantError = _unchanged,
    bool? loadingImportant,
    bool? hasMoreImportant,
    List<ChatMessage>? importantMessages,
    List<ChatPollVoter>? pollVoters,
    bool? loadingVoters,
    Object? votersError = _unchanged,
    bool? loading,
    bool? loadingMessages,
    bool? loadingOlder,
    bool? hasOlder,
    bool? loadingMoreThreads,
    bool? hasMoreThreads,
    List<ChatUser>? searchResults,
    bool? searching,
    bool? busy,
    bool? managingGroup,
    Object? groupActionError = _unchanged,
    bool? blocked,
    bool? accessRevoked,
    bool? needsSignIn,
    bool? appActive,
  }) => MessengerState(
    threads: threads ?? this.threads,
    selected: identical(selected, _unchanged)
        ? this.selected
        : selected as ChatThread?,
    messages: messages ?? this.messages,
    members: members ?? this.members,
    draft: draft ?? this.draft,
    error: identical(error, _unchanged) ? this.error : error as String?,
    listError: identical(listError, _unchanged)
        ? this.listError
        : listError as String?,
    searchError: identical(searchError, _unchanged)
        ? this.searchError
        : searchError as String?,
    membersError: identical(membersError, _unchanged)
        ? this.membersError
        : membersError as String?,
    loadingMembers: loadingMembers ?? this.loadingMembers,
    importantError: identical(importantError, _unchanged)
        ? this.importantError
        : importantError as String?,
    loadingImportant: loadingImportant ?? this.loadingImportant,
    hasMoreImportant: hasMoreImportant ?? this.hasMoreImportant,
    importantMessages: importantMessages ?? this.importantMessages,
    pollVoters: pollVoters ?? this.pollVoters,
    loadingVoters: loadingVoters ?? this.loadingVoters,
    votersError: identical(votersError, _unchanged)
        ? this.votersError
        : votersError as String?,
    loading: loading ?? this.loading,
    loadingMessages: loadingMessages ?? this.loadingMessages,
    loadingOlder: loadingOlder ?? this.loadingOlder,
    hasOlder: hasOlder ?? this.hasOlder,
    loadingMoreThreads: loadingMoreThreads ?? this.loadingMoreThreads,
    hasMoreThreads: hasMoreThreads ?? this.hasMoreThreads,
    searchResults: searchResults ?? this.searchResults,
    searching: searching ?? this.searching,
    busy: busy ?? this.busy,
    managingGroup: managingGroup ?? this.managingGroup,
    groupActionError: identical(groupActionError, _unchanged)
        ? this.groupActionError
        : groupActionError as String?,
    blocked: blocked ?? this.blocked,
    accessRevoked: accessRevoked ?? this.accessRevoked,
    needsSignIn: needsSignIn ?? this.needsSignIn,
    appActive: appActive ?? this.appActive,
  );
}
