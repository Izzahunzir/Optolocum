import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

// Shifts use Malaysian civil time, independent of the viewer's device zone.
const malaysiaOffset = Duration(hours: 8);

DateTime? shiftStart(Map<String, dynamic> job) {
  final date = job['jobDate'];
  final time = job['startTime'];
  if (date is! Timestamp ||
      time is! String ||
      !RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(time)) {
    return null;
  }
  final day = date.toDate().toUtc().add(malaysiaOffset);
  final parts = time.split(':');
  return DateTime.utc(
    day.year,
    day.month,
    day.day,
    int.parse(parts.first),
    int.parse(parts.last),
  ).subtract(malaysiaOffset);
}

String jobStatus(Map<String, dynamic> job, {DateTime? now}) {
  final status = job['status'];
  if (status != 'available') return status is String ? status : 'unknown';
  final start = shiftStart(job);
  return start != null && !start.isAfter(now ?? DateTime.now())
      ? 'expired'
      : 'available';
}

// Re-evaluate open views at the next start even without a Firestore write.
Stream<T> atShiftStarts<T>(
  Stream<T> source,
  Iterable<Map<String, dynamic>> Function(T) jobs, {
  DateTime Function() clock = DateTime.now,
}) => Stream.multi((out) {
  Timer? timer;
  void emit(T event) {
    timer?.cancel();
    final now = clock();
    DateTime? next;
    for (final job in jobs(event)) {
      if (job['status'] != 'available') continue;
      final start = shiftStart(job);
      if (start != null &&
          start.isAfter(now) &&
          (next == null || start.isBefore(next))) {
        next = start;
      }
    }
    out.add(event);
    if (next != null) {
      // Keep long delays within browser timer limits.
      final delay = next.difference(now);
      timer = Timer(
        delay > const Duration(days: 20) ? const Duration(days: 20) : delay,
        () => emit(event),
      );
    }
  }

  final subscription = source.listen(
    emit,
    onError: (Object error, StackTrace stack) {
      timer?.cancel();
      out.addError(error, stack);
    },
    onDone: () {
      timer?.cancel();
      out.close();
    },
  );
  out.onCancel = () {
    timer?.cancel();
    return subscription.cancel();
  };
});
