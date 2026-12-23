part of 'skydive_lab_page.dart';

/// Chooses which backend runs a Skydive task. Locked while either backend has
/// a task running, so a live session never changes backend under the person.
class _ChannelSwitch extends ConsumerWidget {
  const _ChannelSwitch({required this.channel});

  final SkydiveBackend channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final openAiActive = ref.watch(skydiveStateProvider.select((s) => s.sessionActive));
    final deepSeek = ref.watch(skydiveDeepSeekProvider);
    final deepSeekId = deepSeek.sessionId;
    final deepSeekRunning =
        deepSeekId != null && ref.watch(chatProvider(deepSeekId).select((c) => c.running || c.stopping));
    final enabled = !openAiActive && !deepSeek.starting && !deepSeekRunning;
    return ListPageCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: SegmentedPill<SkydiveBackend>(
            key: const ValueKey('skydive-channel-switch'),
            segments: [
              PillSegment(SkydiveBackend.chatgpt, l10n.skydiveChannelChatGpt),
              PillSegment(SkydiveBackend.deepseek, l10n.skydiveChannelDeepSeek),
            ],
            selected: channel,
            onChanged: enabled
                ? (value) => unawaited(ref.read(skydiveStateProvider.notifier).setChannel(value))
                : null,
          ),
        ),
      ],
    );
  }
}

enum _DeepSeekRole { user, assistant, notice, muted }

class _DeepSeekLine extends StatelessWidget {
  const _DeepSeekLine({required this.text, required this.role});

  final String text;
  final _DeepSeekRole role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    return switch (role) {
      _DeepSeekRole.user => Text(
        text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
      ),
      _DeepSeekRole.assistant => Text(
        text,
        style: theme.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.5),
      ),
      _DeepSeekRole.notice => Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: colors.danger),
      ),
      _DeepSeekRole.muted => Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
      ),
    };
  }
}

/// One more thing while the agent works.
class _DeepSeekFollowUp extends StatelessWidget {
  const _DeepSeekFollowUp({required this.controller, required this.sending, required this.onSend});

