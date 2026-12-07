import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'CO_mainpage.dart';
import 'CO_postingjob.dart';

import 'package:optolocum/services/job_service.dart';

import 'CO_verification_form.dart';

/// Unverified homepage. Verification status must come from the account service.
class COVerifyPopup extends StatefulWidget {
  const COVerifyPopup({
    super.key,
    this.displayName = 'Clinic Owner',
    this.onCompleteProfile,
    this.jobsStream,
    this.jobService,
  });
  final String displayName;
  final VoidCallback? onCompleteProfile;
  final Stream<List<COJobPosting>>? jobsStream;
  final JobService? jobService;

  @override
  State<COVerifyPopup> createState() => _COVerifyPopupState();
}

class _COVerifyPopupState extends State<COVerifyPopup> {
  late Future<String?> _status;
  bool _prompted = false;

  Future<String?> _loadStatus() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final profile = await FirebaseFirestore.instance.collection('practice_owner_profiles')
        .doc(user.uid).get(const GetOptions(source: Source.server));
    if (FirebaseAuth.instance.currentUser?.uid != user.uid || !profile.exists) {
      throw StateError('Account could not be confirmed.');
    }
    return profile.data()?['verificationStatus'] as String?;
  }

  @override
  void initState() {
    super.initState();
    _status = _loadStatus();
  }

  void _showPrompt() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
      _checkVerification();
    });
  }

  Future<void> _checkVerification() async {
    if (!mounted) return;
    String? uid;
    try {
      final auth = FirebaseAuth.instance;
      uid = auth.currentUser?.uid;
      if (uid == null) return;
      final snapshot = await FirebaseFirestore.instance
          .collection('practice_owner_profiles')
          .doc(uid)
          .get(const GetOptions(source: Source.server));
      if (!mounted || auth.currentUser?.uid != uid ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final status = snapshot.data()?['verificationStatus'];
      // Only an explicitly unverified server profile may open the dialog.
      if (status != 'unverified' || snapshot.metadata.hasPendingWrites ||
          coVerificationStatus.value == COVerificationStatus.approved) {
        return;
      }
      await showDialog<void>(
        context: context,
        // Allow testers to continue without completing the form.
        barrierDismissible: kDebugMode,
        barrierColor: Colors.black.withValues(alpha: 0.12),
        builder: (_) => PopScope(canPop: false, child: _VerificationDialog(
          displayName: widget.displayName,
          onCompleteProfile:
              widget.onCompleteProfile ??
              () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => COVerificationForm(
                      onSubmitted: () {
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                );
              },
        )),
          onCompleteProfile: () {
            if (!mounted || auth.currentUser?.uid != uid ||
                coVerificationStatus.value == COVerificationStatus.approved) {
              return;
            }
            if (widget.onCompleteProfile != null) {
              widget.onCompleteProfile!();
            } else {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const COVerificationForm(),
                ),
              );
            }
          },
        ),
      );
    } catch (_) {
      if (!mounted || uid == null ||
          FirebaseAuth.instance.currentUser?.uid != uid ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Unable to check verification status. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: _status,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Unable to confirm verification status. Check your connection.'),
          TextButton(onPressed: () => setState(() => _status = _loadStatus()), child: const Text('Retry')),
        ])));
      }
      if (!const ['pending', 'approved', 'rejected'].contains(snapshot.data)) {
        if (!_prompted) { _prompted = true; _showPrompt(); }
        return COMainPage(jobsStream: widget.jobsStream, jobService: widget.jobService);
      }
      return COMainPage(jobsStream: widget.jobsStream, jobService: widget.jobService);
    },
  );
}

class _VerificationDialog extends StatefulWidget {
  const _VerificationDialog({
    required this.displayName,
    this.onCompleteProfile,
  });
  final String displayName;
  final VoidCallback? onCompleteProfile;

  @override
  State<_VerificationDialog> createState() => _VerificationDialogState();
}

class _VerificationDialogState extends State<_VerificationDialog> {
  bool _showPendingMessage = false;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 140,
              height: 130,
              child: Stack(
                children: [
                  Center(
                    child: Icon(
                      Icons.shield_outlined,
                      size: 130,
                      color: Color(0xFFDDF7F4),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 38,
                    child: Icon(
                      Icons.badge_outlined,
                      size: 88,
                      color: Color(0xFF9591BC),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 8,
                    child: Icon(
                      Icons.verified_user_outlined,
                      size: 52,
                      color: Color(0xFF8EDBD5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Hi, ${widget.displayName.toUpperCase()}! 👋',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            const Text(
              'Please complete your profile information\nand verify your account for security\nand full access purposes.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Color(0xFF999999)),
            ),
            if (_showPendingMessage) ...[
              const SizedBox(height: 14),
              const Text(
                'Profile completion is coming soon.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF263C80)),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  if (widget.onCompleteProfile != null) {
                    Navigator.of(context).pop();
                    widget.onCompleteProfile!();
                  } else {
                    setState(() => _showPendingMessage = true);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF263C80),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: const Text('Verify Now'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Explore the app'),
            ),
          ],
        ),
      ),
    ),
  );
}
