import 'package:flutter/material.dart';

final _rules = <String, bool Function(String)>{
  '8+ characters': (value) => value.length >= 8,
  'Uppercase': RegExp('[A-Z]').hasMatch,
  'Lowercase': RegExp('[a-z]').hasMatch,
  'Number': RegExp('[0-9]').hasMatch,
  // Printable ASCII punctuation, including underscore.
  'Symbol (! @ #)': RegExp(r'[\x21-\x2F\x3A-\x40\x5B-\x60\x7B-\x7E]').hasMatch,
};

String? validateSignupPassword(String? value) {
  if (value != null && value.length > 128) return 'Use at most 128 characters';
  return _rules.values.every((check) => check(value ?? ''))
      ? null
      : 'Meet all password requirements below';
}

class SignupPasswordChecklist extends StatelessWidget {
  const SignupPasswordChecklist({super.key, required this.controller});

  final TextEditingController controller;

  static const _green = Color(0xFF147455);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          for (final rule in _rules.entries)
            _requirement(rule.key, rule.value(value.text)),
        ],
      ),
    ),
  );

  Widget _requirement(String label, bool met) {
    final color = met ? _green : const Color(0xFF505C68);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          met ? Icons.check_circle_rounded : Icons.circle_outlined,
          size: 13,
          color: color,
          semanticLabel: met ? 'Met' : 'Required',
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: 12, height: 1.3, color: color),
          ),
        ),
      ],
    );
  }
}