  final TextEditingController controller;
  final bool sending;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final send = !sending && value.text.trim().isNotEmpty ? () => unawaited(onSend()) : null;
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: _keyFill(context),
            shape: const RoundedSuperellipseBorder(borderRadius: BorderRadius.all(Radius.circular(_keyHeight / 2))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('skydive-deepseek-follow-up'),
                  controller: controller,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => send?.call(),
                  style: Theme.of(context).textTheme.bodyMedium,
                  decoration: _bareInput(
                    context,
                    l10n.skydiveDeepSeekFollowUp,
                    const EdgeInsets.fromLTRB(16, 11, 4, 11),
                  ),
                ),
              ),
              AnimatedScale(
                scale: value.text.trim().isEmpty ? 0.6 : 1,
                duration: AppMotion.of(context, AppMotion.standard),
                curve: AppMotion.enter,
                child: AnimatedOpacity(
                  opacity: value.text.trim().isEmpty ? 0 : 1,
                  duration: AppMotion.of(context, AppMotion.quick),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Pressable(
                      enabled: send != null,
                      child: IconButton.filled(
                        key: const ValueKey('skydive-deepseek-send'),
                        tooltip: l10n.commonSend,
                        onPressed: feelTap(send, Haptic.send),
                        style: IconButton.styleFrom(
                          fixedSize: const Size.square(_keyHeight - 8),
                          minimumSize: Size.zero,
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.08),
                        ),
                        icon: const Icon(AppIcons.send, size: 18),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Skydive's page on the model this app already has configured: a normal chat
/// session on this phone's engine, where the agent drives the existing
/// phone-control tools. No ChatGPT sign-in, no OpenAI realtime service.
class _DeepSeekCard extends ConsumerStatefulWidget {
  const _DeepSeekCard({required this.task, required this.taskFocus, required this.followUp});

  final TextEditingController task;
  final FocusNode taskFocus;
  final TextEditingController followUp;

  @override
  ConsumerState<_DeepSeekCard> createState() => _DeepSeekCardState();
}

class _DeepSeekCardState extends ConsumerState<_DeepSeekCard> {
  bool _sending = false;

  Future<void> _start() async {
    final text = widget.task.text.trim();
    if (text.isEmpty) {
      widget.taskFocus.requestFocus();
      return;
    }
    widget.taskFocus.unfocus();
    widget.followUp.clear();
    setState(() => _sending = true);
    try {
      final ok = await ref.read(skydiveDeepSeekProvider.notifier).send(text);
      if (ok && mounted && widget.task.text.trim() == text) widget.task.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _followUp() async {
    final draft = widget.followUp.text;
    final text = draft.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final ok = await ref.read(skydiveDeepSeekProvider.notifier).send(text);
      if (ok && mounted && widget.followUp.text == draft) widget.followUp.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _stop() => ref.read(skydiveDeepSeekProvider.notifier).stop();

  Future<void> _voice() => openChatCall(
    context,
    title: '${context.l10n.skydiveTitle} · DeepSeek',
    session: () => ref.read(skydiveDeepSeekProvider.notifier).ensureSession(),
  );

  Future<void> _pickModel() async {
    final id = await ref.read(skydiveDeepSeekProvider.notifier).ensureSession();
    if (!mounted || id == null) return;
    final chat = ref.read(chatProvider(id));
    await showModelSheet(
      context,
      current: chat.model,
      onSelected: (selection) => unawaited(ref.read(chatProvider(id).notifier).setModel(selection)),
    );
  }

  String? _errorText(BuildContext context, SkydiveDeepSeekState ds, ChatState? chat) {
    final l10n = context.l10n;
    final code = ds.lastError;
    if (code != null) {
      return switch (code) {
        'local_host_required' => l10n.skydiveDeepSeekLocalHost,
        'session_create_failed' => l10n.skydiveDeepSeekCreateFailed,
        'sync_failed' => l10n.skydiveDeepSeekSyncFailed,
        'stop_failed' => l10n.skydiveDeepSeekStopFailed,
        _ => l10n.skydiveDeepSeekSendFailed,
      };
    }
    final error = chat?.error;
    return error == null || error.trim().isEmpty ? null : error;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final ds = ref.watch(skydiveDeepSeekProvider);
    final id = ds.sessionId;
    final chat = id == null ? null : ref.watch(chatProvider(id));
    final running = chat?.running ?? false;
    final stopping = chat?.stopping ?? false;
    final items = chat?.items ?? const <ChatItem>[];
    final model = chat?.model?.model;
    final error = _errorText(context, ds, chat);
    final sending = ds.starting || _sending;
    final tone = running
        ? (stopping ? StatusTone.busy : StatusTone.ok)
        : sending
        ? StatusTone.busy
        : StatusTone.idle;
    final status = running
        ? (stopping ? l10n.commonStopping : l10n.commonRunning)
        : sending
        ? l10n.skydiveConnecting
        : l10n.commonStopped;

    final lines = <Widget>[];
    for (final item in items.skip(items.length > 6 ? items.length - 6 : 0)) {
      switch (item) {
        case UserChatItem(:final text) when text.trim().isNotEmpty:
          lines.add(_DeepSeekLine(text: text, role: _DeepSeekRole.user));
        case AssistantChatItem(:final text) when text.trim().isNotEmpty:
          lines.add(_DeepSeekLine(text: text, role: _DeepSeekRole.assistant));
        case NoticeChatItem(:final text) when text.trim().isNotEmpty:
          lines.add(_DeepSeekLine(text: text, role: _DeepSeekRole.notice));
        case ToolChatItem(:final name, :final status)
            when name.startsWith('mcp__phone__') && status == ToolStatus.running:
          lines.add(_DeepSeekLine(text: l10n.skydiveDeepSeekRunning, role: _DeepSeekRole.muted));
        default:
      }
    }

    return ListPageCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AnimatedStatusDot(tone: tone, size: 8),
                  const SizedBox(width: 8),
                  Expanded(child: Text(status, style: theme.textTheme.titleSmall)),
                  if (id != null && !running)
                    TextButton(
                      key: const ValueKey('skydive-deepseek-new-chat'),
                      onPressed: () => ref.read(skydiveDeepSeekProvider.notifier).startNew(),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        textStyle: theme.textTheme.labelMedium,
                      ),
                      child: Text(l10n.skydiveDeepSeekNewChat),
                    ),
                ],
              ),
              if (lines.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Text(
                    l10n.skydiveDeepSeekHint,
                    style: theme.textTheme.bodyMedium?.copyWith(color: colors.textTertiary),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, line) in lines.indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        line,
                      ],
                    ],
                  ),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 6),
                  child: Text(error, style: theme.textTheme.bodySmall?.copyWith(color: colors.danger)),
                ),
              const SizedBox(height: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: running ? widget.followUp : widget.task,
                builder: (context, value, _) {
                  final sendable = value.text.trim().isNotEmpty && !sending;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: running
                            ? _DeepSeekFollowUp(
                                controller: widget.followUp,
                                sending: _sending,
                                onSend: _followUp,
                              )
                            : TextField(
                                key: const ValueKey('skydive-deepseek-task'),
                                controller: widget.task,
                                focusNode: widget.taskFocus,
                                minLines: 2,
                                maxLines: 5,
                                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                                decoration: _bareInput(
                                  context,
                                  l10n.skydiveDeepSeekTaskHint,
                                  const EdgeInsets.only(top: 6, bottom: 8),
                                ),
                              ),
                      ),
                      const SizedBox(width: 8),
                      _MainKey(
                        key: const ValueKey('skydive-deepseek-main-key'),
                        action: running
                            ? (stopping ? _MainAction.stopping : _MainAction.stop)
                            : _MainAction.start,
                        ready: running || sendable,
                        onTap: running
                            ? _stop
                            : sendable
                            ? _start
                            : () => widget.taskFocus.requestFocus(),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('skydive-deepseek-model'),
                        onPressed: () => unawaited(_pickModel()),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          textStyle: theme.textTheme.bodySmall,
                        ),
                        child: Text(
                          model == null
                              ? l10n.skydiveDeepSeekModelHint
                              : l10n.skydiveDeepSeekModel(model),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('skydive-deepseek-voice'),
                    onPressed: () => unawaited(_voice()),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: theme.textTheme.labelMedium,
                    ),
                    icon: const Icon(AppIcons.voice, size: 18),
                    label: Text(l10n.skydiveDeepSeekVoice),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
