import 'package:flutter/material.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/pages/onboarding/create_shop_page.dart';

class SignupFlowPage extends StatefulWidget {
  const SignupFlowPage({super.key});

  @override
  State<SignupFlowPage> createState() => _SignupFlowPageState();
}

class _SignupFlowPageState extends State<SignupFlowPage> {
  int _currentStep = 0;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _isLoading = false;
  String? _fieldError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _next() {
    if (_currentStep < 2) {
      setState(() => _currentStep++);
    } else {
      _submit();
    }
  }

  void _back() {
    if (_currentStep > 0) setState(() => _currentStep--);
  }

  bool _validateStep(int step) {
    if (step == 0) {
      final name = _nameCtrl.text.trim();
      final email = _emailCtrl.text.trim();
      if (name.isEmpty || name.length < 2) {
        setState(() => _fieldError = 'Please enter your full name');
        return false;
      }
      // basic email check
      if (!RegExp(r"^[^@\s]+@[^@\s]+\.[^@\s]+$").hasMatch(email)) {
        setState(() => _fieldError = 'Enter a valid email address');
        return false;
      }
      setState(() => _fieldError = null);
      return true;
    }
    if (step == 1) {
      final password = _passwordCtrl.text;
      final confirm = _confirmCtrl.text;
      if (password.length < 8) {
        setState(() => _fieldError = 'Password must be at least 8 characters');
        return false;
      }
      if (password != confirm) {
        setState(() => _fieldError = 'Passwords do not match');
        return false;
      }
      setState(() => _fieldError = null);
      return true;
    }
    return true;
  }

  Future<void> _submit() async {
    if (!_validateStep(0) || !_validateStep(1)) return;
    setState(() => _isLoading = true);
    try {
      final RegisterRequest req = RegisterRequest(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        phoneNumber: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      );
      final BackendAuthService auth = BackendAuthService();
      await auth.register(req);

      if (!mounted) return;
      // After successful registration we should go straight to shop creation
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const CreateShopPage()));
    } on AuthFailure catch (e) {
      // Map common DRF errors into field-level hints where possible.
      setState(() => _fieldError = e.message);
    } catch (e) {
      setState(() => _fieldError = 'Registration failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign up as shop owner')),
      body: SafeArea(
        child: Stepper(
          currentStep: _currentStep,
          onStepContinue: () {
            if (_validateStep(_currentStep)) _next();
          },
          onStepCancel: _back,
          controlsBuilder: (context, details) => Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Row(
              children: [
                ElevatedButton(
                  onPressed: _isLoading ? null : details.onStepContinue,
                  child: Text(_currentStep < 2 ? 'Next' : 'Create account'),
                ),
                const SizedBox(width: 12),
                TextButton(onPressed: details.onStepCancel, child: const Text('Back')),
              ],
            ),
          ),
          steps: <Step>[
            Step(
              title: const Text('Basic info'),
              content: Column(
                children: [
                  TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Full name')),
                  const SizedBox(height: 8),
                  TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Email')),
                  const SizedBox(height: 8),
                  TextField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone (optional)')),
                  if (_fieldError != null && _currentStep == 0) ...[
                    const SizedBox(height: 8),
                    Text(_fieldError!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
              isActive: _currentStep >= 0,
              state: _currentStep > 0 ? StepState.complete : StepState.indexed,
            ),
            Step(
              title: const Text('Password'),
              content: Column(
                children: [
                  TextField(controller: _passwordCtrl, decoration: const InputDecoration(labelText: 'Password'), obscureText: true),
                  const SizedBox(height: 8),
                  TextField(controller: _confirmCtrl, decoration: const InputDecoration(labelText: 'Confirm password'), obscureText: true),
                  if (_fieldError != null && _currentStep == 1) ...[
                    const SizedBox(height: 8),
                    Text(_fieldError!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
              isActive: _currentStep >= 1,
              state: _currentStep > 1 ? StepState.complete : StepState.indexed,
            ),
            Step(
              title: const Text('Review & submit'),
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Name: ${_nameCtrl.text}'),
                  Text('Email: ${_emailCtrl.text}'),
                  Text('Phone: ${_phoneCtrl.text}'),
                  const SizedBox(height: 12),
                  if (_fieldError != null && _currentStep == 2) ...[
                    Text(_fieldError!, style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 8),
                  ],
                  if (_isLoading) const CircularProgressIndicator(),
                ],
              ),
              isActive: _currentStep >= 2,
              state: StepState.indexed,
            ),
          ],
        ),
      ),
    );
  }
}
