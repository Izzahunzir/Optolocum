
import 'package:flutter/material.dart';
import 'L_profile_data.dart';

class LAccountVerification extends StatelessWidget {
  const LAccountVerification({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF7FCFB),
    appBar: AppBar(
      title: const Text('Account Verification'),
      backgroundColor: const Color(0xFF237F7D),
      foregroundColor: Colors.white,
    ),
    body: ValueListenableBuilder<LocumVerificationStatus>(
      valueListenable: locumVerificationStatus,
      builder: (context, status, _) {
        if (status != LocumVerificationStatus.approved) {
          return const Center(
            child: Text(
              'Verification status unavailable or changed.',
              textAlign: TextAlign.center,
            ),
          );
        }

        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.verified_user,
                    size: 88,
                    color: Color(0xFF237F7D),
                  ),
                  SizedBox(height: 24),
                  Text(
                    'Verified',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF237F7D),
                    ),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Your locum account has been verified.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: Color(0xFF666666),
                    ),
                  ),
                  SizedBox(height: 20),
                  Text(
                    'If you wish to update your profile details, '
                    'please contact our hotline.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: Color(0xFF666666),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
