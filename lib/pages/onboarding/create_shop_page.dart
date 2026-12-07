import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/pages/onboarding/import_tutorial_overlay.dart';
import 'package:shop_manager/pages/suppliers_page.dart';
import 'package:shop_manager/pages/marketers_page.dart';
import 'package:shop_manager/services/address_repository.dart';
import 'package:shop_manager/services/delivery_repository.dart';
import 'package:shop_manager/services/payment_repository.dart';
import 'package:shop_manager/services/shop_repository.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/widgets/shop_setup_checklist.dart';

String? validateShopName(String? value) {
  if (value == null || value.trim().length < 2) {
    return 'Enter a shop name with at least 2 characters.';
  }
  return null;
}

class CreateShopPage extends StatefulWidget {
  const CreateShopPage({
    super.key,
    this.shopRepository,
    this.addressRepository,
    this.paymentRepository,
    this.deliveryRepository,
  });

  final ShopRepository? shopRepository;
  final AddressRepository? addressRepository;
  final PaymentRepository? paymentRepository;
  final DeliveryRepository? deliveryRepository;

  @override
  State<CreateShopPage> createState() => _CreateShopPageState();
}

class _CreateShopPageState extends State<CreateShopPage> {
  static const int _totalSteps = 6;
  static const String _draftKey = 'shop_create_form_draft_v1';

  final PageController _pageController = PageController();
  final GlobalKey<FormState> _basicFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _addressFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _paymentFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _deliveryFormKey = GlobalKey<FormState>();

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descriptionCtrl = TextEditingController();
  final TextEditingController _domainCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _providerCtrl = TextEditingController();
  final TextEditingController _accountCtrl = TextEditingController();
  final TextEditingController _telebirrCtrl = TextEditingController();
  final TextEditingController _regionsCtrl = TextEditingController();
  final TextEditingController _feeCtrl = TextEditingController(text: '0');

  final FocusNode _nameFocus = FocusNode();
  final FocusNode _domainFocus = FocusNode();
  final FocusNode _addressFocus = FocusNode();
  final FocusNode _paymentFocus = FocusNode();
  final ImagePicker _picker = ImagePicker();

  int _currentStep = 0;
  bool _isSaving = false;
  bool _isInitializing = true;
  bool _bootstrapFailed = false;
  bool _shopCreated = false;
  bool _imageSavePending = false;
  bool _pickupAvailable = true;
  bool _draftReady = false;
  bool _restoringDraft = false;
  bool _userEditedDraft = false;
  bool _hasSavedDraft = false;
  bool _draftStorageWarning = false;
  String _paymentType = 'Telebirr';
  String _processingTime = '1 business day';
  String? _error;
  Map<String, String> _fieldErrors = <String, String>{};
  Uint8List? _logoBytes;
  String? _logoFileName;
  Uint8List? _bannerBytes;
  String? _bannerFileName;
  Timer? _draftTimer;

