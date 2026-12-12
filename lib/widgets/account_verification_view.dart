import 'package:flutter/material.dart';

class AccountVerificationView extends StatelessWidget {
  const AccountVerificationView({
    super.key,
    required this.accent,
    required this.background,
    required this.title,
    required this.message,
    required this.icon,
    this.statusColor,
    this.pending = false,
    this.rejected = false,
    this.approved = false,
    this.details,
    this.onCompleteProfile,
  });

  final Color accent;
  final Color background;
  final String title;
  final String message;
  final IconData icon;
  final Color? statusColor;
  final bool pending;
  final bool rejected;
  final bool approved;
  final Widget? details;
  final VoidCallback? onCompleteProfile;

  @override
  Widget build(BuildContext context) {
    final centered = pending || rejected;
    final badgeColor = statusColor ?? accent;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text('Account Verification'),
        centerTitle: true,
        backgroundColor: accent,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Align(
          alignment: centered ? Alignment.center : Alignment.topCenter,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, centered ? 24 : 28, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.09),
                          shape: BoxShape.circle,
                        ),
                        child: CircleAvatar(
                          radius: 36,
                          backgroundColor: badgeColor.withValues(alpha: 0.13),
                          foregroundColor: badgeColor,
                          child: Icon(icon, size: 44),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF49565A)),
                    ),
                    if (details case final details?) ...[
                      const SizedBox(height: 24),
                      details,
                    ],
                    if (approved) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.support_agent, color: accent),
                            const SizedBox(height: 8),
                            Text(
                              'Need to update your details?',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'If you wish to update your profile details, please contact our hotline.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF49565A)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (onCompleteProfile != null) ...[
                      const SizedBox(height: 24),
                      Center(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: onCompleteProfile,
                          child: Text(
                            rejected
                                ? 'Resubmit Verification'
                                : 'Complete Your Profile',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VerificationDetailsCard extends StatelessWidget {
  const VerificationDetailsCard({
    super.key,
    required this.accent,
    required this.title,
    required this.icon,
    required this.child,
  });

  final Color accent;
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: accent.withValues(alpha: 0.18)),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, color: accent),
        const SizedBox(height: 6),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class VerificationDetailRow extends StatelessWidget {
  const VerificationDetailRow({
    super.key,
    required this.accent,
    required this.icon,
    required this.label,
    required this.value,
  });

  final Color accent;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xFFE5EBEA))),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: accent, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Color(0xFF526065)),
              ),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    ),
  );
}
