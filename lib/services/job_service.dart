import 'job_state.dart';
import 'job_expiry.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'real_backend_workflows.dart';
import 'real_account_permission.dart';

class InvalidShiftStart implements Exception {}

class JobService {
  JobService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  Future<String> createJob({
    required String placeName,
    required String location,
    required String state,
    required String role,
    required int vacancies,
    required DateTime jobDate,
    required String startTime,
    required String endTime,
    required double payRate,
    required String payRateUnit,
    required String jobDescription,
    required String contactPerson,
    required String contactNumber,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please log in before posting a job.');
    }

    if (realBackendEnabled)
      await requireApprovedAccount(_auth, _firestore, 'practice_owner');

    if (!jobStates.contains(state)) {
      throw ArgumentError.value(state, 'state', 'Select a state or federal territory');
    }
    final date = Timestamp.fromDate(jobDate);
    final start = shiftStart({'jobDate': date, 'startTime': startTime});
    if (start == null || !start.isAfter(DateTime.now())) {
      throw InvalidShiftStart();
    }

    final document = await _firestore.collection('job_postings').add({
      'clinicOwnerId': user.uid,
      'placeName': placeName,
      'location': location,
      'state': state,
      'role': role,
      'vacancies': vacancies,
      'filledVacancies': 0,
      'jobDate': date,
      'startTime': startTime,
      'endTime': endTime,
      'payRate': payRate,
      'payRateUnit': payRateUnit,
      'jobDescription': jobDescription,
      'contactPerson': contactPerson,
      'contactNumber': contactNumber,
      'status': 'available',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return document.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getMyJobs() {
    final user = _auth.currentUser;

    if (user == null) {
      return const Stream.empty();
    }

    return atShiftStarts(
      _firestore
          .collection('job_postings')
          .where('clinicOwnerId', isEqualTo: user.uid)
          .snapshots(),
      (snapshot) => snapshot.docs.map((doc) => doc.data()),
    );
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getAvailableJobs() {
    return atShiftStarts(
      _firestore
          .collection('job_postings')
          .where('status', isEqualTo: 'available')
          .snapshots(),
      (snapshot) => snapshot.docs.map((doc) => doc.data()),
    );
  }
}
