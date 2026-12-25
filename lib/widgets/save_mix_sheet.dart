import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/organic.dart';
import 'organic.dart';

/// Asks for a mix's name. Pops with the name, or null if dismissed.
Future<String?> showSaveMixSheet(
  BuildContext context, {
  String suggested = '',
  String title = 'Save this mix',
  String action = 'Save mix',
}) => showOrganicSheet<String>(
  context: context,
  builder: (context) => _SaveMixSheet(suggested: suggested, title: title, action: action),
);

class _SaveMixSheet extends StatefulWidget {
  final String suggested;
  final String title;
  final String action;

  const _SaveMixSheet({required this.suggested, required this.title, required this.action});

  @override
  State<_SaveMixSheet> createState() => _SaveMixSheetState();
}

class _SaveMixSheetState extends State<_SaveMixSheet> {
  late final _name = TextEditingController(text: widget.suggested);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final name = _name.text.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Organic.headingStyle(22)),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 10),
          Text(
            name.isEmpty || !Platform.isIOS
                ? 'The mix keeps its faders, so new songs you tag later join it.'
                : 'Siri will know it as “$name”. The mix keeps its faders, so new songs '
                      'you tag later join it.',
            style: TextStyle(fontSize: 13, color: c.neutral700),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: name.isEmpty ? null : _submit, child: Text(widget.action)),
        ],
      ),
    );
  }
}