  @override
  void initState() {
    super.initState();
    for (final TextEditingController ctrl in <TextEditingController>[
      _nameCtrl,
      _descriptionCtrl,
      _domainCtrl,
      _addressCtrl,
      _providerCtrl,
      _telebirrCtrl,
      _regionsCtrl,
      _feeCtrl,
    ]) {
      ctrl.addListener(_onDraftFieldChanged);
    }
    _nameCtrl.addListener(() => _clearFieldError('name'));
    _domainCtrl.addListener(() => _clearFieldError('domain'));
    _addressCtrl.addListener(() => _clearFieldError('full_address'));
    _providerCtrl.addListener(() => _clearFieldError('provider_name'));
    _accountCtrl.addListener(() => _clearFieldError('account_number'));
    _telebirrCtrl.addListener(() => _clearFieldError('phone_number'));
    _restoreDraft();
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _pageController.dispose();
    for (final FocusNode node in <FocusNode>[
      _nameFocus,
      _domainFocus,
      _addressFocus,
      _paymentFocus,
    ]) {
      node.dispose();
    }
    for (final TextEditingController ctrl in <TextEditingController>[
      _nameCtrl,
      _descriptionCtrl,
      _domainCtrl,
      _addressCtrl,
      _providerCtrl,
      _accountCtrl,
      _telebirrCtrl,
      _regionsCtrl,
      _feeCtrl,
    ]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onDraftFieldChanged() {
    _userEditedDraft = true;
    _scheduleDraftSave();
  }

  void _clearFieldError(String field) {
    if (!_fieldErrors.containsKey(field) && _error == null) return;
    setState(() {
      _fieldErrors = Map<String, String>.of(_fieldErrors)..remove(field);
      if (_fieldErrors.isEmpty) _error = null;
    });
  }

  Future<void> _restoreDraft() async {
    bool skipSeenIntro = false;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final String? encoded = prefs.getString(_draftKey);
      if (encoded != null && !_userEditedDraft) {
        final Map<String, dynamic> draft =
            jsonDecode(encoded) as Map<String, dynamic>;
        _restoringDraft = true;
        _nameCtrl.text = draft['name'] as String? ?? '';
        _descriptionCtrl.text = draft['description'] as String? ?? '';
        _domainCtrl.text = draft['domain'] as String? ?? '';
        _addressCtrl.text = draft['address'] as String? ?? '';
        _regionsCtrl.text = draft['delivery_regions'] as String? ?? '';
        _feeCtrl.text = draft['delivery_fee'] as String? ?? '0';
        _pickupAvailable = draft['pickup_available'] as bool? ?? true;
        final int step = (draft['step'] as int?) ?? 0;
        _currentStep = step.clamp(0, _totalSteps - 1);
        _shopCreated = draft['shop_created'] as bool? ?? false;
        skipSeenIntro = _currentStep >= 5 && await shopSetupIntroWasSeen();
        if (mounted) setState(() => _hasSavedDraft = true);
      }
      final ShopRepository repo =
          widget.shopRepository ?? BackendShopRepository();
      if (await repo.hasShop()) {
        _shopCreated = true;
        if (_currentStep == 0) _currentStep = 1;
      }
      final AddressPair existing =
          await (widget.addressRepository ?? AddressRepository())
              .fetchMyAddresses();
      if (_addressCtrl.text.trim().isEmpty &&
          (existing.shipping?.trim().isNotEmpty ?? false)) {
        _restoringDraft = true;
        _addressCtrl.text = existing.shipping!;
      }
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _error = safeUserMessage(error);
          _bootstrapFailed = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Could not load your saved setup. Check your connection and retry.';
          _bootstrapFailed = true;
        });
      }
    } finally {
      _restoringDraft = false;
      _draftReady = true;
      if (mounted) setState(() => _isInitializing = false);
      if (skipSeenIntro) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _finishIntro(seen: true);
        });
      } else {
        if (_shopCreated) await _persistDraftNow();
      }
      if (_currentStep != 0 && !skipSeenIntro) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _goToStep(_currentStep);
        });
      }
    }
  }

  void _scheduleDraftSave() {
    if (!_draftReady || _restoringDraft) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350), () async {
      await _persistDraftNow();
    });
  }

  Future<void> _persistDraftNow() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _draftKey,
        jsonEncode(<String, dynamic>{
          'name': _nameCtrl.text,
          'description': _descriptionCtrl.text,
          'domain': _domainCtrl.text,
          'address': _addressCtrl.text,
          'delivery_regions': _regionsCtrl.text,
          'delivery_fee': _feeCtrl.text,
          'pickup_available': _pickupAvailable,
          'step': _currentStep,
          'shop_created': _shopCreated,
        }),
      );
      if (mounted) setState(() => _hasSavedDraft = true);
    } catch (_) {
      if (mounted) setState(() => _draftStorageWarning = true);
    }
  }

  Future<void> _discardDraft() async {
    _draftTimer?.cancel();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    _restoringDraft = true;
    _nameCtrl.clear();
    _descriptionCtrl.clear();
    _domainCtrl.clear();
    _addressCtrl.clear();
    _regionsCtrl.text = '';
    _feeCtrl.text = '0';
    _providerCtrl.clear();
    _accountCtrl.clear();
    _telebirrCtrl.clear();
    _restoringDraft = false;
    if (mounted) {
      setState(() {
        _currentStep = 0;
        _hasSavedDraft = false;
        _draftStorageWarning = false;
        _fieldErrors = <String, String>{};
        _error = null;
      });
    }
    _goToStep(0);
  }

  Future<void> _clearDraftAfterFinish() async {
    _draftTimer?.cancel();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {
      if (mounted) setState(() => _draftStorageWarning = true);
    }
  }

  void _goToStep(int step, {bool persist = true}) {
    setState(() => _currentStep = step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    if (persist) _scheduleDraftSave();
  }

  Future<void> _pickImage(bool logo) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      final Uint8List bytes = await file.readAsBytes();
      setState(() {
        if (logo) {
          _logoBytes = bytes;
          _logoFileName = file.name;
        } else {
          _bannerBytes = bytes;
          _bannerFileName = file.name;
        }
      });
    } on PlatformException {
      _showError('Could not open photos. Check app permissions.');
    } catch (_) {
      _showError('Could not load that image. Please choose another.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _error = message);
  }

  Future<void> _createShop() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
      _fieldErrors = <String, String>{};
    });
    try {
      final ShopRepository repo =
          widget.shopRepository ?? BackendShopRepository();
      if (!_shopCreated) {
        if (await repo.hasShop()) {
          _shopCreated = true;
        } else {
          await repo.createShop(
            ShopCreateRequest(
              name: _nameCtrl.text.trim(),
              description: _descriptionCtrl.text.trim(),
              domain: _domainCtrl.text.trim().isEmpty
                  ? null
                  : _domainCtrl.text.trim(),
            ),
          );
          _shopCreated = true;
        }
        if (!mounted) return;
        setState(() {});
        await _persistDraftNow();
      }
      if (_imageSavePending || _logoBytes != null || _bannerBytes != null) {
        _imageSavePending = true;
        await repo.updateThemeSettings(
          ThemeSettingsUpdateRequest(
            primaryColor: '#3A7D44',
            secondaryColor: '#FFFFFF',
            fontFamily: 'Poppins',
            logoBytes: _logoBytes,
            logoFileName: _logoFileName,
            bannerBytes: _bannerBytes,
            bannerFileName: _bannerFileName,
          ),
        );
        _imageSavePending = false;
      }
      if (!mounted) return;
      _currentStep = 1;
      await _persistDraftNow();
      _goToStep(1);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = safeUserMessage(error);
        _fieldErrors = error.fieldErrors;
      });
      if (!_shopCreated) {
        final ShopRepository repo =
            widget.shopRepository ?? BackendShopRepository();
        try {
          if (await repo.hasShop()) {
            _shopCreated = true;
            _currentStep = 1;
            await _persistDraftNow();
            if (mounted) _goToStep(1);
            return;
          }
        } catch (_) {
          // The original mapped failure remains visible; the next user retry
          // checks shop existence again before issuing another create request.
        }
      }
      _focusField(error.fieldErrors);
    } catch (_) {
      if (_shopCreated) {
        _showError(
          'Shop created, but its image could not be saved. Retry to try again.',
        );
      } else {
        _showError('Could not create the shop. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _focusField(Map<String, String> fields) async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    for (final String key in fields.keys) {
      if (key == 'name' || key == 'shop_name') {
        _nameFocus.requestFocus();
        return;
      }
      if (key == 'domain' || key == 'custom_domain') {
        _domainFocus.requestFocus();
        return;
      }
    }
  }

  Future<void> _saveAddress() async {
    if (!(_addressFormKey.currentState?.validate() ?? false)) return;
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
      _fieldErrors = <String, String>{};
    });
    try {
      await (widget.addressRepository ?? AddressRepository()).updateAddress(
        type: 'shipping',
        fullAddress: _addressCtrl.text.trim(),
      );
      if (!mounted) return;
      _currentStep = 2;
      await _persistDraftNow();
      _goToStep(2);
    } on AppException catch (error) {
      setState(() {
        _error = safeUserMessage(error);
        _fieldErrors = error.fieldErrors;
      });
      await _persistDraftNow();
    } catch (_) {
      _showError('Could not save the address. Please try again.');
      await _persistDraftNow();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _savePayment() async {
    if (!(_paymentFormKey.currentState?.validate() ?? false)) return;
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
      _fieldErrors = <String, String>{};
    });
    try {
      final PaymentRepository repo =
          widget.paymentRepository ?? PaymentRepository();
      if (_paymentType == 'Telebirr') {
        await repo.updateTelebirr(phoneNumber: _telebirrCtrl.text.trim());
      } else {
        await repo.updateBank(
          providerName: _providerCtrl.text.trim(),
          accountNumber: _accountCtrl.text.trim(),
        );
      }
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove('shop_setup_checklist_payment');
      if (!mounted) return;
      _currentStep = 3;
      await _persistDraftNow();
      _goToStep(3);
    } on AppException catch (error) {
      setState(() {
        _error = safeUserMessage(error);
        _fieldErrors = error.fieldErrors;
      });
      await _persistDraftNow();
    } catch (_) {
      _showError('Could not save the payment method. Please try again.');
      await _persistDraftNow();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveDelivery() async {
    if (!(_deliveryFormKey.currentState?.validate() ?? false)) return;
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
      _fieldErrors = <String, String>{};
    });
    try {
      await (widget.deliveryRepository ?? DeliveryRepository())
          .updateDeliverySettings(
        regions: _regionsCtrl.text.trim(),
        fee: double.tryParse(_feeCtrl.text.trim()) ?? 0,
        pickupAvailable: _pickupAvailable,
        processingTimeLabel: _processingTime,
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove('shop_setup_checklist_delivery');
      if (!mounted) return;
      _currentStep = 4;
      await _persistDraftNow();
      _goToStep(4);
    } on AppException catch (error) {
      setState(() {
        _error = safeUserMessage(error);
        _fieldErrors = error.fieldErrors;
      });
      await _persistDraftNow();
    } catch (_) {
      _showError('Could not save delivery settings. Please try again.');
      await _persistDraftNow();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _skipPayment() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('shop_setup_checklist_payment', true);
    _currentStep = 3;
    await _persistDraftNow();
    _goToStep(3);
  }

  Future<void> _skipDelivery() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('shop_setup_checklist_delivery', true);
    _currentStep = 4;
    await _persistDraftNow();
    _goToStep(4);
  }

  Future<void> _finish() async {
    if (await shopSetupIntroWasSeen()) {
      await _finishIntro(seen: true);
      return;
    }
    _goToStep(5, persist: false);
  }

  Future<void> _finishIntro({required bool seen}) async {
    if (seen) {
      await markShopSetupIntroSeen();
    }
    await _clearDraftAfterFinish();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const OnboardingAddProductPage(),
      ),
    );
  }

  Future<void> _openIntroPage(Widget page) async {
    await markShopSetupIntroSeen();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  void _back() {
    if (_currentStep > 0) {
      _goToStep(_currentStep - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  InputDecoration _decoration(
    ColorScheme scheme, {
    required String label,
    required IconData icon,
    String? hint,
  }) {
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: scheme.onSurface.withValues(alpha: 0.14),
      ),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: scheme.primary),
      filled: true,
      fillColor: scheme.onPrimary.withValues(alpha: 0.04),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: scheme.primary, width: 1.4),
      ),
    );
  }

  Widget _stepCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: scheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppThemes.poppins(
                        context,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppThemes.poppins(
                        context,
                        fontSize: 11,
                        color: scheme.onSurface.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _errorBanner(ColorScheme scheme) {
    if (_error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.errorContainer.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline_rounded, color: scheme.error, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _error!,
                style: AppThemes.poppins(
                  context,
                  fontSize: 12,
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_shopCreated || _bootstrapFailed)
              TextButton(
                onPressed: _isSaving ? null : _retryCurrentStep,
                child: const Text('Retry'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _retryCurrentStep() async {
    if (_bootstrapFailed) {
      setState(() {
        _bootstrapFailed = false;
        _error = null;
        _isInitializing = true;
      });
      await _restoreDraft();
    } else if (_currentStep == 1) {
      await _saveAddress();
    } else if (_currentStep == 2) {
      await _savePayment();
    } else if (_currentStep == 3) {
      await _saveDelivery();
    } else {
      await _createShop();
    }
  }

  Widget _basicStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Form(
        key: _basicFormKey,
        child: _stepCard(
          icon: Icons.storefront_rounded,
          title: 'Tell us about your shop',
          subtitle: 'Customers see this name and description on your shop page.',
          children: <Widget>[
            TextFormField(
              controller: _nameCtrl,
              focusNode: _nameFocus,
              decoration: _decoration(
                scheme,
                label: 'Shop name',
                icon: Icons.storefront_outlined,
                hint: 'e.g. Bella’s Boutique',
              ).copyWith(
                errorText: _fieldErrors['name'] ?? _fieldErrors['shop_name'],
              ),
              validator: validateShopName,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _descriptionCtrl,
              maxLines: 3,
              decoration: _decoration(
                scheme,
                label: 'Description',
                icon: Icons.notes_rounded,
                hint: 'What do you sell?',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _domainCtrl,
              focusNode: _domainFocus,
              decoration: _decoration(
                scheme,
                label: 'Shop domain or handle',
                icon: Icons.link_rounded,
                hint: 'bellas-boutique',
              ).copyWith(
                errorText:
                    _fieldErrors['domain'] ?? _fieldErrors['custom_domain'],
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool stackButtons =
                    constraints.maxWidth < 360 ||
                    MediaQuery.textScalerOf(context).scale(13) > 13;
                final Widget logoButton = OutlinedButton.icon(
                  onPressed: () => _pickImage(true),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Add logo'),
                );
                final Widget coverButton = OutlinedButton.icon(
                  onPressed: () => _pickImage(false),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Add cover'),
                );
                if (stackButtons) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      logoButton,
                      const SizedBox(height: 8),
                      coverButton,
                    ],
                  );
                }
                return Row(
                  children: <Widget>[
                    Expanded(child: logoButton),
                    const SizedBox(width: 10),
                    Expanded(child: coverButton),
                  ],
                );
              },
            ),
            if (_logoBytes != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('Logo selected', style: TextStyle(color: scheme.primary)),
              ),
            if (_bannerBytes != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Cover selected', style: TextStyle(color: scheme.primary)),
              ),
            if (_draftStorageWarning)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Your shop draft could not be saved on this device.'),
              ),
            if (_hasSavedDraft)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _discardDraft,
                  child: const Text('Discard saved draft'),
                ),
              ),
            _errorBanner(scheme),
          ],
        ),
      ),
    );
  }

  Widget _addressStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Form(
        key: _addressFormKey,
        child: _stepCard(
          icon: Icons.location_on_outlined,
          title: 'Your default shipping address',
          subtitle:
              'This saves to your account’s shipping address. Shop pickup locations need backend support.',
          children: <Widget>[
            TextFormField(
              controller: _addressCtrl,
              focusNode: _addressFocus,
              maxLines: 3,
              decoration: _decoration(
                scheme,
                label: 'Shipping address on your account',
                icon: Icons.place_outlined,
                hint: 'Street, area, city',
              ).copyWith(
                errorText: _fieldErrors['full_address'] ??
                    _fieldErrors['address'],
              ),
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter your shipping address.';
                }
                return null;
              },
            ),
            _errorBanner(scheme),
          ],
        ),
      ),
    );
  }

  Widget _paymentStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Form(
        key: _paymentFormKey,
        child: _stepCard(
          icon: Icons.account_balance_wallet_outlined,
          title: 'How should you get paid?',
          subtitle: 'Choose a payout method for money from your sales.',
          children: <Widget>[
            DropdownButtonFormField<String>(
              initialValue: _paymentType,
              decoration: _decoration(
                scheme,
                label: 'Payment method',
                icon: Icons.payments_outlined,
              ),
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(value: 'Telebirr', child: Text('Telebirr')),
                DropdownMenuItem(value: 'Bank', child: Text('Bank account')),
              ],
              onChanged: (String? value) {
                if (value != null) setState(() => _paymentType = value);
              },
            ),
            const SizedBox(height: 14),
            if (_paymentType == 'Telebirr')
              TextFormField(
                controller: _telebirrCtrl,
                keyboardType: TextInputType.phone,
                decoration: _decoration(
                  scheme,
                  label: 'Telebirr number',
                  icon: Icons.phone_android_outlined,
                ).copyWith(
                  errorText: _fieldErrors['phone_number'],
                ),
                validator: (String? value) =>
                    value == null || value.trim().isEmpty
                        ? 'Enter your Telebirr number.'
                        : null,
              )
            else ...<Widget>[
              TextFormField(
                controller: _providerCtrl,
                decoration: _decoration(
                  scheme,
                  label: 'Bank name',
                  icon: Icons.account_balance_outlined,
                ).copyWith(errorText: _fieldErrors['provider_name']),
                validator: (String? value) =>
                    value == null || value.trim().isEmpty
                        ? 'Enter the bank name.'
                        : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _accountCtrl,
                focusNode: _paymentFocus,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: _decoration(
                  scheme,
                  label: 'Bank account number',
                  icon: Icons.credit_card_outlined,
                ).copyWith(errorText: _fieldErrors['account_number']),
                validator: (String? value) =>
                    value == null || value.trim().isEmpty
                        ? 'Enter the account number.'
                        : null,
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isSaving ? null : _skipPayment,
                child: const Text('Set up later'),
              ),
            ),
            _errorBanner(scheme),
          ],
        ),
      ),
    );
  }

  Widget _deliveryStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Form(
        key: _deliveryFormKey,
        child: _stepCard(
          icon: Icons.local_shipping_outlined,
          title: 'How will orders reach buyers?',
          subtitle: 'Set a delivery area and whether customers can collect.',
          children: <Widget>[
            TextFormField(
              controller: _regionsCtrl,
              decoration: _decoration(
                scheme,
                label: 'Delivery areas',
                icon: Icons.map_outlined,
                hint: 'City or regions',
              ).copyWith(errorText: _fieldErrors['regions']),
              validator: (String? value) =>
                  value == null || value.trim().isEmpty
                      ? 'Enter at least one delivery area.'
                      : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _feeCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration(
                scheme,
                label: 'Delivery fee',
                icon: Icons.payments_outlined,
              ).copyWith(errorText: _fieldErrors['fee']),
              validator: (String? value) {
                final double? fee = double.tryParse(value?.trim() ?? '');
                if (fee == null || fee < 0) return 'Enter a valid fee.';
                return null;
              },
            ),
            Material(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(8),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _pickupAvailable,
                onChanged: (bool value) =>
                    setState(() => _pickupAvailable = value),
                title: const Text('Customer pickup available'),
              ),
            ),
            DropdownButtonFormField<String>(
              initialValue: _processingTime,
              decoration: _decoration(
                scheme,
                label: 'Processing time',
                icon: Icons.schedule_outlined,
              ),
              items: const <String>[
                'Same day',
                '1 business day',
                '2 business days',
                '3 business days',
              ].map((String value) {
                return DropdownMenuItem<String>(
                  value: value,
                  child: Text(value),
                );
              }).toList(),
              onChanged: (String? value) {
                if (value != null) setState(() => _processingTime = value);
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isSaving ? null : _skipDelivery,
                child: const Text('Set up later'),
              ),
            ),
            _errorBanner(scheme),
          ],
        ),
      ),
    );
  }

  Widget _reviewStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: _stepCard(
        icon: Icons.fact_check_outlined,
        title: 'Review and finish',
        subtitle: 'Check the setup details below. You can edit them later.',
        children: <Widget>[
          _reviewRow('Shop', _nameCtrl.text.trim(), () => _goToStep(0)),
          const Divider(),
          _reviewRow(
            'Address',
            _addressCtrl.text.trim().isEmpty ? 'Not set' : _addressCtrl.text.trim(),
            () => _goToStep(1),
          ),
          const Divider(),
          _reviewRow(
            'Payment',
            _paymentType == 'Telebirr'
                ? (_telebirrCtrl.text.trim().isEmpty
                    ? 'Set up later'
                    : 'Telebirr')
                : (_providerCtrl.text.trim().isEmpty
                    ? 'Set up later'
                    : 'Bank account'),
            () => _goToStep(2),
          ),
          const Divider(),
          _reviewRow(
            'Delivery',
            _regionsCtrl.text.trim().isEmpty ? 'Set up later' : _regionsCtrl.text.trim(),
            () => _goToStep(3),
          ),
          _errorBanner(scheme),
        ],
      ),
    );
  }

  Widget _reviewRow(String label, String value, VoidCallback onEdit) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(value),
            ],
          ),
        ),
        TextButton(onPressed: onEdit, child: const Text('Edit')),
      ],
    );
  }

  Widget _introStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        children: <Widget>[
          _introCard(
            scheme,
            icon: Icons.storefront_outlined,
            title: 'Suppliers',
            benefit:
                'Source products from verified suppliers and sell them at your own price.',
            action: () {
              _openIntroPage(const SuppliersPage());
            },
          ),
          const SizedBox(height: 12),
          _introCard(
            scheme,
            icon: Icons.campaign_outlined,
            title: 'Marketers',
            benefit:
                'People promote your shop and earn a commission when sales come from their links.',
            action: () {
              _openIntroPage(const MarketersPage());
            },
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => _finishIntro(seen: true),
            child: const Text('Maybe later'),
          ),
        ],
      ),
    );
  }

  Widget _introCard(
    ColorScheme scheme, {
    required IconData icon,
    required String title,
    required String benefit,
    required VoidCallback action,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, color: scheme.primary),
              const SizedBox(width: 10),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          Text(benefit),
          const SizedBox(height: 8),
          TextButton(onPressed: action, child: const Text('Take a look')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgTop =
        isDark ? const Color(0xFF172026) : const Color(0xFFEAF5EE);
    final List<String> labels = <String>[
      'Shop',
      'Address',
      'Payment',
      'Delivery',
      'Review',
      'Grow',
    ];

    return Scaffold(
      backgroundColor: scheme.surface,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[bgTop, scheme.surface, scheme.surface],
            stops: const <double>[0.0, 0.24, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints constraints) {
                        final Widget title = Expanded(
                          child: Text(
                            'Set up your shop',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppThemes.poppins(
                              context,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                        final Widget step = Text(
                          'Step ${_currentStep + 1} of $_totalSteps',
                          textAlign: TextAlign.right,
                          maxLines: 2,
                          style: AppThemes.poppins(
                            context,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                        if (constraints.maxWidth < 360) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  IconButton(
                                    onPressed: _back,
                                    icon: const Icon(
                                      Icons.arrow_back_ios_new_rounded,
                                    ),
                                  ),
                                  title,
                                ],
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: step,
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: <Widget>[
                            IconButton(
                              onPressed: _back,
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                              ),
                            ),
                            title,
                            const SizedBox(width: 8),
                            step,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: List<Widget>.generate(_totalSteps, (int i) {
                        return Expanded(
                          child: Container(
                            height: 5,
                            margin: EdgeInsets.only(
                              right: i == _totalSteps - 1 ? 0 : 5,
                            ),
                            decoration: BoxDecoration(
                              color: i <= _currentStep
                                  ? scheme.primary
                                  : scheme.onSurface.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      labels[_currentStep],
                      style: AppThemes.poppins(
                        context,
                        fontSize: 10,
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: <Widget>[
                    _basicStep(scheme),
                    _addressStep(scheme),
                    _paymentStep(scheme),
                    _deliveryStep(scheme),
                    _reviewStep(scheme),
                    _introStep(scheme),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: <Widget>[
                      if (_currentStep > 0)
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSaving ? null : _back,
                            child: const Text('Back'),
                          ),
                        ),
                      if (_currentStep > 0) const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _isSaving ||
                                  _isInitializing ||
                                  _bootstrapFailed
                              ? null
                              : _onContinue,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isSaving
                              ? SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: scheme.onPrimary,
                                  ),
                                )
                              : Text(
                                  _currentStep == 4
                                      ? 'Create shop'
                                      : _currentStep == 5
                                          ? 'Finish'
                                          : 'Continue',
                                  style: AppThemes.poppins(
                                    context,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onPrimary,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onContinue() async {
    if (_currentStep == 0) {
      if (!(_basicFormKey.currentState?.validate() ?? false)) return;
      await _createShop();
    } else if (_currentStep == 1) {
      await _saveAddress();
    } else if (_currentStep == 2) {
      await _savePayment();
    } else if (_currentStep == 3) {
      await _saveDelivery();
    } else if (_currentStep == 4) {
      await _finish();
    } else {
      await _finishIntro(seen: true);
    }
  }
}
