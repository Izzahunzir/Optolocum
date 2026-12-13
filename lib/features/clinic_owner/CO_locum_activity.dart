import '../../services/job_expiry.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../services/application_service.dart';
import '../../services/messaging_services.dart';
import '../../services/notification_service.dart';
import 'CO_verification_status.dart';
import 'CO_messages.dart';
import 'CO_notifications.dart';

import 'CO_mainpage.dart';
import 'CO_navigation.dart';
import 'CO_profile.dart';

enum COLocumActivityStatus { pending, current, completed }

/// An application joined with its applicant and clinic-owned job posting.
class COLocumApplication {
  const COLocumApplication({
    required this.id,
    required this.jobId,
    required this.clinicOwnerId,
    required this.status,
    required this.name,
    required this.qualification,
    required this.verificationStatus,
    required this.jobDate,
    required this.time,
    required this.location,
    required this.position,
    this.timestamp = '',
    this.locumId = '',
    this.appliedAt,
    this.rating,
    this.reviewCount = 0,
    this.avatarUrl,
    this.isRejected = false,
    this.isExpired = false,
  });
  final String id,
      jobId,
      clinicOwnerId,
      name,
      qualification,
      jobDate,
      time,
      location,
      position,
      timestamp;
  final COLocumActivityStatus status;
  final String locumId;
  final String verificationStatus;
  final DateTime? appliedAt;
  final double? rating;
  final int reviewCount;
  final String? avatarUrl;
  final bool isRejected, isExpired;
}

class COLocumActivity extends StatelessWidget {
  const COLocumActivity({
    super.key,
    this.jobId,
    this.clinicOwnerId,
    this.authStream,
    this.applications = const [],
    this.onApprove,
    this.onReject,
    this.onMessage,
  });
  // Retained for source compatibility. Live data always uses the authenticated
  // owner; supplied applications and action callbacks are not used.
  final String? jobId;
  final String? clinicOwnerId;
  final Stream<User?>? authStream;
  final List<COLocumApplication> applications;

  /// Reserved for future backend integration; all actions remain disabled.
  final ValueChanged<COLocumApplication>? onApprove, onReject, onMessage;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: authStream ?? FirebaseAuth.instance.authStateChanges(),
    builder: (context, auth) {
      if (auth.hasError) {
        return _page(context, error: 'Unable to verify your session.');
      }
      if (auth.connectionState == ConnectionState.waiting) {
        return _page(context, loading: true);
      }
      final user = auth.data;
      if (user == null) {
        return _page(context, error: 'Please sign in to view applications.');
      }
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        key: ValueKey(user.uid),
        stream: FirebaseFirestore.instance
            .collection('applications')
            .where('clinicOwnerId', isEqualTo: user.uid)
            .snapshots(),
        builder: (context, snapshot) => _page(
          context,
          documents: snapshot.data?.docs ?? const [],
          loading: snapshot.connectionState == ConnectionState.waiting,
          error: snapshot.hasError
              ? 'Unable to load applications. Please try again later.'
              : null,
        ),
      );
    },
  );

  Widget _page(
    BuildContext context, {
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents = const [],
    bool loading = false,
    String? error,
  }) => DefaultTabController(
    length: 3,
    child: Scaffold(
      backgroundColor: const Color(0xFFF2FAFE),
      appBar: AppBar(
        automaticallyImplyLeading: jobId != null,
        title: const Text(
          'Locum Activity',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF3B4E92),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          const Material(
            color: Color(0xFFF2FAFE),
            child: TabBar(
              labelColor: Color(0xFF263C80),
              unselectedLabelColor: Color(0xFF263C80),
              indicatorColor: Color(0xFFFFAD45),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: 'Pending'),
                Tab(text: 'Current'),
                Tab(text: 'Completed'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: COLocumActivityStatus.values.map((status) {
                if (error != null) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(error, textAlign: TextAlign.center),
                    ),
                  );
                }
                if (loading) {
                  return const Center(child: CircularProgressIndicator());
                }
                final storedStatus = switch (status) {
                  COLocumActivityStatus.pending => 'pending',
                  COLocumActivityStatus.current => 'hired',
                  COLocumActivityStatus.completed => 'completed',
                };
                final items = documents.where((doc) {
                  final data = doc.data();

                  final matchesStatus =
                      data['status'] == storedStatus ||
                      (status == COLocumActivityStatus.completed &&
                          const {'rejected', 'expired'}.contains(data['status']));

                  final matchesJob = jobId == null || data['jobId'] == jobId;

                  return matchesStatus && matchesJob;
                }).toList();
                if (items.isEmpty) {
                  final message = switch (status) {
                    COLocumActivityStatus.pending =>
                      'No pending applications yet',
                    COLocumActivityStatus.current =>
                      'No current locum jobs yet',
                    COLocumActivityStatus.completed =>
                      'No completed locum jobs yet',
                  };
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ExcludeSemantics(
                            child: Icon(
                              Icons.person_rounded,
                              size: 96,
                              color: Color(0xFF262261),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            message,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF777777)),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(18),
                  itemCount: items.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 16),
                  itemBuilder: (context, index) => Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _FirestoreApplicationCard(
                        key: ValueKey(items[index].id),
                        document: items[index],
                        status: status,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: CONavigation(
        locumSelected: true,
        onLocum: () {},
        onHome: () => Navigator.of(context).pushAndRemoveUntil(
          COMainPage.route(),
          (route) => route.isFirst,
        ),
        onProfile: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const COProfile()),
        ),
      ),
    ),
  );
}

