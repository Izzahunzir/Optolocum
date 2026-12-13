import 'signup_terms.dart';
import 'signup_loading.dart';
import 'signup_password.dart';
import 'package:optolocum/services/auth_service.dart';
import 'package:optolocum/services/practice_owner_profile_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/demo_enrollment.dart';
import '../../services/real_backend_workflows.dart';
import '../../services/real_backend_client.dart';

import 'CO_header.dart';
import '../clinic_owner/CO_verify_popup.dart';

class CompanyOwnerSignupPage extends StatefulWidget {
  const CompanyOwnerSignupPage({super.key, this.workflows, this.destination});
  final RealBackendWorkflows? workflows;
  final WidgetBuilder? destination;

  @override
  State<CompanyOwnerSignupPage> createState() => _CompanyOwnerSignupPageState();
}

class _CompanyOwnerSignupPageState extends State<CompanyOwnerSignupPage> {
  static const _blue = Color(0xFF263C80);
  final _formKey = GlobalKey<FormState>();
  final fullNameController = TextEditingController();
  final phoneNumberController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  String? _selectedRole;
  String? _pendingUid;
  String? _pendingEmail;
  bool _isSubmitting = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    fullNameController.dispose();
    phoneNumberController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);
    // Capture the validated form before the first asynchronous operation.
    final email = emailController.text.trim();
    final fullName = fullNameController.text.trim();
    final phoneNumber = phoneNumberController.text.trim();
    final role = _selectedRole!;
    try {
      // Company owner profiles require the trusted enrollment service. The
      // legacy Firestore rules do not permit clients to create these profiles;
      // creating a Firebase user first would leave an unusable account behind.
      if (!realBackendEnabled &&
          widget.workflows == null &&
          !demoEnrollmentEnabled &&
          _pendingUid == null) {
        throw StateError(
          'Company owner signup is temporarily unavailable. Please contact '
          'support to complete your registration.',
        );
      }
      if (realBackendEnabled ||
          widget.workflows != null ||
          demoEnrollmentEnabled) {
        if (realBackendEnabled || widget.workflows != null) {
          final service = widget.workflows ?? realBackendWorkflows;
          if (service == null) throw StateError('Backend is unavailable.');
          await service.enroll(
            email: email,
            password: passwordController.text,
            accountType: 'practice_owner',
            profile: {
              'fullName': fullName,
              'phoneNumber': phoneNumber,
              'role': role,
            },
          );
        } else {
          final service = DemoEnrollment.instance;
          if (service == null) {
            throw StateError('Demo enrollment is unavailable.');
          }
          await service.enroll(
            email: email,
            password: passwordController.text,
            accountType: 'practice_owner',
            profile: {
              'fullName': fullName,
              'phoneNumber': phoneNumber,
              'role': role,
            },
          );
        }
        if (!mounted) return;
        if (realBackendEnabled || widget.workflows != null) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: COVerifyPopup.routeName),
              builder: widget.destination ?? (_) => const COVerifyPopup(),
            ),
          );
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account created successfully. You can now log in.'),
          ),
        );
        return;
      }
      if (_pendingUid == null) {
        final credential = await AuthService().signUp(
          email: email,
          password: passwordController.text,
        );
        _pendingUid = credential.user!.uid;
        _pendingEmail = credential.user!.email ?? email;
      }
      // Do not attach a failed signup to another account if auth state changes.
      if (FirebaseAuth.instance.currentUser?.uid != _pendingUid ||
          email.toLowerCase() != _pendingEmail!.toLowerCase()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your account was created, but the profile is incomplete. '
              'Keep the original signup email and account signed in to retry. '
              'If you signed out, contact support to complete your profile.',
            ),
          ),
        );
        return;
      }
      await PracticeOwnerProfileService().create(
        uid: _pendingUid!,
        fullName: fullName,
        email: _pendingEmail!,
        phoneNumber: phoneNumber,
        role: role,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account created successfully. You can now log in.'),
        ),
      );
    } on BackendException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } on DemoEnrollmentException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } on FirebaseAuthException catch (e) {
      debugPrint('Signup failed: ${e.code}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'email-already-in-use'
                ? 'An account already exists for this email. Please log in. '
                      'If a previous signup could not save your profile, '
                      'contact support to complete it.'
                : (e.message ?? 'Authentication failed. Please try again.'),
          ),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Company owner signup failed: $error\n$stackTrace');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _pendingUid == null
                ? 'We could not complete signup. Please try again. '
                      'If your email is already registered, log in or contact support.'
                : 'Your account was created, but we could not save your profile. '
                      'Keep this screen open and tap Sign Up again to retry. '
                      'If you leave this screen, log in with the same email and '
                      'contact support to complete your profile.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF999999)),
    filled: true,
    fillColor: Colors.white,
    border: const OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide.none,
    ),
    enabledBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide.none,
    ),
    focusedBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: _blue),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    isDense: true,
  );

  Widget _field({
    required String label,
    required String hint,
    required String? Function(String?) validator,
    TextEditingController? controller,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    bool obscureText = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 5),
        TextFormField(
          controller: controller,
          decoration: _decoration(hint).copyWith(
            suffixIcon: obscureText
                ? IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  )
                : null,
          ),
          keyboardType: keyboardType,
          autofillHints: autofillHints,
          obscureText: obscureText && _obscurePassword,
          autocorrect: !obscureText,
          enableSuggestions: !obscureText,
          textCapitalization: label == 'Full Name'
              ? TextCapitalization.words
              : TextCapitalization.none,
          textInputAction: TextInputAction.next,
          style: const TextStyle(fontSize: 14),
          autovalidateMode: obscureText ? AutovalidateMode.onUserInteraction : null,
          validator: validator,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2FAFE),
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 270,
            child: ExcludeSemantics(
              child: CustomPaint(painter: CompanyOwnerHeaderPainter()),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(26, 34, 26, 24),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAEAEA),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: AutofillGroup(
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Sign up as a',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 23,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Text(
                                    'COMPANY OWNER',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 23,
                                      fontWeight: FontWeight.w700,
                                      color: _blue,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  _field(
                                    label: 'Full Name',
                                    controller: fullNameController,
                                    hint: 'Ali Bin Abu',
                                    autofillHints: const [AutofillHints.name],
                                    validator: (value) =>
                                        (value ?? '').trim().isEmpty
                                        ? 'Enter your full name'
                                        : null,
                                  ),
                                  _field(
                                    label: 'Email Address',
                                    controller: emailController,
                                    hint: 'ali@gmail.com',
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    validator: (value) =>
                                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                            .hasMatch((value ?? '').trim())
                                        ? null
                                        : 'Enter a valid email address',
                                  ),
                                  _field(
                                    label: 'Phone Number',
                                    controller: phoneNumberController,
                                    hint: '+0123456789',
                                    keyboardType: TextInputType.phone,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber,
                                    ],
                                    validator: (value) =>
                                        RegExp(r'^\+?[0-9]{7,15}$').hasMatch(
                                          (value ?? '').replaceAll(
                                            RegExp(r'[\s()-]'),
                                            '',
                                          ),
                                        )
                                        ? null
                                        : 'Enter a valid phone number',
                                  ),
                                  _field(
                                    label: 'Password',
                                    controller: passwordController,
                                    hint: 'Enter your password',
                                    obscureText: true,
                                    autofillHints: const [
                                      AutofillHints.newPassword,
                                    ],
                                    validator: validateSignupPassword,
                                  ),
                                  SignupPasswordChecklist(
                                    controller: passwordController,
                                  ),
                                  const Text(
                                    'Role',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(height: 5),
                                  DropdownButtonFormField<String>(
                                    decoration: _decoration('Select'),
                                    hint: const Text(
                                      'Select',
                                      style: TextStyle(fontSize: 14),
                                    ),
                                    isExpanded: true,
                                    dropdownColor: Colors.white,
                                    items:
                                        const ['HR', 'Manager', 'Optical Owner']
                                            .map(
                                              (role) => DropdownMenuItem(
                                                value: role,
                                                child: Text(
                                                  role,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                    onChanged: (value) => _selectedRole = value,
                                    validator: (value) => value == null
                                        ? 'Select your role'
                                        : null,
                                  ),
                                  const SizedBox(height: 8),
                                  const SignupTerms(color: _blue),
                                  const SizedBox(height: 24),
                                  ElevatedButton(
                                    onPressed: _isSubmitting ? null : _submit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _blue,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size.fromHeight(48),
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: const Text('Sign Up'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: const CompanyOwnerBackButton(),
            ),
          ),
          if (_isSubmitting)
            const Positioned.fill(child: SignupLoading(color: _blue)),
        ],
      ),
    );
  }
}
