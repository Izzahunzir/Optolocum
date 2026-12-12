import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:optolocum/services/locum_profile_service.dart';

import 'L_mainpage.dart';
import 'L_profile_data.dart';
import 'L_verification_form.dart';

class LVerifyPopup extends StatefulWidget {
  const LVerifyPopup({
    super.key,
    this.signupEmail = '',
    this.signupPhone = '',
    this.displayName = 'Locum',
    this.jobsStream,
    this.profileService,
  });
  final String displayName;
  final String signupEmail;
  final String signupPhone;
  final Stream<QuerySnapshot<Map<String, dynamic>>>? jobsStream;
  final LocumProfileService? profileService;

  @override
  State<LVerifyPopup> createState() => _LVerifyPopupState();
}

class _LVerifyPopupState extends State<LVerifyPopup> {
  late Future<String?> _status;
  bool _prompted = false;

  Future<String?> _loadStatus() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final profile = await FirebaseFirestore.instance.collection('locum_profiles')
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
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final service = widget.profileService ?? LocumProfileService.instance;
      final uid = service.currentUid;
      if (uid == null) return;
      try {
        final profile = await service.load(uid, requireServer: true);
        if (!mounted || service.currentUid != uid ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        if (profile == null) throw StateError('Account could not be confirmed.');
        if (profile.verificationStatus != 'unverified' ||
            locumVerificationStatus.value != LocumVerificationStatus.unverified) {
          setState(() { _prompted = false; _status = _loadStatus(); });
          return;
        }
      } catch (_) {
        if (!mounted || service.currentUid != uid) return;
        setState(() {
          _prompted = false;
          _status = Future<String?>.error(StateError('Unable to check verification status.'));
        });
        return;
      }
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(canPop: false, child: Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    height: 110,
                    width: 120,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(Icons.shield, size: 110, color: Color(0xFFDDF7F4)),
                        Icon(
                          Icons.badge_outlined,
                          size: 76,
                          color: Color(0xFF9591BC),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: Icon(
                            Icons.verified_user_outlined,
                            size: 42,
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
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Please complete your profile information\nand verify your account for security\nand full access purposes.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF999999), fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF237F7D),
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        if (!mounted || service.currentUid != uid ||
                            locumVerificationStatus.value != LocumVerificationStatus.unverified) {
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LVerificationForm(
                              displayName: widget.displayName,
                              signupEmail: widget.signupEmail,
                              signupPhone: widget.signupPhone,
                              profileService: widget.profileService,
                              mandatory: true,
                              onSubmitted: () {
                                Navigator.of(context).pop();
                                setState(() { _status = Future.value('pending'); });
                              },
                            ),
                          ),
                        );
                      },
                      child: const Text('Verify Now'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        )),
      );
    });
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
          TextButton(onPressed: () => setState(() { _status = _loadStatus(); }), child: const Text('Retry')),
        ])));
      }
      if (!const ['pending', 'approved', 'rejected'].contains(snapshot.data)) {
        if (!_prompted) { _prompted = true; _showPrompt(); }
        return const Scaffold();
      }
      return LMainPage(jobsStream: widget.jobsStream, profileService: widget.profileService);
    },
  );
}
