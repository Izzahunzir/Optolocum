import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optolocum/features/clinic_owner/CO_account_verification.dart';
import 'package:optolocum/features/clinic_owner/CO_verification_status.dart';
import 'package:optolocum/features/locum/L_account_verification.dart';
import 'package:optolocum/features/locum/L_profile_data.dart';

void main() {
  for (final clinic in [false, true]) {
    final role = clinic ? 'clinic' : 'locum';
    testWidgets('Centers pending and rejected verification for $role', (
      tester,
    ) async {
      final ownerStatus = coVerificationStatus.value;
      final locumStatus = locumVerificationStatus.value;
      addTearDown(() {
        coVerificationStatus.value = ownerStatus;
        locumVerificationStatus.value = locumStatus;
      });
      coVerificationStatus.value = COVerificationStatus.pending;
      locumVerificationStatus.value = LocumVerificationStatus.pending;
      await tester.pumpWidget(
        MaterialApp(
          home: clinic
              ? const COAccountVerification()
              : const LAccountVerification(),
        ),
      );
      final screen = tester.getRect(find.byType(Scaffold));
      final top = tester.getBottomLeft(find.byType(AppBar)).dy;
      final badge = tester.getRect(find.byType(CircleAvatar)).inflate(8);
      final message = tester.getRect(
        find.text('Your $role information is awaiting review.'),
      );
      expect(badge.center.dx, screen.center.dx);
      expect(
        tester.getCenter(find.text('Pending Verification')).dx,
        screen.center.dx,
      );
      expect(message.center.dx, screen.center.dx);
      expect(
        (badge.top + message.bottom) / 2,
        closeTo((top + screen.bottom) / 2, 1),
      );

      coVerificationStatus.value = COVerificationStatus.rejected;
      locumVerificationStatus.value = LocumVerificationStatus.rejected;
      await tester.pumpAndSettle();
      final rejectedBadge = tester
          .getRect(find.byType(CircleAvatar))
          .inflate(8);
      final button = tester.getRect(find.byType(FilledButton));
      expect(button.center.dx, screen.center.dx);
      expect(
        tester.getCenter(find.text('Verification Needs Attention')).dx,
        screen.center.dx,
      );
      expect(
        tester
            .getCenter(find.textContaining('Your account was not approved'))
            .dx,
        screen.center.dx,
      );
      expect(
        (rejectedBadge.top + button.bottom) / 2,
        closeTo((top + screen.bottom) / 2, 1),
      );
    });
  }
}
