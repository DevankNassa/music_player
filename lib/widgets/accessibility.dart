import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/organic.dart';

/// Accessibility helpers shared by the screens. What each part is for, and
/// how to test it, is in ACCESSIBILITY.md.

/// Whether the system asks for less motion (iOS Reduce Motion, Android
/// "Remove animations"): slides, spins and drifts should become cuts or
/// fades.
bool reduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// [duration], or none at all under Reduce Motion.
Duration motion(BuildContext context, Duration duration) =>
    reduceMotion(context) ? Duration.zero : duration;

/// Says [message] through VoiceOver / TalkBack, for changes the screen
/// reader wouldn't otherwise notice (a tag moving onto a fader, a search
/// result count). Does nothing when no screen reader is running.
void announce(BuildContext context, String message) {
  final view = View.maybeOf(context);
  if (view == null) return;
  SemanticsService.sendAnnouncement(view, message, Directionality.of(context));
}

/// "a", "a and b", "a, b and c".
String spokenList(Iterable<String> items, {String and = 'and'}) {
  final list = items.toList();
  if (list.length < 2) return list.join();
  return '${list.sublist(0, list.length - 1).join(', ')} $and ${list.last}';
}

/// Makes a custom control reachable from a keyboard: Tab focuses it, a clay
/// ring shows it has focus, Enter or Space runs [onActivate], and [keys]
/// adds its own shortcuts (arrows on a fader or a seek bar). Standard
/// Material buttons and InkWells don't need this; they're focusable already.
class KeyboardFocus extends StatefulWidget {
  final Widget child;
  final VoidCallback? onActivate;
  final Map<ShortcutActivator, VoidCallback> keys;
  final BorderRadius borderRadius;
  final bool enabled;

  const KeyboardFocus({
    super.key,
    required this.child,
    this.onActivate,
    this.keys = const {},
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.enabled = true,
  });

  @override
  State<KeyboardFocus> createState() => _KeyboardFocusState();
}

class _KeyboardFocusState extends State<KeyboardFocus> {
  bool _ring = false;

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final onActivate = widget.onActivate;
    return CallbackShortcuts(
      bindings: widget.enabled ? widget.keys : const {},
      child: FocusableActionDetector(
        enabled: widget.enabled,
        // The control's own Semantics describes it; this only adds focus.
        includeFocusSemantics: false,
        onShowFocusHighlight: (show) => setState(() => _ring = show),
        actions: {
          if (onActivate != null)
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                onActivate();
                return null;
              },
            ),
        },
        child: Container(
          foregroundDecoration: _ring && widget.enabled
              ? BoxDecoration(
                  border: Border.all(color: c.accent, width: 2.5),
                  borderRadius: widget.borderRadius,
                )
              : null,
          child: widget.child,
        ),
      ),
    );
  }
}
