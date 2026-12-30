import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/error_text.dart';
import '../state/app_prefs.dart';
import '../state/device_lock.dart';
import '../state/panel_providers.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import 'speech_input.dart';
import 'voice_command.dart';
import 'voice_runner.dart';

/// "Sesli komut" düğmesi; konuşma tanıma yoksa (bilgisayar) ya da yönetilecek cihaz yoksa görünmez.
/// [deviceId]: açık cihaz; komut cihaz söylemezse ona gider.
class VoiceButton extends ConsumerWidget {
  const VoiceButton({super.key, this.deviceId});
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(speechInputProvider) == null) return const SizedBox.shrink();
    final agents = ownAgents(ref.watch(pairedAgentsProvider).value ?? const []);
    if (agents.isEmpty) return const SizedBox.shrink();
    return IconButton(
      tooltip: RcLocalizations.of(context).voiceTitle,
      icon: const Icon(Icons.mic_none),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => VoiceSheet(deviceId: deviceId),
      ),
    );
  }
}

/// Dinler, anladığını yazar, gerekiyorsa sorar ve komutu yapar.
class VoiceSheet extends ConsumerStatefulWidget {
  const VoiceSheet({super.key, this.deviceId});
  final String? deviceId;

  @override
  ConsumerState<VoiceSheet> createState() => _VoiceSheetState();
}

enum _Step { listening, choosing, confirming, running, done }

class _VoiceSheetState extends ConsumerState<VoiceSheet> {
  StreamSubscription<SpeechEvent>? _speech;

  /// Komut sürerken bağlantı açık kalsın (sayfa açık değilse kendiliğinden kapanır).
  ProviderSubscription<AsyncValue<Object?>>? _link;
  late final AppLifecycleListener _lifecycle;

  var _step = _Step.listening;
  String _heard = '';
  String? _message;
  var _failed = false;
  VoiceCommand? _command;
  PairedAgent? _agent;
  List<PairedAgent> _choices = const [];

  @override
  void initState() {
    super.initState();
    // Uygulama arkaya geçince mikrofon kapanır.
    _lifecycle = AppLifecycleListener(
      onHide: () {
        if (_step != _Step.listening) return;
        _stop();
        _end(null, failed: false);
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _listen();
    });
  }

  @override
  void dispose() {
    _stop();
    _link?.close();
    _lifecycle.dispose();
    super.dispose();
  }

  void _stop() {
    unawaited(_speech?.cancel());
    _speech = null;
  }

  void _end(String? message, {bool failed = true}) => setState(() {
    _step = _Step.done;
    _message = message;
    _failed = failed;
  });

  void _listen() {
    _stop();
    setState(() {
      _step = _Step.listening;
      _heard = '';
      _message = null;
      _command = null;
      _agent = null;
    });
    final locale = switch (RcLocalizations.of(context).localeName) {
      'en' => 'en-US',
      _ => 'tr-TR',
    };
    _speech = ref.read(speechInputProvider)!.listen(locale).listen((e) {
      if (!mounted) return;
      switch (e) {
        case SpeechPartial(:final text):
          setState(() => _heard = text);
        case SpeechDone(:final texts):
          _understand(texts);
        case SpeechFailed(:final problem):
          _end(_problem(RcLocalizations.of(context), problem));
      }
    });
  }

  void _understand(List<String> texts) {
    final l10n = RcLocalizations.of(context);
    final agents = ownAgents(ref.read(pairedAgentsProvider).value ?? const []);
    for (final text in texts) {
      final (:agent, :rest) = voiceDevice(text, agents);
      final c = parseVoice(rest, named: agent != null);
      if (c == null) continue;
      _heard = text;
      _command = c;
      final target = voiceTarget(
        c,
        agents,
        named: agent,
        current: widget.deviceId,
        last: ref.read(appPrefsProvider).lastDeviceId,
      );
      if (target != null) return _aim(target);
      _choices = voiceCandidates(c, agents);
      if (_choices.isEmpty) return _end(l10n.voiceNoDevice);
      return setState(() => _step = _Step.choosing);
    }
    _heard = texts.firstOrNull ?? '';
    _end(l10n.voiceNotUnderstood);
  }

  void _aim(PairedAgent agent) {
    _agent = agent;
    if (_command!.action.asks) {
      setState(() => _step = _Step.confirming);
    } else {
      unawaited(_run());
    }
  }

