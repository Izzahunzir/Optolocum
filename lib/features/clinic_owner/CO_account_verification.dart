import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../services/real_backend_workflows.dart';
import '../../widgets/account_verification_view.dart';

import 'CO_verification_status.dart';
import 'CO_verification_form.dart';
import 'CO_verify_popup.dart';

class COAccountVerification extends StatelessWidget {
  const COAccountVerification({super.key, this.auth});

  final FirebaseAuth? auth;

  static void openForm(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (formContext) => COVerificationForm(
          onSubmitted: () => Navigator.of(formContext).popUntil(
            (route) =>
                route.isFirst || route.settings.name == COVerifyPopup.routeName,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<COVerificationStatus>(
    valueListenable: coVerificationStatus,
    builder: (context, status, _) {
      final approved = status == COVerificationStatus.approved;
      final canSubmit =
          status == COVerificationStatus.unverified ||
          status == COVerificationStatus.rejected;
      final (title, message, icon, statusColor) = switch (status) {
        COVerificationStatus.unverified => (
          'Not Verified',
          'Complete your company information to request account verification.',
          Icons.shield_outlined,
          null,
        ),
        COVerificationStatus.pending => (
          'Pending Verification',
          'Your clinic information is awaiting review.',
          Icons.hourglass_top,
          const Color(0xFF925200),
        ),
        COVerificationStatus.approved => (
          'Account Verified',
          'Your clinic owner account has been successfully verified.',
          Icons.verified_user,
          null,
        ),
        COVerificationStatus.rejected => (
          'Verification Needs Attention',
          'Your account was not approved. Please review your details and documents, then resubmit the verification form.',
          Icons.error_outline,
          const Color(0xFFB3261E),
        ),
      };

      return AccountVerificationView(
        accent: _accent,
        background: const Color(0xFFF2F7FD),
        title: title,
        message: message,
        icon: icon,
        statusColor: statusColor,
        pending: status == COVerificationStatus.pending,
        rejected: status == COVerificationStatus.rejected,
        approved: approved,
        details: approved && realBackendEnabled
            ? _ApprovedPracticeDetails(auth: auth ?? FirebaseAuth.instance)
            : null,
        onCompleteProfile: canSubmit ? () => openForm(context) : null,
      );
    },
  );
}

const _accent = Color(0xFF3B4E92);

class _ApprovedPracticeDetails extends StatefulWidget {
  const _ApprovedPracticeDetails({required this.auth});

  final FirebaseAuth auth;

  @override
  State<_ApprovedPracticeDetails> createState() =>
      _ApprovedPracticeDetailsState();
}

class _ApprovedPracticeDetailsState extends State<_ApprovedPracticeDetails> {
  late final String? _uid = widget.auth.currentUser?.uid;
  late final _profile = _uid == null
      ? null
      : FirebaseFirestore.instance
            .collection('practice_owner_profiles')
            .doc(_uid!)
            .get(const GetOptions(source: Source.server));

  @override
  Widget build(BuildContext context) => VerificationDetailsCard(
    accent: _accent,
    title: 'Clinic Information',
    icon: Icons.business_outlined,
    child: _buildDetails(),
  );

  Widget _buildDetails() {
    if (_profile == null) return const Text('Sign in to view your details.');

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data?.data();
        if (snapshot.hasError ||
            data == null ||
            widget.auth.currentUser?.uid != _uid ||
            data['verificationStatus'] != 'approved') {
          return const Text('Unable to load verification details.');
        }

        const fields = {
          'practiceType': ('Type of Practice', Icons.business_outlined),
          'clinicName': ('Clinic Name', Icons.storefront_outlined),
          'registrationNumber': ('Registration Number', Icons.badge_outlined),
          'address': ('Address', Icons.location_on_outlined),
          'state': ('State', Icons.map_outlined),
          'contactNumber': ('Contact Number', Icons.phone_outlined),
          'companyEmail': ('Company Email', Icons.mail_outline),
        };

        return Column(
          children: [
            for (final entry in fields.entries)
              if (data[entry.key] case final String value when value.isNotEmpty)
                VerificationDetailRow(
                  accent: _accent,
                  icon: entry.value.$2,
                  label: entry.value.$1,
                  value: value,
                ),
          ],
        );
      },
    );
  }
}
