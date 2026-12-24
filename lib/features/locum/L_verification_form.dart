import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'dart:async';

import '../../services/locum_profile_service.dart';
import '../../services/verification_submission.dart';
import '../../services/real_backend_workflows.dart';
import '../../services/real_backend_client.dart';

import 'L_mainpage.dart';
import 'L_profile_data.dart';

class LVerificationForm extends StatefulWidget {
  const LVerificationForm({
    super.key,
    this.signupEmail = '',
    this.signupPhone = '',
    this.displayName = '',
    this.submissions,
    this.profileService,
    this.pickDocument,
    this.onSubmitted,
    this.mandatory = false,
  });
  final String displayName;
  final String signupEmail;
  final String signupPhone;

  final VerificationSubmissionClient? submissions;
  final LocumProfileService? profileService;
  final Future<XFile?> Function()? pickDocument;
  final VoidCallback? onSubmitted;
  final bool mandatory;

  @override
  State<LVerificationForm> createState() => _LVerificationFormState();
}

class _LVerificationFormState extends State<LVerificationForm> {
  VerificationSubmissionClient get _submissions =>
      widget.submissions ??
      realBackendWorkflows ??
      const DisabledVerificationSubmissions();
  static const _genders = ['Male', 'Female'];
  final _hints = <String, String>{
    'Full Name': 'Nur Aina Binti Ahmad',
    'Email': 'aina@example.com',
    'NRIC': '990101-14-1234',
    'Phone Number': '012-345 6789',
    'Gender': 'Select gender',
    'Date of Birth': 'Select date of birth',
    'Highest Education': 'Bachelor’s Degree',
    'Course': 'Optometry',
  };
  final _formKey = GlobalKey<FormState>();
  final _documents = <XFile>[];
  bool _uploadStep = false;
  String? _documentError;
  late final Map<String, TextEditingController> _controllers;
  late final _service = widget.profileService ?? LocumProfileService.instance;
  VerificationSubmission? _attempt;
  StreamSubscription<dynamic>? _authSubscription;
  String? _uid;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  bool _accountChanged = false;