  Future<void> _run() async {
    final c = _command!, agent = _agent!;
    if (c.action == VoiceAction.screen) {
      final nav = ref.read(navProvider.notifier);
      Navigator.of(context).pop();
      nav.openDevice(agent.deviceId, section: DeviceSection.screen);
      return;
    }
    setState(() => _step = _Step.running);
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    _link?.close();
    _link = ref.listenManual(capabilitiesProvider(id), (_, _) {});
    try {
      final session = await ref.read(agentSessionProvider(id).future);
      final caps = (await session.capabilities()).withLocked({
        for (final f in ref.read(lockedFunctionsProvider)) ...f.caps,
      });
      final said = await runVoice(c, session, caps, l10n);
      if (mounted) _end(said, failed: false);
    } on VoiceUnsupported {
      if (mounted) _end(l10n.voiceUnsupported(agent.displayName));
    } on VoiceFunctionLocked {
      if (mounted) _end(l10n.voiceFunctionLocked);
    } on VoiceAppMissing catch (e) {
      if (mounted) _end(l10n.voiceAppMissing(e.name));
    } catch (e) {
      if (mounted) _end(describeActionError(l10n, e));
    } finally {
      _link?.close();
      _link = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final theme = Theme.of(context).textTheme;
    final agent = _agent;
    final status = switch (_step) {
      _Step.listening => l10n.voiceListening,
      _Step.choosing => l10n.voiceWhich,
      _Step.confirming => l10n.voiceConfirm(
        _actionName(l10n, _command!.action),
        agent!.displayName,
      ),
      _Step.running => l10n.voiceRunning,
      _Step.done => _message ?? l10n.voiceStopped,
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  _step == _Step.listening ? Icons.mic : Icons.mic_none,
                  color: _step == _Step.listening ? c.danger : null,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.voiceTitle, style: theme.titleLarge)),
              ],
            ),
            const SizedBox(height: 16),
            if (_heard.isNotEmpty) ...[
              Text('"$_heard"', style: theme.titleMedium),
              const SizedBox(height: 8),
            ],
            if (agent != null && _step != _Step.confirming)
              Text(agent.displayName, style: theme.bodySmall),
            Semantics(
              liveRegion: true,
              child: Text(
                status,
                style: _failed && _step == _Step.done
                    ? theme.bodyLarge?.copyWith(color: c.danger)
                    : theme.bodyLarge,
              ),
            ),
            if (_step == _Step.running)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            if (_step == _Step.choosing)
              for (final a in _choices)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(a.displayName),
                  onTap: () => _aim(a),
                ),
            if (_step == _Step.listening || (_step == _Step.done && _failed))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(l10n.voiceExamples, style: theme.bodySmall),
              ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    _step == _Step.done
                        ? MaterialLocalizations.of(context).closeButtonLabel
                        : l10n.cancel,
                  ),
                ),
                if (_step == _Step.confirming)
                  FilledButton(
                    onPressed: () => unawaited(_run()),
                    child: Text(_actionName(l10n, _command!.action)),
                  ),
                if (_step == _Step.done)
                  FilledButton.icon(
                    onPressed: _listen,
                    icon: const Icon(Icons.mic),
                    label: Text(l10n.voiceAgain),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _actionName(RcLocalizations l10n, VoiceAction a) => switch (a) {
  VoiceAction.sleep => l10n.actionSleep,
  VoiceAction.hibernate => l10n.actionHibernate,
  VoiceAction.shutdown => l10n.actionShutdown,
  VoiceAction.restart => l10n.actionRestart,
  VoiceAction.logoff => l10n.actionLogoff,
  _ => l10n.voiceTitle,
};

String _problem(RcLocalizations l10n, SpeechProblem p) => switch (p) {
  SpeechProblem.permission => l10n.voiceNeedsMic,
  SpeechProblem.unavailable => l10n.voiceUnavailable,
  SpeechProblem.language => l10n.voiceNoLanguage,
  SpeechProblem.noMatch => l10n.voiceNoMatch,
  SpeechProblem.network => l10n.voiceNetwork,
  SpeechProblem.busy => l10n.voiceBusy,
  SpeechProblem.other => l10n.voiceFailed,
};
