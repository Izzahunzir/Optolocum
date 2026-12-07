import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../services/locum_profile_service.dart';
import '../../services/real_backend_workflows.dart';
import 'L_profile_data.dart';
import 'L_verification_form.dart';

class LAccountVerification extends StatelessWidget {
  const LAccountVerification({super.key, this.profileService, this.pickDocument});

  final LocumProfileService? profileService;
  final Future<XFile?> Function()? pickDocument;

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
        final (title, message, icon, color) = switch (status) {
          LocumVerificationStatus.unverified => (
            'Not Verified',
            'Complete your profile information to request account verification.',
            Icons.shield_outlined,
            const Color(0xFF237F7D),
          ),
          LocumVerificationStatus.pending => (
            'Pending Verification',
            'Your locum information is awaiting review. Your account will be updated once verification is confirmed.',
            Icons.hourglass_top,
            Colors.orange,
          ),
          LocumVerificationStatus.approved => (
            'Verified',
            'Your locum account has been verified.',
            Icons.verified_user,
            const Color(0xFF237F7D),
          ),
          LocumVerificationStatus.rejected => (
            'Verification Needs Attention',
            'Your locum verification was not approved. Update your details and submit again.',
            Icons.error_outline,
            Colors.red,
          ),
        };
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status == LocumVerificationStatus.approved && realBackendEnabled) ...[
                    _ApprovedLocumDetails(service: profileService),
                    const SizedBox(height: 24),
                  ],
                  Icon(icon, size: 88, color: color),
                  const SizedBox(height: 24),
                  Text(title, textAlign: TextAlign.center, style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: color,
                  )),
                  const SizedBox(height: 16),
                  Text(message, textAlign: TextAlign.center, style: const TextStyle(
                    fontSize: 16, color: Color(0xFF666666),
                  )),
                  if (status == LocumVerificationStatus.approved) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'If you wish to update your profile details, please contact our hotline.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Color(0xFF666666)),
                    ),
                  ],
                  if (status == LocumVerificationStatus.unverified ||
                      status == LocumVerificationStatus.rejected) ...[
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (formContext) => LVerificationForm(
                            profileService: profileService,
                            pickDocument: pickDocument,
                            onSubmitted: () => Navigator.of(formContext).pop(),
                          ),
                        ),
                      ),
                      child: const Text('Complete Your Profile'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ApprovedLocumDetails extends StatefulWidget {
  const _ApprovedLocumDetails({this.service});
  final LocumProfileService? service;

  @override
  State<_ApprovedLocumDetails> createState() => _ApprovedLocumDetailsState();
}

class _ApprovedLocumDetailsState extends State<_ApprovedLocumDetails> {
  late final LocumProfileService _service = widget.service ?? LocumProfileService.instance;
  late final String? _uid = _service.currentUid;
  late final Future<LocumProfileData?>? _profile = _uid == null
      ? null
      : _service.load(_uid!, requireServer: true);

  @override
  Widget build(BuildContext context) {
    if (_profile == null) return const Text('Sign in to view your details.');
    return FutureBuilder<LocumProfileData?>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator());
        }
        final profile = snapshot.data;
        if (snapshot.hasError || profile == null || _service.currentUid != _uid ||
            profile.verificationStatus != 'approved') {
          return const Text('Unable to load verification details.');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in profile.fields.entries)
              if (entry.value.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('${entry.key}: ${entry.value}'),
                ),
          ],
        );
      },
    );
  }
}
