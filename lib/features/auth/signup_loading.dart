import 'package:flutter/material.dart';

class SignupLoading extends StatelessWidget {
  const SignupLoading({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const ModalBarrier(dismissible: false, color: Color(0x660E1B30)),
        Semantics(
          liveRegion: true,
          child: Card(
            color: Colors.white,
            margin: const EdgeInsets.all(24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: color, strokeWidth: 3),
                  const SizedBox(height: 18),
                  Text(
                    'Creating your account…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Please keep this screen open.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF526173), fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
