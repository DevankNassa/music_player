import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/apple_services.dart';
import '../models/saved_mix.dart';
import '../state/mix_state.dart';
import '../theme/organic.dart';

/// "Ask for a mix" on the Mix tab: a sentence in, faders out. The on-device
/// model picks Only / Any / No from the user's own tags, and the faders
/// show exactly what it did. On iPhones without Apple Intelligence the box
/// is shown greyed out with the reason.
class AskForMix extends StatefulWidget {
  final List<String> tags;

  const AskForMix({super.key, required this.tags});

  @override
  State<AskForMix> createState() => _AskForMixState();
}

enum _Result { none, set, missed, failed }

class _AskForMixState extends State<AskForMix> with WidgetsBindingObserver {
  final _text = TextEditingController();
  AskAvailability? _availability;
  bool _busy = false;
  _Result _result = _Result.none;
  int _setCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    super.dispose();
  }

  /// Apple Intelligence may have been turned on in Settings meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final a = await IntelligenceService.askAvailability();
    if (mounted) setState(() => _availability = a);
  }

  /// The faders as the last answer set them.
  List<Fader> _applied = const [];

  Future<void> _ask() async {
    final request = _text.text.trim();
    if (request.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    final mix = context.read<MixState>();
    setState(() => _busy = true);
    MixAnswer? answer;
    try {
      answer = await IntelligenceService.askForMix(request, widget.tags);
    } on PlatformException {
      // Apple's model refused or failed: shown like no answer.
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (answer == null) {
        _result = _Result.failed;
      } else if (answer.isEmpty) {
        _result = _Result.missed;
      } else {
        final faders = MixState.fadersFrom(only: answer.only, any: answer.any, never: answer.never);
        mix.apply(faders);
        _setCount = faders.length;
        _applied = mix.faders;
        _result = _Result.set;
        HapticFeedback.lightImpact();
      }
    });
  }

  /// Requests the user could try, made from their own tags.
  List<String> get _examples {
    final t = widget.tags;
    return [
      if (t.length >= 2) '${t[0]}, no ${t[1]}',
      if (t.length >= 3) t[2],
      if (t.length >= 5) '${t[3]} or ${t[4]}',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final a = _availability;
    // Desktop and Android builds don't have it at all.
    if (a == null || (a == AskAvailability.unsupported && !Platform.isIOS)) {
      return const SizedBox.shrink();
    }
    final c = Organic.of(context);
    final mix = context.watch<MixState>();
    if (a != AskAvailability.available) return _Unavailable(availability: a);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _text,
            enabled: !_busy && widget.tags.isNotEmpty,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _ask(),
            onChanged: (_) {
              if (_result != _Result.none) setState(() => _result = _Result.none);
            },
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              hintText: widget.tags.isEmpty
                  ? 'Tag some songs first, then ask for a mix'
                  : 'Ask for a mix, e.g. something calm, no Hindi',
              prefixIcon: Icon(Icons.auto_awesome_rounded, color: c.accent700),
              suffixIcon: _busy
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      tooltip: 'Ask',
                      icon: Icon(Icons.arrow_upward_rounded, color: c.accent700),
                      onPressed: _ask,
                    ),
              filled: true,
              fillColor: c.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          // Undo is only for these faders, not a saved mix loaded since.
          if (_result == _Result.set && mix.canUndo && listEquals(mix.faders, _applied))
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 0, 0),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, size: 16, color: c.accent2_600),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Set $_setCount ${_setCount == 1 ? 'fader' : 'faders'} for you',
                      style: TextStyle(fontSize: 13, color: c.neutral700),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      mix.undo();
                      setState(() => _result = _Result.none);
                    },
                    child: const Text('Undo'),
                  ),
                ],
              ),
            ),
          if (_result == _Result.missed || _result == _Result.failed)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: c.accent100,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _result == _Result.failed
                        ? "Couldn't ask right now. Try again in a moment."
                        : 'Couldn’t turn that into tags.',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  if (_result == _Result.missed && _examples.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Try naming tags you use, like:',
                      style: TextStyle(fontSize: 13, color: c.neutral700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in _examples)
                          ActionChip(
                            label: Text('“$e”'),
                            onPressed: () {
                              _text.text = e;
                              _ask();
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The box, greyed out, saying why it can't be used here.
class _Unavailable extends StatelessWidget {
  final AskAvailability availability;

  const _Unavailable({required this.availability});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final reason = switch (availability) {
      AskAvailability.notEligible => 'Requires Apple Intelligence (iPhone 15 Pro or later)',
      AskAvailability.notEnabled => 'Turn on Apple Intelligence in Settings to ask for a mix',
      AskAvailability.notReady => 'Apple Intelligence is still getting ready. Try again soon.',
      _ => 'Requires iOS 26 and Apple Intelligence',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Semantics(
        label: 'Ask for a mix. $reason',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: c.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: c.neutral500),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ask for a mix',
                      style: TextStyle(fontWeight: FontWeight.w600, color: c.neutral600),
                    ),
                    Text(reason, style: TextStyle(fontSize: 12, color: c.neutral700)),
                    Text(
                      'The faders below do the same thing.',
                      style: TextStyle(fontSize: 12, color: c.neutral700),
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
