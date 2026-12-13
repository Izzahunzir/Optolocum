import '../../services/job_state.dart';
import '../../services/job_expiry.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:optolocum/services/job_service.dart';

import 'dart:async';

import 'CO_navigation.dart';
import 'CO_verification_status.dart';
import 'CO_mainpage.dart';
import 'CO_profile.dart';
import 'CO_locum_activity.dart';

class COJobPosting {
  const COJobPosting({
    this.jobId,
    this.createdAt,
    required this.placeName,
    required this.location,
    required this.role,
    this.vacancies = 1,
    required this.date,
    required this.start,
    required this.end,
    required this.pay,
    required this.payUnit,
    required this.description,
    required this.contactPerson,
    required this.contactNumber,
    this.imageUrl,
    this.applicantCount = 0,
    this.status = 'available',
  });
  final String placeName,
      location,
      role,
      payUnit,
      description,
      contactPerson,
      contactNumber;
  final DateTime date;
  final DateTime? createdAt;
  final TimeOfDay start, end;
  final double pay;
  final String? imageUrl;
  final String? jobId;
  final int applicantCount;
  final int vacancies;
  final String status;
  String get displayPlace => switch (status) {
    'deleted' => '$placeName (Deleted)',
    'expired' => '$placeName (Expired)',
    _ => placeName,
  };
  bool get isAvailable => status == 'available';
}

