import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../services/practice_owner_profile_service.dart';
import '../../services/real_backend_workflows.dart';

import '../intro/intro_page.dart';
import '../../widgets/logout_dialog.dart';
import 'CO_contact_us.dart';
import 'CO_navigation.dart';
import 'CO_verification_status.dart';
import 'CO_account_verification.dart';

class COProfile extends StatefulWidget {
  const COProfile({
    super.key,
    this.auth,
    this.profileService,
    this.name,
    this.clinicName,
  });

  final FirebaseAuth? auth;
  final PracticeOwnerProfileService? profileService;
  final String? name, clinicName;

  @override
  State<COProfile> createState() => _COProfileState();
}

class _COProfileState extends State<COProfile> {
  late final _auth = widget.auth ?? FirebaseAuth.instance;
  late final _authChanges = _auth.authStateChanges();
  late final _profiles = widget.profileService ?? PracticeOwnerProfileService();

  Widget _header() {
    if (widget.name != null && widget.clinicName != null) {
      return _profileNames(widget.name!, widget.clinicName!);
    }
    return StreamBuilder<User?>(
      stream: _authChanges,
      builder: (context, _) {
        final user = _auth.currentUser;
        if (user == null) return const SizedBox.shrink();

        return StreamBuilder<Map<String, dynamic>?>(
          key: ValueKey(user.uid),
          stream: _profiles.watch(user.uid),
          builder: (context, snapshot) {
            if (_auth.currentUser?.uid != user.uid) {
              return const SizedBox.shrink();
            }
            final profile = snapshot.data;
            final name =
                _nonBlank(profile?['fullName']) ??
                _nonBlank(user.displayName) ??
                '';
            return _profileNames(
              widget.name ?? name,
              widget.clinicName ?? _nonBlank(profile?['clinicName']) ?? '',
            );
          },
        );
      },
    );
  }

  String? _nonBlank(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  Widget _profileNames(String name, String clinicName) => Column(
    children: [
      if (name.isNotEmpty)
        Text(
          name,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      if (clinicName.isNotEmpty) ...[
        if (name.isNotEmpty) const SizedBox(height: 6),
        Text(
          clinicName,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17),
        ),
      ],
    ],
  );

  void _help(BuildContext context) => showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  'How to add Job?',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              SizedBox(height: 28),
              Text('＋ Tap the “+” button to create a new job posting.'),
              SizedBox(height: 20),
              Text(
                '📝 Fill in the job details, including clinic information, shift date, working hours, and pay rate.',
              ),
              SizedBox(height: 20),
              Text(
                '📋 Add a short job description so locums can better understand the role.',
              ),
              SizedBox(height: 20),
              Text('📤 Tap “Post Job” once everything is ready.'),
              SizedBox(height: 20),
              Text(
                '🔔 Your posting will go live and become visible to locums on the platform.',
              ),
              SizedBox(height: 20),
              Text(
                '💬 Interested locums can then apply and contact you directly through the app.',
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showLogoutDialog(context);
    if (confirmed != true || !context.mounted) return;
    try {
      if (widget.auth == null &&
          realBackendEnabled &&
          realBackendWorkflows != null) {
        await realBackendWorkflows!.signOut();
      } else {
        await _auth.signOut();
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to log out. Please try again.')),
      );
      return;
    }
    if (!context.mounted) return;
    coVerificationStatus.value = COVerificationStatus.unverified;
    if (widget.auth == null &&
        realBackendEnabled &&
        realBackendWorkflows != null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const IntroPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget option(String title, IconData icon, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: const Color(0xFFDDF0FF),
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          leading: Icon(icon, color: Colors.black),
          title: Text(title, style: const TextStyle(fontSize: 16)),
          onTap: onTap,
        ),
      ),
    );
    return Scaffold(
      backgroundColor: const Color(0xFFF2FAFE),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 64, 24, 30),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 56,
                    backgroundColor: Color(0xFF263C80),
                    child: Icon(
                      Icons.person,
                      size: 90,
                      color: Color(0xFFF2FAFE),
                    ),
                  ),
                  const SizedBox(height: 28),
                  _header(),
                  const SizedBox(height: 48),
                  option(
                    'Account Verification',
                    Icons.how_to_reg,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            COAccountVerification(auth: widget.auth),
                      ),
                    ),
                  ),
                  option('How to add Job', Icons.work, () => _help(context)),
                  option(
                    'Contact Us',
                    Icons.chat,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const COContactUs(),
                      ),
                    ),
                  ),
                  option('Logout', Icons.logout, () => _logout(context)),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: CONavigation(
        profileSelected: true,
        onHome: () => Navigator.pop(context),
        onProfile: () {},
      ),
    );
  }
}
