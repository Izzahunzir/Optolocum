import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../services/locum_profile_service.dart';
import '../../services/real_backend_workflows.dart';
import '../../widgets/account_verification_view.dart';
import 'L_profile_data.dart';
import 'L_verification_form.dart';

class LAccountVerification extends StatelessWidget {
  const LAccountVerification({
    super.key,
    this.profileService,
    this.pickDocument,
  });

  final LocumProfileService? profileService;
  final Future<XFile?> Function()? pickDocument;

  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<LocumVerificationStatus>(
    valueListenable: locumVerificationStatus,
    builder: (context, status, _) {
      final approved = status == LocumVerificationStatus.approved;
      final canSubmit =
          status == LocumVerificationStatus.unverified ||
          status == LocumVerificationStatus.rejected;
      final (title, message, icon, statusColor) = switch (status) {
        LocumVerificationStatus.unverified => (
          'Not Verified',
          'Complete your profile information to request account verification.',
          Icons.shield_outlined,
          null,
        ),
        LocumVerificationStatus.pending => (
          'Pending Verification',
          'Your locum information is awaiting review.',
          Icons.hourglass_top,
          const Color(0xFF925200),
        ),
        LocumVerificationStatus.approved => (
          'Account Verified',
          'Your locum account has been successfully verified.',
          Icons.verified_user,
          null,
        ),
        LocumVerificationStatus.rejected => (
          'Verification Needs Attention',
          'Your account was not approved. Please review your details and documents, then resubmit the verification form.',
          Icons.error_outline,
          const Color(0xFFB3261E),
        ),
      };

      return AccountVerificationView(
        accent: _accent,
        background: const Color(0xFFF2F8F6),
        title: title,
        message: message,
        icon: icon,
        statusColor: statusColor,
        pending: status == LocumVerificationStatus.pending,
        rejected: status == LocumVerificationStatus.rejected,
        approved: approved,
        details: approved && realBackendEnabled
            ? _ApprovedLocumDetails(service: profileService)
            : null,
        onCompleteProfile: canSubmit
            ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (formContext) => LVerificationForm(
                    profileService: profileService,
                    pickDocument: pickDocument,
                    onSubmitted: () {
                      final navigator = Navigator.of(formContext);
                      navigator.pop();
                      if (navigator.canPop()) navigator.pop(true);
                    },
                  ),
                ),
              )
            : null,
      );
    },
  );
}

const _accent = Color(0xFF237F7D);

class _ApprovedLocumDetails extends StatefulWidget {
  const _ApprovedLocumDetails({this.service});
  final LocumProfileService? service;

  @override
  State<_ApprovedLocumDetails> createState() => _ApprovedLocumDetailsState();
}

class _ApprovedLocumDetailsState extends State<_ApprovedLocumDetails> {
  late final LocumProfileService _service =
      widget.service ?? LocumProfileService.instance;
  late final String? _uid = _service.currentUid;
  late final Future<LocumProfileData?>? _profile = _uid == null
      ? null
      : _service.load(_uid!, requireServer: true);

  @override
  Widget build(BuildContext context) => VerificationDetailsCard(
    accent: _accent,
    title: 'Personal Information',
    icon: Icons.person_outline,
    child: _buildDetails(),
  );

  Widget _buildDetails() {
    if (_profile == null) return const Text('Sign in to view your details.');
    return FutureBuilder<LocumProfileData?>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          );
        }
        final profile = snapshot.data;
        if (snapshot.hasError ||
            profile == null ||
            _service.currentUid != _uid ||
            profile.verificationStatus != 'approved') {
          return const Text('Unable to load verification details.');
        }
        const icons = {
          'Full Name': Icons.person_outline,
          'Email': Icons.mail_outline,
          'NRIC': Icons.credit_card,
          'Date of Birth': Icons.calendar_today_outlined,
          'Highest Education': Icons.school_outlined,
          'Course': Icons.menu_book_outlined,
          'Phone Number': Icons.phone_outlined,
          'Gender': Icons.badge_outlined,
        };
        return Column(
          children: [
            for (final entry in icons.entries)
              if (profile.fields[entry.key] case final value?
                  when value.isNotEmpty)
                VerificationDetailRow(
                  accent: _accent,
                  icon: entry.value,
                  label: entry.key == 'Email' ? 'Email Address' : entry.key,
                  value: entry.key == 'NRIC' ? _maskedNric(value) : value,
                ),
          ],
        );
      },
    );
  }

  String _maskedNric(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length <= 4) return '••••';
    final visible = digits.substring(digits.length - 4);
    return '••••••••$visible';
  }
}