COJobPosting jobFromFirestore(Map<String, dynamic> data, {String? jobId}) {
  TimeOfDay parseTime(String value) {
    final parts = value.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  String formatPayUnit(String value) {
    switch (value) {
      case 'per_hour':
        return 'Per hour';
      case 'per_day':
        return 'Per day';
      case 'per_shift':
        return 'Per shift';
      default:
        return value;
    }
  }

  return COJobPosting(
    jobId: jobId,
    status: jobStatus(data),
    createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    placeName: data['placeName'] as String,
    location: data['location'] as String,
    role: data['role'] as String,
    vacancies: (data['vacancies'] as num?)?.toInt() ?? 1,
    date: (data['jobDate'] as Timestamp).toDate(),
    start: parseTime(data['startTime'] as String),
    end: parseTime(data['endTime'] as String),
    pay: (data['payRate'] as num).toDouble(),
    payUnit: formatPayUnit(data['payRateUnit'] as String),
    description: data['jobDescription'] as String,
    contactPerson: data['contactPerson'] as String,
    contactNumber: data['contactNumber'] as String,
  );
}

class COPostingJob extends StatefulWidget {
  const COPostingJob({super.key, this.jobService, this.jobsStream});

  final JobService? jobService;
  final Stream<List<COJobPosting>>? jobsStream;

  @override
  State<COPostingJob> createState() => _COPostingJobState();
}

class _COPostingJobState extends State<COPostingJob> {
  late final JobService _jobService = widget.jobService ?? JobService();
  late Stream<List<COJobPosting>> _jobsStream;
  bool _justPosted = false;
  Timer? _successTimer;

  Stream<List<COJobPosting>> _createJobsStream() =>
      widget.jobsStream ??
      _jobService.getMyJobs().map(
        (snapshot) => snapshot.docs
            .map((doc) => jobFromFirestore(doc.data(), jobId: doc.id))
            .toList(),
      );

  @override
  void initState() {
    super.initState();
    _jobsStream = _createJobsStream();
  }

  @override
  void didUpdateWidget(covariant COPostingJob oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jobsStream != widget.jobsStream ||
        oldWidget.jobService != widget.jobService) {
      _jobsStream = _createJobsStream();
    }
  }

  @override
  void dispose() {
    _successTimer?.cancel();
    super.dispose();
  }

  Future<void> _create(BuildContext context) async {
    if (coVerificationStatus.value != COVerificationStatus.approved) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Account verification required'),
          content: const Text('You can explore the app while your account is being reviewed. Your account must be approved before you can post a job.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
      return;
    }
    final posting = await showDialog<COJobPosting>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PostingForm(jobService: _jobService),
    );

    if (posting == null || !mounted) return;

    if (!mounted) return;
    setState(() => _justPosted = true);
    _successTimer?.cancel();
    _successTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _justPosted = false);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF2FAFE),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: const Text(
        'Job Posting',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      centerTitle: true,
      backgroundColor: const Color(0xFF3B4E92),
      foregroundColor: Colors.white,
    ),
    body: StreamBuilder<List<COJobPosting>>(
      stream: _jobsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Failed to load jobs: ${snapshot.error}'));
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final jobs = snapshot.data!;

        return LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 640,
                  minHeight: (constraints.maxHeight - 44).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_justPosted)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDEFFDE),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check,
                                color: Color(0xFF239D32),
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Job Added Successfully!',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF237F3A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const Text(
                      'My Jobs Postings',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Manage your locum job postings',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 20),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Card(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.description,
                                    color: Color(0xFF9B89ED),
                                  ),
                                  const SizedBox(width: 14),
                                  Text(
                                    '${jobs.where((job) => job.isAvailable).length}',
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                ],
                              ),
                              const Text(
                                'Active Postings',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (jobs.isEmpty) ...[
                      const SizedBox(height: 64),
                      const Center(
                        child: SizedBox(
                          width: 112,
                          height: 112,
                          child: Stack(
                            children: [
                              Icon(
                                Icons.description_rounded,
                                size: 106,
                                color: Color(0xFF9B89ED),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 4,
                                child: Icon(
                                  Icons.search,
                                  size: 46,
                                  color: Color(0xFF263C80),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),
                      const Text(
                        'You haven’t posted any locum jobs yet',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Find qualified optometrists and staff by\ncreating your first job posting',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 40),
                    ] else ...[
                      const SizedBox(height: 22),
                      const Text(
                        'Posting History',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ...jobs.map((job) => COPostedJobCard(job: job)),
                      const SizedBox(height: 20),
                    ],
                    Center(
                      child: ElevatedButton.icon(
                        onPressed: () => _create(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF263C80),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('Create Job Posting'),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
    bottomNavigationBar: CONavigation(
      postingSelected: true,
      onPosting: () => _create(context),
      onHome: () => Navigator.pushAndRemoveUntil(
        context,
        COMainPage.route(),
        (route) => route.isFirst,
      ),
      onProfile: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const COProfile()),
      ),
    ),
  );
}

class COPostedJobCard extends StatelessWidget {
  const COPostedJobCard({super.key, required this.job});
  final COJobPosting job;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF172441);
    Widget detail(
      IconData icon,
      String text, {
      String? caption,
      bool bold = true,
      bool centerVertically = false,
    }) => Row(
      crossAxisAlignment: centerVertically
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 26, color: ink),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              if (caption != null)
                Text(caption, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
    );
    final minutes =
        job.end.hour * 60 +
        job.end.minute -
        job.start.hour * 60 -
        job.start.minute;
    final hours = minutes / 60;
    final duration = hours == hours.roundToDouble()
        ? hours.toInt().toString()
        : hours.toStringAsFixed(1);
    final badge = StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: job.jobId == null
          ? const Stream.empty()
          : FirebaseFirestore.instance
                .collection('applications')
                .where('jobId', isEqualTo: job.jobId)
                .where(
                  'clinicOwnerId',
                  isEqualTo: FirebaseAuth.instance.currentUser!.uid,
                )
                .snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length ?? 0;

        return InkWell(
          onTap: job.jobId == null
              ? null
              : () {
                  Navigator.push(
                    context,
                  MaterialPageRoute<void>(
                      builder: (_) => COLocumActivity(
                        jobId: job.jobId,
                    ),
                  ),
                );
              },
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF263C80),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.groups_outlined,
                  size: 25,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  '$count locum applied',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: const Color(0xFFDDF0FF),
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.role,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      detail(
                        Icons.business_outlined,
                        job.displayPlace,
                        centerVertically: true,
                      ),
                      const SizedBox(height: 6),
                      detail(
                        Icons.location_on_outlined,
                        job.location,
                        bold: false,
                        centerVertically: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 10,
                  child: detail(
                    Icons.calendar_today_outlined,
                    MaterialLocalizations.of(context)
                        .formatMediumDate(job.date),
                    caption: '(One day)',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 13,
                  child: detail(
                    Icons.access_time,
                    '${job.start.format(context)} - ${job.end.format(context)}',
                    caption: '($duration hrs)',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            detail(
              Icons.account_balance_wallet_outlined,
              'RM ${job.pay.toStringAsFixed(2)} ${job.payUnit.toLowerCase()}',
              centerVertically: true,
            ),
            const SizedBox(height: 20),
            detail(
              Icons.person_outline,
              job.contactPerson,
              bold: false,
              centerVertically: true,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 340 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      detail(
                        Icons.phone_outlined,
                        job.contactNumber,
                        bold: false,
                        centerVertically: true,
                      ),
                      const SizedBox(height: 10),
                      Align(alignment: Alignment.centerRight, child: badge),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(
                      child: detail(
                        Icons.phone_outlined,
                        job.contactNumber,
                        bold: false,
                        centerVertically: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    badge,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PostingForm extends StatefulWidget {
  const _PostingForm({required this.jobService});

  final JobService jobService;
  @override
  State<_PostingForm> createState() => _PostingFormState();
}

class _PostingFormState extends State<_PostingForm> {
  final _key = GlobalKey<FormState>();
  final _values = <String, String>{};
  final _dateText = TextEditingController();
  final _startText = TextEditingController();
  final _endText = TextEditingController();
  DateTime? _date;
  TimeOfDay? _start, _end;
  static const _ownerBlue = Color(0xFF263C80);
  String _unit = 'Per hour';
  bool _saving = false;
  String? _saveError;

  @override
  void dispose() {
    _dateText.dispose();
    _startText.dispose();
    _endText.dispose();
    super.dispose();
  }

  InputDecoration decoration({IconData? icon, String? prefix}) =>
      InputDecoration(
        isDense: true,
        prefixIcon: icon == null ? null : Icon(icon, size: 20),
        prefixText: prefix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      );
  Widget label(String text, Widget input) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: const TextStyle(fontSize: 13, color: Color(0xFF555555)),
        ),
        const SizedBox(height: 7),
        input,
      ],
    ),
  );
  Widget field(
    String name, {
    IconData? icon,
    int lines = 1,
    TextInputType? type,
  }) => label(
    name,
    TextFormField(
      decoration: decoration(
        icon: icon,
        prefix: name == 'Pay Rate' ? 'RM ' : null,
      ),
      maxLines: lines,
      keyboardType: type,
      onSaved: (value) => _values[name] = value!.trim(),
      validator: (value) {
        if ((value ?? '').trim().isEmpty) return 'Required';
        if (name == 'Pay Rate') {
          final amount = double.tryParse(value!.trim());
          if (amount == null || !amount.isFinite || amount <= 0) {
            return 'Enter a positive rate';
          }
        }

        if (name == 'Number of Vacancies') {
          final vacancies = int.tryParse(value!.trim());

        if (vacancies == null || vacancies < 1) {
          return 'Enter a valid number of vacancies';
        }
      }

        if (name == 'Contact Number' &&
            !RegExp(r'^\+?[0-9]{7,15}$')
                .hasMatch(value!.replaceAll(RegExp(r'[\s()-]'), ''))) {
          return 'Enter a valid number';
        }
        return null;
      },
    ),
  );
  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Text(
      title,
      style: const TextStyle(
        color: Color(0xFF263C80),
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Future<void> pickDate() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final selected = await showDatePicker(
      context: context,
      helpText: 'Select the locum’s starting date',
      initialDate: _date ?? now,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (selected != null && mounted) {
      setState(() {
        _date = selected;
        _dateText.text = MaterialLocalizations.of(context)
            .formatMediumDate(selected);
      });
    }
  }

  Future<void> pickTime(bool start) async {
    final selected = await showTimePicker(
      context: context,
      initialTime:
          (start ? _start : _end) ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (selected != null && mounted) {
      setState(() {
        if (start) {
          _start = selected;
          _startText.text = selected.format(context);
        } else {
          _end = selected;
          _endText.text = selected.format(context);
        }
      });
    }
  }

  Future<void> submit() async {
    if (_saving || !_key.currentState!.validate()) return;
    _key.currentState!.save();
    final posting = COJobPosting(
      placeName: _values['Place Name']!,
      location: _values['Location']!,
      role: _values['Role']!,
      vacancies: int.parse(_values['Number of Vacancies']!),
      date: _date!,
      start: _start!,
      end: _end!,
      pay: double.parse(_values['Pay Rate']!),
      payUnit: _unit,
      description: _values['Basic Job Description']!,
      contactPerson: _values['Contact Person']!,
      contactNumber: _values['Contact Number']!,
    );
    setState(() {
      _saving = true;
      _saveError = null;
    });
    String formatTime(TimeOfDay time) =>
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    try {
      await widget.jobService.createJob(
        placeName: posting.placeName,
        location: posting.location,
        state: _values['State']!,
        role: posting.role,
        vacancies: posting.vacancies,
        jobDate: posting.date,
        startTime: formatTime(posting.start),
        endTime: formatTime(posting.end),
        payRate: posting.pay,
        payRateUnit: switch (_unit) {
          'Per hour' => 'per_hour',
          'Per day' => 'per_day',
          'Per shift' => 'per_shift',
          _ => throw StateError('Unsupported rate unit'),
        },
        jobDescription: posting.description,
        contactPerson: posting.contactPerson,
        contactNumber: posting.contactNumber,
      );
      if (mounted) Navigator.pop(context, posting);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = error is InvalidShiftStart
            ? 'Choose a future shift start time (Malaysia time).'
            : error is FirebaseException && error.code == 'permission-denied'
            ? 'Only active, verified Practice Owner accounts can post jobs. Check your verification or contact support.'
            : 'Failed to post job. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Create Job Posting',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close job form',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                'Fill in the details below to post your locum job',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              section('1. Company Information'),
              field('Place Name'),
              field('Location', icon: Icons.location_on_outlined),
              label(
                'State',
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  menuMaxHeight: (MediaQuery.sizeOf(context).height * 0.4)
                      .clamp(0.0, 208.0)
                      .toDouble(),
                  barrierDismissible: true,
                  hint: const Text('Select state or federal territory'),
                  dropdownColor: const Color(0xFFDDF0FF),
                  iconEnabledColor: _ownerBlue,
                  decoration: decoration(icon: Icons.map_outlined).copyWith(
                    prefixIconColor: _ownerBlue,
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: _ownerBlue, width: 2),
                    ),
                  ),
                  items: [
                    for (final state in jobStates)
                      DropdownMenuItem(value: state, child: Text(state)),
                  ],
                  style: const TextStyle(fontSize: 13, color: _ownerBlue),
                  onChanged: _saving ? null : (_) {},
                  onSaved: (value) => _values['State'] = value!,
                  validator: (value) => value == null
                      ? 'Select a state or federal territory'
                      : null,
                ),
              ),
              section('2. Job Details'),
              field('Role'),
              field(
                'Number of Vacancies',
                icon: Icons.groups_outlined,
                type: TextInputType.number,
              ),
              label(
                'Starting Date (Locum)',
                TextFormField(
                  controller: _dateText,
                  readOnly: true,
                  onTap: pickDate,
                  decoration: decoration(icon: Icons.calendar_today_outlined),
                  validator: (_) =>
                      _date == null ? 'Select the locum’s starting date' : null,
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: label(
                      'Start Time',
                      TextFormField(
                        controller: _startText,
                        readOnly: true,
                        onTap: () => pickTime(true),
                        decoration: decoration(icon: Icons.access_time),
                        validator: (_) =>
                            _start == null ? 'Select start time' : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: label(
                      'End Time',
                      TextFormField(
                        controller: _endText,
                        readOnly: true,
                        onTap: () => pickTime(false),
                        decoration: decoration(icon: Icons.access_time),
                        validator: (_) {
                          if (_end == null) return 'Select end time';
                          if (_start != null &&
                              _end!.hour * 60 + _end!.minute <=
                                  _start!.hour * 60 + _start!.minute) {
                            return 'Must be after start';
                          }
                          return null;
                        },
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: field(
                      'Pay Rate',
                      type: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: label(
                      'Rate Unit',
                      DropdownButtonFormField<String>(
                        initialValue: _unit,
                        isExpanded: true,
                        decoration: decoration(),
                        items: const ['Per hour', 'Per day', 'Per shift']
                            .map(
                              (unit) => DropdownMenuItem(
                                value: unit,
                                child: Text(
                                  unit,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) => _unit = value!,
                      ),
                    ),
                  ),
                ],
              ),
              section('3. Job Description'),
              field(
                'Basic Job Description',
                lines: 4,
                type: TextInputType.multiline,
              ),
              section('4. Contact'),
              field('Contact Person', icon: Icons.person_outline),
              field(
                'Contact Number',
                icon: Icons.phone_outlined,
                type: TextInputType.phone,
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 8),
                Text(_saveError!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF263C80),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.send_outlined, size: 18),
                      label: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Post Job'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
