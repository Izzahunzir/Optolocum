import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/notification_service.dart';

Future<bool> showRejectionDialog(
  BuildContext context, {
  required String uid,
  required NotificationService service,
  required Color accent,
}) async {
  late Future<String?> review = service.latestRejectionReason(uid);
  final auth = FirebaseAuth.instance;
  final accounts = auth.authStateChanges();
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => StreamBuilder<User?>(
      stream: accounts,
      builder: (context, _) {
        if (auth.currentUser?.uid != uid) {
          return AlertDialog(
            content: const Text(
              'Your account changed. Please reopen notifications.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          );
        }
        return StatefulBuilder(
          builder: (context, refresh) => FutureBuilder<String?>(
            future: review,
            builder: (context, snapshot) {
              final loading = snapshot.connectionState != ConnectionState.done;
              return AlertDialog(
                scrollable: true,
                title: const Text('Verification not approved'),
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Admin comment',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (loading)
                      const LinearProgressIndicator()
                    else if (snapshot.hasError) ...[
                      const Text(
                        'We couldn’t load the comment. Check your connection and try again.',
                      ),
                      TextButton(
                        onPressed: () => refresh(() {
                          review = service.latestRejectionReason(uid);
                        }),
                        child: const Text('Retry'),
                      ),
                    ] else
                      Text(
                        snapshot.data ??
                            'No comment was provided for this review.',
                      ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: accent),
                    onPressed: loading
                        ? null
                        : () => Navigator.pop(context, true),
                    child: const Text('Resubmit Verification'),
                  ),
                ],
              );
            },
          ),
        );
      },
    ),
  );
  return result == true && auth.currentUser?.uid == uid;
}