String _text(dynamic value, String fallback) =>
    value is String && value.trim().isNotEmpty ? value : fallback;

class _FirestoreApplicationCard extends StatelessWidget {
  const _FirestoreApplicationCard({
    super.key,
    required this.document,
    required this.status,
  });
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
  final COLocumActivityStatus status;

  @override
  Widget build(BuildContext context) {
    final data = document.data();
    final jobId = _text(data['jobId'], '');
    if (jobId.isEmpty) return _card(context, data, null, 'Job unavailable');
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('job_postings')
          .doc(jobId)
          .snapshots(),
      builder: (context, snapshot) {
        final job = snapshot.data?.data();
        final ownedJob =
            job != null && job['clinicOwnerId'] == data['clinicOwnerId']
            ? job
            : null;
        final fallback = snapshot.hasError
            ? 'Unable to load job'
            : snapshot.connectionState == ConnectionState.waiting
            ? 'Loading job…'
            : 'Job unavailable';
        return _card(
          context,
          data,
          snapshot.hasError ? null : ownedJob,
          fallback,
        );
      },
    );
  }

  Widget _card(
    BuildContext context,
    Map<String, dynamic> data,
    Map<String, dynamic>? job,
    String fallback,
  ) {
    final locumId = _text(data['locumId'], '');
    if (locumId.isEmpty) {
      return _applicantCard(
        context,
        data,
        job,
        fallback,
        ApplicantSummary.fromFirestore(null),
      );
    }
    return StreamBuilder<ApplicantSummary>(
      key: ValueKey('${document.id}:$locumId'),
      stream: ApplicationService().watchApplicantSummary(
        applicationId: document.id,
        locumId: locumId,
      ),
      builder: (context, snapshot) => _applicantCard(
        context,
        data,
        job,
        fallback,
        snapshot.hasError
            ? ApplicantSummary.fromFirestore(null)
            : snapshot.data ?? ApplicantSummary.fromFirestore(null),
        profileError: snapshot.hasError,
        profileLoading: snapshot.connectionState == ConnectionState.waiting,
      ),
    );
  }

  bool _hasJobEnded(Map<String, dynamic>? job) {
    if (job == null) return false;

    final jobDate = job['jobDate'];
    final endTime = job['endTime'];

    if (jobDate is! Timestamp || endTime is! String) {
      return false;
    }

    final parts = endTime.split(':');

    if (parts.length != 2) return false;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return false;
    }

    final date = jobDate.toDate();

    final jobEndDateTime = DateTime(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );

    return !DateTime.now().isBefore(jobEndDateTime);
  }

  Widget _applicantCard(
    BuildContext context,
    Map<String, dynamic> data,
    Map<String, dynamic>? job,
    String fallback,
    ApplicantSummary applicant, {
    bool profileError = false,
    bool profileLoading = false,
  }) {
    final localizations = MaterialLocalizations.of(context);
    final appliedAt = data['appliedAt'];
    final date = job?['jobDate'];
    final start = _text(job?['startTime'], '');
    final end = _text(job?['endTime'], '');
    return _ApplicationCard(
      hasJobEnded: _hasJobEnded(job),
      application: COLocumApplication(
        id: document.id,
        jobId: _text(data['jobId'], ''),
        clinicOwnerId: _text(data['clinicOwnerId'], ''),
        locumId: _text(data['locumId'], ''),
        status: status,
        isRejected: data['status'] == 'rejected',
        isExpired: data['status'] == 'expired',
        appliedAt: appliedAt is Timestamp ? appliedAt.toDate() : null,
        timestamp: appliedAt is Timestamp
            ? 'Applied on ${localizations.formatMediumDate(appliedAt.toDate())}'
            : 'Application date unavailable',
        name: profileError
            ? 'Applicant profile unavailable'
            : profileLoading
            ? 'Loading applicant...'
            : applicant.displayName,
        qualification: applicant.selfReportedQualification,
        verificationStatus: applicant.verificationStatus,
        jobDate: date is Timestamp
            ? localizations.formatMediumDate(date.toDate())
            : fallback,
        time: start.isNotEmpty && end.isNotEmpty ? '$start - $end' : fallback,
        location: _text(job?['location'], fallback),
        position: _text(job?['role'], fallback),
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.hasJobEnded,
  });

  final COLocumApplication application;
  final bool hasJobEnded;

  Future<void> _approveWithVacancyCheck() async {
    final firestore = FirebaseFirestore.instance;
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Please sign in again.');
    }

    final jobRef = firestore.collection('job_postings').doc(application.jobId);

    final applicationRef = firestore
        .collection('applications')
        .doc(application.id);

    await firestore.runTransaction((transaction) async {
      final profile = await transaction.get(
        firestore.collection('practice_owner_profiles').doc(user.uid),
      );
      if (profile.data()?['verificationStatus'] != 'approved') {
        throw StateError('Account approval is required before hiring.');
      }
      final jobSnapshot = await transaction.get(jobRef);
      final applicationSnapshot = await transaction.get(applicationRef);

      if (!jobSnapshot.exists || !applicationSnapshot.exists) {
        throw Exception('Job or application not found.');
      }

      final job = jobSnapshot.data()!;
      final applicationData = applicationSnapshot.data()!;

      if (job['clinicOwnerId'] != user.uid ||
          applicationData['clinicOwnerId'] != user.uid ||
          applicationData['jobId'] != application.jobId) {
        throw Exception('Unauthorized action.');
      }

      if (applicationData['status'] != 'pending') {
        throw Exception('This application is no longer pending.');
      }

      if (jobStatus(job) != 'available') {
        throw Exception('This job is no longer available.');
      }

      final vacancies = job['vacancies'];
      final filled = job['filledVacancies'];

      if (vacancies is! int || filled is! int || vacancies < 1 || filled < 0) {
        throw Exception('Invalid or missing vacancy information.');
      }

      if (filled >= vacancies) {
        throw Exception('All vacancies have been filled.');
      }

      final newFilled = filled + 1;

      transaction.update(applicationRef, {'status': 'hired'});

      transaction.update(jobRef, {
        'filledVacancies': newFilled,
        'lastApprovedApplicationId': application.id,
        'status': newFilled >= vacancies ? 'filled' : 'available',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      NotificationService(
        firestore: firestore,
        auth: FirebaseAuth.instance,
      ).addApplicationNotification(
        transaction: transaction,
        applicationId: applicationRef.id,
        jobId: application.jobId,
        recipientId: applicationData['locumId'] as String,
        senderId: user.uid,
        type: 'application_approved',
      );
    });
  }

  Future<void> _updateApplicationStatus(
    BuildContext context,
    String newStatus,
  ) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please sign in again.')));
      return;
    }

    if (application.clinicOwnerId != user.uid) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Unauthorized action.')));
      return;
    }

    if (newStatus == 'hired' &&
        coVerificationStatus.value != COVerificationStatus.approved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account approval is required before hiring.')),
      );
      return;
    }

    // Validate job end time before marking as completed
    if (newStatus == 'completed') {
      try {
        final jobSnapshot = await FirebaseFirestore.instance
            .collection('job_postings')
            .doc(application.jobId)
            .get();

        if (!context.mounted) return;

        final job = jobSnapshot.data();

        if (job == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Job information unavailable.')),
          );
          return;
        }

        final jobDate = job['jobDate'];
        final endTime = job['endTime'];

        if (jobDate is! Timestamp || endTime is! String) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invalid job schedule.')),
          );
          return;
        }

        final parts = endTime.split(':');

        if (parts.length != 2) return;

        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);

        if (hour == null ||
            minute == null ||
            hour < 0 ||
            hour > 23 ||
            minute < 0 ||
            minute > 59) {
          return;
        }

        final date = jobDate.toDate();

        final jobEnd = DateTime(date.year, date.month, date.day, hour, minute);

        if (DateTime.now().isBefore(jobEnd)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This job has not ended yet.')),
          );
          return;
        }
      } catch (e) {
        if (!context.mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to verify job end time: $e')),
        );
        return;
      }
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          newStatus == 'hired'
              ? 'Approve Application?'
              : newStatus == 'completed'
              ? 'Mark Job as Completed?'
              : 'Reject Application?',
        ),
        content: Text(
          newStatus == 'hired'
              ? 'Are you sure you want to approve this locum?'
              : newStatus == 'completed'
              ? 'Has this locum successfully completed the job?'
              : 'Are you sure you want to reject this application?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    try {
      
      if (newStatus == 'hired') {
        await _approveWithVacancyCheck();
      } else {
        final firestore = FirebaseFirestore.instance;
        final applicationRef = firestore
            .collection('applications')
            .doc(application.id);

        await firestore.runTransaction<void>((transaction) async {
          final snapshot = await transaction.get(applicationRef);
          final data = snapshot.data();

          if (data == null) {
            throw StateError('Application not found.');
          }

          if (FirebaseAuth.instance.currentUser?.uid != user.uid ||
              data['clinicOwnerId'] != user.uid ||
              data['jobId'] != application.jobId) {
            throw StateError('Unauthorized action.');
          }

          final validTransition =
              (data['status'] == 'pending' &&
                  newStatus == 'rejected') ||
              (data['status'] == 'hired' &&
                  newStatus == 'completed');

          if (!validTransition) {
            throw StateError('Invalid application status transition.');
          }

          transaction.update(applicationRef, {
            'status': newStatus,
          });

          NotificationService(
            firestore: firestore,
            auth: FirebaseAuth.instance,
          ).addApplicationNotification(
            transaction: transaction,
            applicationId: applicationRef.id,
            jobId: application.jobId,
            recipientId: data['locumId'] as String,
            senderId: user.uid,
            type: newStatus == 'rejected'
                ? 'application_rejected'
                : 'job_completed',
          );
        });
      }

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'hired'
                ? 'Application approved successfully!'
                : newStatus == 'completed'
                ? 'Job marked as completed successfully!'
                : 'Application rejected successfully!',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update application: $e')),
      );
    }
  }

  Future<void> _openConversation(BuildContext context) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null || uid != application.clinicOwnerId) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Unauthorized action.')));
      return;
    }

    try {
      final service = MessagingService();

      final conversationId = await service.getOrCreateConversation(
        application.id,
      );

      if (!context.mounted) return;

      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => COMessages(
            conversation: COConversation(
              id: conversationId,
              clinicOwnerId: uid,
              applicantName: application.name,
              preview: '',
              jobId: application.jobId,
            ),
            liveMessaging: true,
          ),
        ),
      );
    } catch (_) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open conversation. Please try again.'),
        ),
      );
    }
  }

  void _showLocumDetails(BuildContext context) {
    final applicant = application;
    final completions = FirebaseFirestore.instance
        .collection('applications')
        .doc(applicant.id)
        .snapshots()
        .map((snapshot) {
          final data = snapshot.data();
          final count = data?['locumsCompleted'];
          if (data?['locumId'] != applicant.locumId ||
              data?['clinicOwnerId'] != FirebaseAuth.instance.currentUser?.uid ||
              count is! int || count < 0) return null;
          return count;
        });

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Locum Details',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              Text('Full Name: ${applicant.name}'),
              const SizedBox(height: 12),
              StreamBuilder<int?>(
                stream: completions,
                builder: (context, snapshot) => Text(
                  'Locums Completed: ${snapshot.data ?? '—'}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
              Text('Qualification: ${applicant.qualification}'),
              const SizedBox(height: 12),
              const Text(
                'Account Verification',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    applicant.verificationStatus == 'verified'
                        ? Icons.verified
                        : applicant.verificationStatus == 'pending'
                        ? Icons.access_time
                        : Icons.info_outline,
                    color: applicant.verificationStatus == 'verified'
                        ? Colors.green
                        : applicant.verificationStatus == 'pending'
                        ? Colors.orange
                        : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    applicant.verificationStatus == 'verified'
                        ? 'Verified'
                        : applicant.verificationStatus == 'pending'
                        ? 'Pending Verification'
                        : 'Unverified',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Position Applied: ${applicant.position}'),
              const SizedBox(height: 12),
              Text('Job Date: ${applicant.jobDate}'),
              const SizedBox(height: 12),
              Text('Working Hours: ${applicant.time}'),
              const SizedBox(height: 12),
              Text('Location: ${applicant.location}'),
              const SizedBox(height: 12),
              const Text(
                'Qualification information is self-reported and has not been independently verified.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final applicant = application;

    Widget detail(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: Colors.grey),
          const SizedBox(width: 10),
          SizedBox(
            width: 66,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF777777)),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );

    Widget action(
      String label,
      IconData icon,
      Color color,
      ValueChanged<COLocumApplication>? callback,
    ) => OutlinedButton.icon(
      onPressed: callback == null ? null : () => callback(application),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(
          color: callback == null ? Colors.grey.shade300 : color,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );

    return InkWell(
      onTap: () => _showLocumDetails(context),
      borderRadius: BorderRadius.circular(5),
      child: Card(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (applicant.timestamp.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    applicant.timestamp,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF666666),
                    ),
                  ),
                ),

              const SizedBox(height: 8),

              Row(
                children: [
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: ClipOval(
                      child: applicant.avatarUrl == null
                          ? const ColoredBox(
                              color: Color(0xFFECEDF6),
                              child: Icon(
                                Icons.person,
                                size: 36,
                                color: Color(0xFF263C80),
                              ),
                            )
                          : Image.network(
                              applicant.avatarUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, error, stack) =>
                                  const Icon(Icons.person, size: 36),
                            ),
                    ),
                  ),

                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          applicant.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 3),

                        Text(
                          applicant.qualification,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF666666),
                          ),
                        ),

                        const SizedBox(height: 3),

                        if (applicant.isRejected || applicant.isExpired) ...[
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: applicant.isExpired ? Colors.orange.shade50 : Colors.red.shade50,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              applicant.isExpired ? 'Expired' : 'Rejected',
                              style: TextStyle(
                                color: applicant.isExpired ? Colors.orange.shade900 : Colors.red.shade700,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                        ],

                        // Completed application status
                        if (applicant.status ==
                                COLocumActivityStatus.completed &&
                            !applicant.isRejected && !applicant.isExpired) ...[
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'Completed',
                              style: TextStyle(
                                color: Colors.green.shade700,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                        ],

                        if (applicant.rating != null)
                          Row(
                            children: [
                              const Icon(
                                Icons.star,
                                size: 15,
                                color: Color(0xFFFFBC00),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '${applicant.rating!.toStringAsFixed(1)} (${applicant.reviewCount} reviews)',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF666666),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),

              detail(
                Icons.calendar_today_outlined,
                'Job Date',
                applicant.jobDate,
              ),
              detail(Icons.access_time, 'Time', applicant.time),
              detail(
                Icons.location_on_outlined,
                'Location',
                applicant.location,
              ),
              detail(
                Icons.description_outlined,
                'Position',
                applicant.position,
              ),

              const SizedBox(height: 8),

              // Pending: Approve / Reject
              if (applicant.status == COLocumActivityStatus.pending)
                Row(
                  children: [
                    Expanded(
                      child: action(
                        'Reject',
                        Icons.close,
                        Colors.red,
                        (_) => _updateApplicationStatus(context, 'rejected'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: action(
                        'Approve',
                        Icons.check,
                        const Color(0xFF00A83B),
                        (_) => _updateApplicationStatus(context, 'hired'),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),

              if (applicant.status == COLocumActivityStatus.current) ...[
                action(
                  'Mark as Completed',
                  Icons.check_circle_outline,
                  const Color(0xFF00A83B),
                  hasJobEnded
                      ? (_) => _updateApplicationStatus(context, 'completed')
                      : null,
                ),
                const SizedBox(height: 8),
              ],

              action(
                'Message',
                Icons.chat_bubble_outline,
                const Color(0xFF263C80),
                (_) => _openConversation(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
