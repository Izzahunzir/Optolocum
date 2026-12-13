import 'package:flutter/material.dart';

class SignupTerms extends StatelessWidget {
  const SignupTerms({
    super.key,
    required this.color,
    this.prompt = 'I accept the ',
  });

  final Color color;
  final String prompt;

  static const _title = 'Terms & Privacy Policy';

  @override
  Widget build(BuildContext context) => FormField<bool>(
    initialValue: false,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (accepted) =>
        accepted == true ? null : 'Please accept the terms and privacy policy',
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Checkbox(
              semanticLabel: '$prompt$_title',
              value: field.value ?? false,
              activeColor: color,
              onChanged: field.didChange,
            ),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(prompt, style: const TextStyle(fontSize: 12)),
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text(_title),
                        content: const Text(
                          'Terms and privacy policy content is not available yet.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.black,
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text(
                      _title,
                      style: TextStyle(
                        fontSize: 12,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (field.hasError)
          Text(
            field.errorText!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
      ],
    ),
  );
}
