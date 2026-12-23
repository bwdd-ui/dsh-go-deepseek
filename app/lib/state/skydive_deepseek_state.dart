import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat_state.dart';
import 'hosts_state.dart';
import 'sessions_state.dart';

/// One DeepSeek-backed Skydive task.
///
/// It is an ordinary chat session on this phone's engine: the configured model
/// (DeepSeek API key or any custom provider) drives the existing phone-control
/// tools, so screen reading, screenshots and confirmations stay on the same
/// safety path as the rest of phone control. No ChatGPT sign-in is involved.
class SkydiveDeepSeekState {
  static const _sentinel = Object();

  const SkydiveDeepSeekState({this.sessionId, this.starting = false, this.lastError});

  final String? sessionId;

  /// A send is being prepared (session creation, sync or the request itself).
  final bool starting;

  /// A stable code; the page turns it into a sentence in the user's language.
  final String? lastError;

  bool get hasSession => sessionId != null;

  SkydiveDeepSeekState copyWith({
    Object? sessionId = _sentinel,
    bool? starting,
    Object? lastError = _sentinel,
  }) => SkydiveDeepSeekState(
    sessionId: identical(sessionId, _sentinel) ? this.sessionId : sessionId as String?,
    starting: starting ?? this.starting,
    lastError: identical(lastError, _sentinel) ? this.lastError : lastError as String?,
  );
}

final skydiveDeepSeekProvider = NotifierProvider<SkydiveDeepSeekController, SkydiveDeepSeekState>(
  SkydiveDeepSeekController.new,
);

class SkydiveDeepSeekController extends Notifier<SkydiveDeepSeekState> {
  ProviderSubscription<ChatState>? _chatSub;
  HostRef? _host;

  @override
  SkydiveDeepSeekState build() {
    // A conversation belongs to the host it was made on. Switching hosts (or
    // reconnecting to another one) starts over instead of sending into the
    // old session through the new host's client.
    ref.listen<HostRef>(activeHostProvider, (previous, next) {
      if (previous == next) return;
      _forget();
    });
    ref.onDispose(() => _chatSub?.close());
    return const SkydiveDeepSeekState();
  }

  void _forget() {
    _chatSub?.close();
    _chatSub = null;
    _host = null;
    state = const SkydiveDeepSeekState();
  }

  /// Forgets the current conversation; the next send makes a fresh session.
  /// The old session stays in the drawer like any other chat.
  void startNew() => _forget();

  /// The session this page drives, created on first use. Phone tools live on
  /// the local engine, so a remote active host is refused rather than running
  /// a chat that cannot touch this phone.
  Future<String?> ensureSession() async {
    final host = ref.read(activeHostProvider);
    if (!host.isLocal) {
      if (ref.mounted) state = state.copyWith(lastError: 'local_host_required');
      return null;
    }
    final existing = state.sessionId;
    if (existing != null && _host == host) return existing;
    try {
      final id = await ref.read(sessionsProvider.notifier).create(autoApprove: true);
      if (!ref.mounted) return null;
      _host = host;
      _chatSub?.close();
      // Keep the session's controller alive while this page owns it, so a
      // send in flight is not disposed between two frames.
      _chatSub = ref.listen<ChatState>(chatProvider(id), (_, __) {});
      state = state.copyWith(sessionId: id, lastError: null);
      return id;
    } on Object {
      if (ref.mounted) state = state.copyWith(lastError: 'session_create_failed');
      return null;
    }
  }

  /// Sends the task, or a follow-up while the same turn is still running.
  Future<bool> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.starting) return false;
    state = state.copyWith(starting: true, lastError: null);
    try {
      final id = await ensureSession();
      if (id == null) return false;
      final chat = ref.read(chatProvider(id).notifier);
      if (!await chat.waitForSync()) {
        if (ref.mounted) state = state.copyWith(lastError: 'sync_failed');
        return false;
      }
      final ok = await chat.send(trimmed);
      if (!ok && ref.mounted) state = state.copyWith(lastError: 'send_failed');
      return ok;
    } on Object {
      if (ref.mounted) state = state.copyWith(lastError: 'send_failed');
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(starting: false);
    }
  }

  Future<void> stop() async {
    final id = state.sessionId;
    if (id == null) return;
    try {
      await ref.read(chatProvider(id).notifier).cancel();
    } on Object {
      if (ref.mounted) state = state.copyWith(lastError: 'stop_failed');
    }
  }
}
