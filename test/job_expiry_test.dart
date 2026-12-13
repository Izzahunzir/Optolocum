import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optolocum/services/job_expiry.dart';

void main() {
  final start = DateTime.utc(2026, 12, 13, 1, 5);
  final job = {
    'jobDate': Timestamp.fromDate(DateTime.utc(2026, 12, 12, 16)),
    'startTime': '09:05',
    'status': 'available',
  };

  test('an open feed refreshes without a database change', () async {
    final source = StreamController<Map<String, dynamic>>();
    var now = start.subtract(const Duration(milliseconds: 10));
    final statuses =
        atShiftStarts(source.stream, (value) => [value], clock: () => now)
            .map((value) {
              final status = jobStatus(value, now: now);
              now = start;
              return status;
            })
            .take(2)
            .toList();
    source.add(job);
    expect(await statuses.timeout(const Duration(seconds: 2)), [
      'available',
      'expired',
    ]);
    await source.close();
  });

  test('applications close at the Malaysian start minute', () {
    expect(shiftStart(job), start);
    expect(
      jobStatus(job, now: start.subtract(const Duration(seconds: 1))),
      'available',
    );
    expect(jobStatus(job, now: start), 'expired');
    expect(jobStatus(job, now: start.add(const Duration(days: 1))), 'expired');
    for (final status in ['filled', 'deleted', 'expired']) {
      expect(jobStatus({...job, 'status': status}, now: start), status);
    }
  });
}
