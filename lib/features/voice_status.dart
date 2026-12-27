import 'package:flutter/material.dart';

import '../core/walk_announcer.dart';
import '../l10n/app_localizations.dart';
import '../platform/phone.dart';

/// Tells whether the phone can speak the chosen language and helps to install
/// a voice if it cannot.
class VoiceStatusView extends StatefulWidget {
  const VoiceStatusView(
      {super.key, required this.language, required this.alerts});

  final String language;
  final WalkAlerts alerts;

  @override
  State<VoiceStatusView> createState() => _VoiceStatusViewState();
}

class _VoiceStatusViewState extends State<VoiceStatusView>
    with WidgetsBindingObserver {
  VoiceStatus? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void didUpdateWidget(VoiceStatusView old) {
    super.didUpdateWidget(old);
    if (old.language != widget.language) _check();
  }

  /// The user may have installed a voice and come back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _check() async {
    final language = widget.language;
    final status = await Phone.voiceStatus(language);
    if (mounted && language == widget.language) {
      setState(() => _status = status);
    }
  }

  Future<void> _test() async {
    final l = lookupAppLocalizations(Locale(widget.language));
    if (!await widget.alerts.speak(l.voiceSample)) await _check();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final status = _status;
    if (status == null) return Text(l.voiceChecking);
    final ok = status.state == VoiceState.ok;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(ok ? Icons.check_circle : Icons.warning_amber,
                color: ok ? colors.primary : colors.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(switch (status.state) {
                VoiceState.ok => l.voiceFound,
                VoiceState.download => l.voiceDownload,
                VoiceState.none => l.voiceNone,
              }),
            ),
          ],
        ),
        switch (status.state) {
          VoiceState.ok => TextButton.icon(
              onPressed: _test,
              icon: const Icon(Icons.volume_up),
              label: Text(l.voiceTest),
            ),
          VoiceState.download => TextButton.icon(
              onPressed: () => Phone.downloadVoice(status.engine),
              icon: const Icon(Icons.download),
              label: Text(l.voiceDownloadButton),
            ),
          VoiceState.none => Wrap(
              children: [
                TextButton.icon(
                  onPressed: Phone.installSpeech,
                  icon: const Icon(Icons.download),
                  label: Text(l.voiceInstallButton),
                ),
                TextButton(
                  onPressed: Phone.openVoiceSettings,
                  child: Text(l.openSettings),
                ),
              ],
            ),
        },
      ],
    );
  }
}