  @override
  void initState() {
    super.initState();
    _uid = _service.currentUid;
    final cachedProfile = locumProfileData.value;
    if (cachedProfile != null && cachedProfile.uid == _uid) {
      _documents.addAll(cachedProfile.documents);
    }
    _controllers = {
      for (final label in _hints.keys) label: TextEditingController(),
    };
    _authSubscription = _service.authStateChanges.listen((user) {
      if (user?.uid != _uid && mounted) {
        for (final controller in _controllers.values) {
          controller.clear();
        }
        setState(() {
          _accountChanged = true;
          _documents.clear();
          _loadError = 'Your account changed. Please reopen this form.';
        });
      }
    });
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final uid = _uid;
      if (uid == null) throw StateError('Please sign in first.');
      final profile = await _service.load(uid);
      if (!mounted || _accountChanged || _service.currentUid != uid) return;
      final fields = profile?.fields ?? const <String, String>{};
      var phone = widget.signupPhone;
      if (phone.isEmpty && (fields['Phone Number'] ?? '').trim().isEmpty) {
        phone = await realBackendWorkflows?.signupPhone(uid) ?? '';
        if (!mounted || _accountChanged || _service.currentUid != uid) return;
      }
      final signup = {
        'Full Name': widget.displayName == 'Locum' ? '' : widget.displayName,
        'Email': widget.signupEmail,
        'Phone Number': phone,
      };
      for (final entry in _controllers.entries) {
        final saved = fields[entry.key] ?? '';
        if (entry.key == 'Gender') {
          entry.value.text = _genders.firstWhere(
            (gender) => gender.toLowerCase() == saved.trim().toLowerCase(),
            orElse: () => '',
          );
          continue;
        }
        entry.value.text = saved.trim().isEmpty
            ? signup[entry.key]?.trim() ?? ''
            : saved;
      }
      if (profile != null) {
        // Evidence is intentionally session-only. Keep same-account previews
        // already in memory when a profile reload only returns Firestore fields.
        if (profile.documents.isNotEmpty) {
          _documents
            ..clear()
            ..addAll(profile.documents);
        }
      }
    } catch (_) {
      if (mounted && !_accountChanged) {
        _loadError = 'Unable to load profile. Check your connection and retry.';
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final controller = _controllers['Date of Birth']!;
    final saved = DateTime.tryParse(controller.text);
    final today = DateUtils.dateOnly(DateTime.now());
    final first = DateTime(1900);
    final hasDate = saved != null &&
        !saved.isBefore(first) &&
        !saved.isAfter(today);
    final selected = await showDatePicker(
      context: context,
      helpText: 'Select date of birth',
      firstDate: first,
      lastDate: today,
      initialDate: hasDate ? saved : DateTime(today.year - 25),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (!mounted || selected == null || _accountChanged || _service.currentUid != _uid) {
      return;
    }
    controller.text = selected.toIso8601String().split('T').first;
  }

  Future<void> _pickDocuments() async {
    try {
      final file =
          await (widget.pickDocument?.call() ??
              openFile(
                acceptedTypeGroups: [
                  const XTypeGroup(
                    label: 'Verification documents',
                    extensions: ['pdf', 'png', 'jpg', 'jpeg'],
                    mimeTypes: ['application/pdf', 'image/png', 'image/jpeg'],
                  ),
                ],
              ));
      if (file == null) return;
      await VerificationDocument.fromFile(file);
      if (!mounted || _accountChanged || _service.currentUid != _uid) return;
      setState(() {
        _documentError = null;
        _documents
          ..clear()
          ..add(file);
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _documentError = error is FormatException
              ? error.message
              : 'Could not select document. Please try again.',
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_saving || _loading || _loadError != null || _accountChanged) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _uploadStep = false);
      return;
    }
    final uid = _uid;
    if (uid == null || _service.currentUid != uid) return;
    if (_documents.length != 1) {
      setState(
        () => _documentError = 'Choose exactly one PDF, JPG, JPEG, or PNG.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final profile = LocumProfileData(
        uid: uid,
        verificationStatus: 'pending',
        fields: {
          for (final entry in _controllers.entries)
            entry.key: entry.value.text.trim(),
        },
        documents: _documents,
      );
      final candidate = VerificationSubmission(
        uid: uid,
        accountType: VerificationAccountType.locum,
        fields: profile.toFirestore().cast<String, String>()
          ..remove('verificationStatus'),
        document: await VerificationDocument.fromFile(_documents.single),
      );
      if (_attempt?.fingerprint != candidate.fingerprint) _attempt = candidate;
      await _submissions.submit(
        _attempt!,
        saveProfile: () => _service.save(profile),
      );
      if (!mounted || _accountChanged || _service.currentUid != uid) return;
      if (locumVerificationStatus.value != LocumVerificationStatus.approved) {
        locumVerificationStatus.value = LocumVerificationStatus.pending;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Your details and document have been submitted for review.',
          ),
        ),
      );
      if (widget.onSubmitted case final callback?) {
        callback();
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const LMainPage()),
        );
      }
    } catch (error) {
      if (!mounted || _accountChanged) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is BackendException
                ? error.message
                : error is StateError
                ? error.message.toString()
                : error is FormatException
                ? error.message
                : 'Unable to submit verification. Your progress is retained; please retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration() => const InputDecoration(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderSide: BorderSide.none,
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
    isDense: true,
    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );

  Widget _field(
    String label, {
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF237F7D),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        if (label == 'Gender')
          DropdownButtonFormField<String>(
            initialValue: _controllers[label]!.text.isEmpty
                ? null
                : _controllers[label]!.text,
            decoration: _decoration(),
            hint: Text(_hints[label]!),
            isExpanded: true,
            items: [
              for (final gender in _genders)
                DropdownMenuItem(value: gender, child: Text(gender)),
            ],
            onChanged: (value) => _controllers[label]!.text = value ?? '',
            validator: (value) => value == null ? 'Select a gender' : null,
          )
        else
          TextFormField(
            controller: _controllers[label],
            readOnly: label == 'Date of Birth',
            onTap: label == 'Date of Birth' ? _pickBirthDate : null,
            decoration: _decoration().copyWith(
              hintText: _hints[label],
              suffixIcon: label == 'Date of Birth'
                  ? const Icon(Icons.calendar_month_outlined, color: Color(0xFF237F7D))
                  : null,
              hintStyle: const TextStyle(color: Color(0xFF747A7A)),
              hintMaxLines: 3,
            ),
            keyboardType: keyboardType,
            textInputAction: TextInputAction.next,
            validator:
                validator ??
                (value) => (value ?? '').trim().isEmpty
                    ? 'Enter ${label.toLowerCase()}'
                    : null,
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(canPop: !widget.mandatory, child: Scaffold(
    backgroundColor: const Color(0xFFF7FCFB),
    appBar: AppBar(
      backgroundColor: const Color(0xFF237F7D),
      foregroundColor: Colors.white,
      title: const Text(
        'Account Verification',
        style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
      ),
      leading: IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
        onPressed: _saving
            ? null
            : () {
                if (_uploadStep) {
                  setState(() => _uploadStep = false);
                } else if (widget.mandatory) {
                  Navigator.of(context).pop(true);
                } else {
                  Navigator.of(context).maybePop();
                }
              },
      ),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _loadError != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, textAlign: TextAlign.center),
                if (!_accountChanged)
                  TextButton(
                    onPressed: _loadProfile,
                    child: const Text('Retry'),
                  ),
              ],
            ),
          )
        : AbsorbPointer(
            absorbing: _saving,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _uploadStep
                            ? 'Document Preview'
                            : 'Personal Information',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Offstage(
                        offstage: _uploadStep,
                        child: Form(
                          key: _formKey,
                          child: Card(
                            color: const Color(0xFFECF6F5),
                            elevation: 3,
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  _field('Full Name'),
                                  _field(
                                    'Email',
                                    keyboardType: TextInputType.emailAddress,
                                    validator: (value) =>
                                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                            .hasMatch((value ?? '').trim())
                                        ? null
                                        : 'Enter a valid email',
                                  ),
                                  _field(
                                    'NRIC',
                                    keyboardType: TextInputType.number,
                                    validator: (value) =>
                                        RegExp(r'^\d{12}$').hasMatch(
                                          (value ?? '').replaceAll('-', ''),
                                        )
                                        ? null
                                        : 'Enter a 12-digit NRIC',
                                  ),
                                  _field(
                                    'Phone Number',
                                    keyboardType: TextInputType.phone,
                                    validator: (value) =>
                                        RegExp(r'^\+?\d{7,15}$').hasMatch(
                                          (value ?? '').replaceAll(
                                            RegExp(r'[\s()-]'),
                                            '',
                                          ),
                                        )
                                        ? null
                                        : 'Enter a valid phone number',
                                  ),
                                  _field('Gender'),
                                  _field(
                                    'Date of Birth',
                                    validator: (value) {
                                      final date = DateTime.tryParse(
                                        value ?? '',
                                      );
                                      return date == null ||
                                              date.isAfter(DateTime.now())
                                          ? 'Select a valid date of birth'
                                          : null;
                                    },
                                  ),
                                  _field('Highest Education'),
                                  _field('Course'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_uploadStep) ...[
                        Text(
                          _submissions is DisabledVerificationSubmissions
                              ? 'Choose one combined MOC Registration Certificate and current APC document. Submission is currently unavailable until verification is enabled.'
                              : 'Choose one combined MOC Registration Certificate and current APC document for private review.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 20),
                        OutlinedButton(
                          onPressed: _pickDocuments,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.all(30),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Column(
                            children: [
                              Icon(
                                Icons.cloud_upload,
                                size: 54,
                                color: Color(0xFFDDDFDF),
                              ),
                              Text('Choose one document'),
                              Text(
                                'PNG, JPG, JPEG or PDF up to 50 MB',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._documents.map(
                          (file) => Card(
                            color: const Color(0xFFEEF2F1),
                            child: ListTile(
                              leading: Icon(
                                file.name.toLowerCase().endsWith('.pdf')
                                    ? Icons.picture_as_pdf
                                    : Icons.image,
                                color: Colors.red,
                              ),
                              title: Text(
                                file.name,
                                style: const TextStyle(fontSize: 13),
                              ),
                              trailing: IconButton(
                                tooltip: 'Remove document',
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    setState(() => _documents.remove(file)),
                              ),
                            ),
                          ),
                        ),
                        if (_documentError != null)
                          Text(
                            _documentError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        const SizedBox(height: 32),
                      ],
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF237F7D),
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: _saving
                            ? null
                            : _uploadStep
                            ? _submit
                            : () {
                                if (_formKey.currentState!.validate()) {
                                  FocusScope.of(context).unfocus();
                                  setState(() => _uploadStep = true);
                                }
                              },
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(_uploadStep ? 'Save Profile' : 'Next'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
  ));
}
