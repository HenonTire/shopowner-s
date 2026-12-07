import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:async';

Map<String, String> _mappedFieldErrors(
  Object error,
  Map<String, List<String>> aliases,
) {
  if (error is! AppException) return <String, String>{};
  final Map<String, String> mapped = <String, String>{};
  for (final MapEntry<String, String> entry in error.fieldErrors.entries) {
    final String normalized = entry.key.toLowerCase().replaceAll('-', '_');
    for (final MapEntry<String, List<String>> field in aliases.entries) {
      if (field.value.contains(normalized)) {
        mapped[field.key] = entry.value;
        break;
      }
    }
  }
  return mapped;
}

void _focusFirstError(
  Map<String, String> errors,
  Map<String, FocusNode> nodes,
) {
  for (final String field in errors.keys) {
    final FocusNode? node = nodes[field];
    if (node != null) {
      node.requestFocus();
      return;
    }
  }
}

void _showSaveFailure(BuildContext context, Object error) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        safeUserMessage(error),
        style: AppThemes.poppins(
          context,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: scheme.onError,
        ),
      ),
      backgroundColor: scheme.error,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

// ─────────────────────────────────────────────
// ENTRY POINT — drop any of these cards into
// your edit screens wherever you need them.
// ─────────────────────────────────────────────

// ══════════════════════════════════════════════
// 1. PERSONAL INFORMATION EDIT CARD
// ══════════════════════════════════════════════
class PersonalInfoEditCard extends StatefulWidget {
  const PersonalInfoEditCard({
    super.key,
    required this.initialName,
    required this.initialEmail,
    required this.initialPhone,
    required this.initialUsername,
    required this.onSave,
  });

  final String initialName;
  final String initialEmail;
  final String initialPhone;
  final String initialUsername;
  final Future<void> Function({
    required String name,
    required String email,
    required String phone,
    required String username,
  })
  onSave;

  @override
  State<PersonalInfoEditCard> createState() => _PersonalInfoEditCardState();
}

class _PersonalInfoEditCardState extends State<PersonalInfoEditCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final Map<String, FocusNode> _focus = <String, FocusNode>{
    'name': FocusNode(),
    'email': FocusNode(),
    'phone': FocusNode(),
    'username': FocusNode(),
  };
  Map<String, String> _fieldErrors = <String, String>{};

  void _clearError(String field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors.remove(field));
  }

  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _usernameCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _emailCtrl = TextEditingController(text: widget.initialEmail);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _usernameCtrl = TextEditingController(text: widget.initialUsername);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _usernameCtrl.dispose();
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        username: _usernameCtrl.text.trim(),
      );
    } catch (e) {
      if (mounted) {
        final Map<String, String> mapped = _mappedFieldErrors(e, const {
          'name': ['name', 'first_name', 'last_name'],
          'email': ['email'],
          'phone': ['phone', 'phone_number'],
          'username': ['username'],
        });
        if (mapped.isNotEmpty) {
          setState(() => _fieldErrors = mapped);
          _focusFirstError(mapped, _focus);
        } else {
          _showSaveFailure(context, e);
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditCard(
      title: 'Personal Information',
      icon: Icons.person_outline_rounded,
      onSave: _submit,
      saving: _saving,
      child: Form(
        key: _formKey,
        child: Column(
          children: <Widget>[
            _Field(
              controller: _nameCtrl,
              label: 'Full name',
              icon: Icons.badge_outlined,
              focusNode: _focus['name'],
              errorText: _fieldErrors['name'],
              onChanged: (_) => _clearError('name'),
              validator: _requiredValidator('Full name'),
            ),
            _Field(
              controller: _emailCtrl,
              label: 'Email address',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              focusNode: _focus['email'],
              errorText: _fieldErrors['email'],
              onChanged: (_) => _clearError('email'),
              validator: (String? v) {
                if (v == null || v.trim().isEmpty) return 'Email is required';
                if (!v.contains('@')) return 'Enter a valid email';
                return null;
              },
            ),
            _Field(
              controller: _phoneCtrl,
              label: 'Phone number',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              focusNode: _focus['phone'],
              errorText: _fieldErrors['phone'],
              onChanged: (_) => _clearError('phone'),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[+\d\s]')),
              ],
              validator: _requiredValidator('Phone number'),
            ),
            _Field(
              controller: _usernameCtrl,
              label: 'Username',
              icon: Icons.alternate_email_rounded,
              focusNode: _focus['username'],
              errorText: _fieldErrors['username'],
              onChanged: (_) => _clearError('username'),
              validator: _requiredValidator('Username'),
              hint: '@yourname',
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
// 2. ADDRESS EDIT CARD
// ══════════════════════════════════════════════
class AddressEditCard extends StatefulWidget {
  const AddressEditCard({
    super.key,
    required this.initialShipping,
    required this.initialBilling,
    required this.onSave,
  });

  final String initialShipping;
  final String initialBilling;
  final Future<void> Function({
    required String shipping,
    required String billing,
  })
  onSave;

  @override
  State<AddressEditCard> createState() => _AddressEditCardState();
}

class _AddressEditCardState extends State<AddressEditCard> {
  static const String _draftKey = 'profile_address_edit_draft_v1';
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final Map<String, FocusNode> _focus = <String, FocusNode>{
    'shipping': FocusNode(),
    'billing': FocusNode(),
  };
  Map<String, String> _fieldErrors = <String, String>{};
  late final TextEditingController _shippingCtrl;
  late final TextEditingController _billingCtrl;
  bool _saving = false;
  bool _sameBilling = false;
  bool _hasDraft = false;
  bool _restoringDraft = false;
  Timer? _draftTimer;

  void _clearError(String field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors.remove(field));
  }

  @override
  void initState() {
    super.initState();
    _shippingCtrl = TextEditingController(text: widget.initialShipping);
    _billingCtrl = TextEditingController(text: widget.initialBilling);
    _restoreDraft();
  }

  @override
  void dispose() {
    _shippingCtrl.dispose();
    _billingCtrl.dispose();
    _draftTimer?.cancel();
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? value = prefs.getString(_draftKey);
      if (!mounted || value == null) return;
      final Map<String, dynamic> draft =
          jsonDecode(value) as Map<String, dynamic>;
      _restoringDraft = true;
      _shippingCtrl.text = draft['shipping'] as String? ?? _shippingCtrl.text;
      _billingCtrl.text = draft['billing'] as String? ?? _billingCtrl.text;
      if (mounted) setState(() => _hasDraft = true);
    } catch (_) {
      // Drafts are best effort; preserve what the user entered in memory.
    } finally {
      _restoringDraft = false;
    }
  }

  void _scheduleDraftSave() {
    if (_restoringDraft) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _draftKey,
          jsonEncode(<String, String>{
            'shipping': _shippingCtrl.text,
            'billing': _billingCtrl.text,
          }),
        );
        if (mounted) setState(() => _hasDraft = true);
      } catch (_) {}
    });
  }

  Future<void> _discardDraft() async {
    _draftTimer?.cancel();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    if (!mounted) return;
    _restoringDraft = true;
    _shippingCtrl.text = widget.initialShipping;
    _billingCtrl.text = widget.initialBilling;
    _restoringDraft = false;
    setState(() => _hasDraft = false);
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        shipping: _shippingCtrl.text.trim(),
        billing: _sameBilling
            ? _shippingCtrl.text.trim()
            : _billingCtrl.text.trim(),
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
      if (mounted) setState(() => _hasDraft = false);
    } catch (e) {
      if (mounted) {
        final Map<String, String> mapped = _mappedFieldErrors(e, const {
          'shipping': [
            'shipping',
            'shipping_address',
            'full_address',
            'address',
          ],
          'billing': ['billing', 'billing_address'],
        });
        if (mapped.isNotEmpty) {
          setState(() => _fieldErrors = mapped);
          _focusFirstError(mapped, _focus);
        } else {
          _showSaveFailure(context, e);
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return _EditCard(
      title: 'Address Management',
      icon: Icons.location_on_outlined,
      onSave: _submit,
      saving: _saving,
      child: Form(
        key: _formKey,
        child: Column(
          children: <Widget>[
            if (_hasDraft)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _discardDraft,
                  child: const Text('Discard saved address draft'),
                ),
              ),
            _SectionLabel(label: 'Shipping address'),
            _Field(
              controller: _shippingCtrl,
              label: 'Street, city, country',
              icon: Icons.local_shipping_outlined,
              focusNode: _focus['shipping'],
              errorText: _fieldErrors['shipping'],
              maxLines: 2,
              validator: _requiredValidator('Shipping address'),
              onChanged: (_) {
                _clearError('shipping');
                _scheduleDraftSave();
                if (_sameBilling) setState(() {});
              },
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Transform.scale(
                  scale: 0.82,
                  child: Checkbox(
                    value: _sameBilling,
                    onChanged: (bool? v) =>
                        setState(() => _sameBilling = v ?? false),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                Text(
                  'Same as billing address',
                  style: AppThemes.poppins(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!_sameBilling) ...<Widget>[
              _SectionLabel(label: 'Billing address'),
              _Field(
                controller: _billingCtrl,
                label: 'Street, city, country',
                icon: Icons.receipt_long_outlined,
                focusNode: _focus['billing'],
                errorText: _fieldErrors['billing'],
                onChanged: (_) {
                  _clearError('billing');
                  _scheduleDraftSave();
                },
                maxLines: 2,
                validator: _requiredValidator('Billing address'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
// 3. PAYMENT METHODS EDIT CARD
// ══════════════════════════════════════════════
class PaymentEditCard extends StatefulWidget {
  const PaymentEditCard({
    super.key,
    required this.initialMobile,
    required this.initialPayoutBank,
    required this.initialBankAccount,
    this.hasExistingBankAccount = false,
    required this.isSeller,
    required this.onSave,
  });

  final String initialMobile;
  final String initialPayoutBank;
  final String initialBankAccount;
  final bool hasExistingBankAccount;
  final bool isSeller;
  final Future<void> Function({
    required String mobile,
    required String payoutBank,
    required String bankAccount,
  })
  onSave;

  @override
  State<PaymentEditCard> createState() => _PaymentEditCardState();
}

class _PaymentEditCardState extends State<PaymentEditCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final Map<String, FocusNode> _focus = <String, FocusNode>{
    'mobile': FocusNode(),
    'payoutBank': FocusNode(),
    'bankAccount': FocusNode(),
  };
  Map<String, String> _fieldErrors = <String, String>{};
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _bankNameCtrl;
  late final TextEditingController _bankAccountCtrl;
  bool _saving = false;

  void _clearError(String field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors.remove(field));
  }

  @override
  void initState() {
    super.initState();
    _mobileCtrl = TextEditingController(text: widget.initialMobile);
    _bankNameCtrl = TextEditingController(text: widget.initialPayoutBank);
    _bankAccountCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _mobileCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankAccountCtrl.dispose();
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        mobile: _mobileCtrl.text.trim(),
        payoutBank: _bankNameCtrl.text.trim(),
        bankAccount: _bankAccountCtrl.text.trim(),
      );
    } catch (e) {
      if (mounted) {
        final Map<String, String> mapped = _mappedFieldErrors(e, const {
          'mobile': ['mobile', 'phone', 'phone_number', 'telebirr'],
          'payoutBank': ['bank', 'bank_name', 'provider_name', 'payout_bank'],
          'bankAccount': ['account', 'account_number', 'bank_account'],
        });
        if (mapped.isNotEmpty) {
          setState(() => _fieldErrors = mapped);
          _focusFirstError(mapped, _focus);
        } else {
          _showSaveFailure(context, e);
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditCard(
      title: 'Payment Methods',
      icon: Icons.account_balance_wallet_outlined,
      onSave: _submit,
      saving: _saving,
      child: Form(
        key: _formKey,
        child: Column(
          children: <Widget>[
            _SectionLabel(label: 'Mobile money'),
            _Field(
              controller: _mobileCtrl,
              label: 'Telebirr number',
              icon: Icons.phone_android_rounded,
              focusNode: _focus['mobile'],
              errorText: _fieldErrors['mobile'],
              onChanged: (_) => _clearError('mobile'),
              keyboardType: TextInputType.phone,
              validator: _requiredValidator('Mobile number'),
            ),
            if (widget.isSeller) ...<Widget>[
              const SizedBox(height: 4),
              _SectionLabel(label: 'Payout details'),
              _Field(
                controller: _bankNameCtrl,
                label: 'Payout bank',
                icon: Icons.account_balance_outlined,
                focusNode: _focus['payoutBank'],
                errorText: _fieldErrors['payoutBank'],
                onChanged: (_) => _clearError('payoutBank'),
                validator: _requiredValidator('Payout bank'),
              ),
              _Field(
                controller: _bankAccountCtrl,
                label: widget.hasExistingBankAccount
                    ? 'Replace bank account number (optional)'
                    : 'Bank account number',
                icon: Icons.payments_outlined,
                focusNode: _focus['bankAccount'],
                errorText: _fieldErrors['bankAccount'],
                onChanged: (_) => _clearError('bankAccount'),
                keyboardType: TextInputType.number,
                obscureText: true,
                hint: widget.hasExistingBankAccount
                    ? 'Leave blank to keep the account on file'
                    : null,
                validator: widget.hasExistingBankAccount
                    ? null
                    : _requiredValidator('Bank account'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
// 4. DELIVERY & SHIPPING EDIT CARD
// ══════════════════════════════════════════════
class DeliveryEditCard extends StatefulWidget {
  const DeliveryEditCard({
    super.key,
    required this.initialRegions,
    required this.initialFee,
    required this.initialPickup,
    required this.initialProcessingTime,
    required this.processingTimes,
    required this.onSave,
  });

  final String initialRegions;
  final String initialFee;
  final bool initialPickup;
  final String initialProcessingTime;
  final List<String> processingTimes;
  final Future<void> Function({
    required String regions,
    required String fee,
    required bool pickup,
    required String processingTime,
  })
  onSave;

  @override
  State<DeliveryEditCard> createState() => _DeliveryEditCardState();
}

class _DeliveryEditCardState extends State<DeliveryEditCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final Map<String, FocusNode> _focus = <String, FocusNode>{
    'regions': FocusNode(),
    'fee': FocusNode(),
  };
  Map<String, String> _fieldErrors = <String, String>{};
  late final TextEditingController _regionsCtrl;
  late final TextEditingController _feeCtrl;
  late bool _pickup;
  late String _processingTime;
  bool _saving = false;

  void _clearError(String field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors.remove(field));
  }

  @override
  void initState() {
    super.initState();
    _regionsCtrl = TextEditingController(text: widget.initialRegions);
    _feeCtrl = TextEditingController(text: widget.initialFee);
    _pickup = widget.initialPickup;
    _processingTime = widget.initialProcessingTime;
  }

  @override
  void dispose() {
    _regionsCtrl.dispose();
    _feeCtrl.dispose();
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        regions: _regionsCtrl.text.trim(),
        fee: _feeCtrl.text.trim(),
        pickup: _pickup,
        processingTime: _processingTime,
      );
    } catch (e) {
      if (mounted) {
        final Map<String, String> mapped = _mappedFieldErrors(e, const {
          'regions': ['regions', 'delivery_regions'],
          'fee': ['fee', 'delivery_fee'],
        });
        if (mapped.isNotEmpty) {
          setState(() => _fieldErrors = mapped);
          _focusFirstError(mapped, _focus);
        } else {
          _showSaveFailure(context, e);
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditCard(
      title: 'Delivery & Shipping',
      icon: Icons.local_shipping_outlined,
      onSave: _submit,
      saving: _saving,
      child: Form(
        key: _formKey,
        child: Column(
          children: <Widget>[
            _Field(
              controller: _regionsCtrl,
              label: 'Delivery regions (comma separated)',
              icon: Icons.map_outlined,
              focusNode: _focus['regions'],
              errorText: _fieldErrors['regions'],
              onChanged: (_) => _clearError('regions'),
              hint: 'Addis Ababa, Adama, Bishoftu',
              maxLines: 2,
              validator: _requiredValidator('Delivery regions'),
            ),
            _Field(
              controller: _feeCtrl,
              label: 'Delivery fee (ETB)',
              icon: Icons.sell_outlined,
              focusNode: _focus['fee'],
              errorText: _fieldErrors['fee'],
              onChanged: (_) => _clearError('fee'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              validator: _requiredValidator('Delivery fee'),
            ),
            const SizedBox(height: 4),
            _ToggleRow(
              icon: Icons.shopping_bag_outlined,
              title: 'Pickup availability',
              subtitle: _pickup
                  ? 'Customers can pick up orders'
                  : 'Pickup is disabled',
              value: _pickup,
              onChanged: (bool v) => setState(() => _pickup = v),
            ),
            const SizedBox(height: 10),
            _DropdownField<String>(
              label: 'Processing time',
              icon: Icons.timelapse_rounded,
              value: _processingTime,
              items: widget.processingTimes,
              onChanged: (String? v) {
                if (v != null) setState(() => _processingTime = v);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
// 5. NOTIFICATIONS EDIT CARD
// ══════════════════════════════════════════════
class NotificationsEditCard extends StatefulWidget {
  const NotificationsEditCard({
    super.key,
    required this.initialPush,
    required this.initialEmail,
    required this.onSave,
  });

  final bool initialPush;
  final bool initialEmail;
  final Future<void> Function({required bool push, required bool email}) onSave;

  @override
  State<NotificationsEditCard> createState() => _NotificationsEditCardState();
}

class _NotificationsEditCardState extends State<NotificationsEditCard> {
  late bool _push;
  late bool _email;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _push = widget.initialPush;
    _email = widget.initialEmail;
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(push: _push, email: _email);
    } catch (e) {
      if (mounted) {
        final ColorScheme scheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              safeUserMessage(e),
              style: AppThemes.poppins(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onError,
              ),
            ),
            backgroundColor: scheme.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditCard(
      title: 'Notifications',
      icon: Icons.notifications_none_rounded,
      onSave: _submit,
      saving: _saving,
      child: Column(
        children: <Widget>[
          _ToggleRow(
            icon: Icons.notifications_active_outlined,
            title: 'Push notifications',
            subtitle: 'Alerts on this device',
            value: _push,
            onChanged: (bool v) => setState(() => _push = v),
          ),
          _ToggleRow(
            icon: Icons.mark_email_unread_outlined,
            title: 'Email notifications',
            subtitle: 'Account and order emails',
            value: _email,
            onChanged: (bool v) => setState(() => _email = v),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════
// 6. SECURITY EDIT CARD
// ══════════════════════════════════════════════
class SecurityEditCard extends StatefulWidget {
  const SecurityEditCard({
    super.key,
    required this.onSave,
    required this.onLogoutAll,
    required this.onDeleteAccount,
  });

  final Future<void> Function({
    required String currentPassword,
    required String newPassword,
  })
  onSave;
  final Future<void> Function() onLogoutAll;
  final Future<void> Function(String password)
  onDeleteAccount; // now needs the password

  @override
  State<SecurityEditCard> createState() => _SecurityEditCardState();
}

class _SecurityEditCardState extends State<SecurityEditCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _saving = false;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final TextEditingController pwCtrl = TextEditingController();
    final GlobalKey<FormState> dialogFormKey = GlobalKey<FormState>();
    bool obscure = true;
    final scheme = Theme.of(context).colorScheme;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Text(
                'Delete account?',
                style: AppThemes.poppins(
                  context,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: Form(
                key: dialogFormKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'This action is permanent and cannot be undone. Enter your password to confirm.',
                      style: AppThemes.poppins(context, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: pwCtrl,
                      obscureText: obscure,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 18,
                          ),
                          onPressed: () =>
                              setDialogState(() => obscure = !obscure),
                        ),
                        filled: false,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                            width: 0.7,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                            width: 0.7,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: scheme.primary.withValues(alpha: 0.65),
                            width: 1.0,
                          ),
                        ),
                      ),
                      validator: (String? v) => (v == null || v.isEmpty)
                          ? 'Password is required'
                          : null,
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(
                    'Cancel',
                    style: AppThemes.poppins(context, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    if (dialogFormKey.currentState?.validate() ?? false) {
                      Navigator.of(dialogContext).pop(true);
                    }
                  },
                  child: Text(
                    'Delete',
                    style: AppThemes.poppins(
                      context,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFC62828),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      await widget.onDeleteAccount(pwCtrl.text);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        currentPassword: _currentCtrl.text,
        newPassword: _newCtrl.text,
      );
      _currentCtrl.clear();
      _newCtrl.clear();
      _confirmCtrl.clear();
    } catch (e) {
      if (mounted) {
        final ColorScheme scheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              safeUserMessage(e),
              style: AppThemes.poppins(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onError,
              ),
            ),
            backgroundColor: scheme.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return _EditCard(
      title: 'Security',
      icon: Icons.lock_outline_rounded,
      onSave: _submit,
      saving: _saving,
      child: Form(
        key: _formKey,
        child: Column(
          children: <Widget>[
            _SectionLabel(label: 'Change password'),
            _Field(
              controller: _currentCtrl,
              label: 'Current password',
              icon: Icons.lock_outline_rounded,
              obscureText: !_showCurrent,
              suffixIcon: IconButton(
                icon: Icon(
                  _showCurrent
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                onPressed: () => setState(() => _showCurrent = !_showCurrent),
              ),
              validator: _requiredValidator('Current password'),
            ),
            _Field(
              controller: _newCtrl,
              label: 'New password',
              icon: Icons.vpn_key_outlined,
              obscureText: !_showNew,
              suffixIcon: IconButton(
                icon: Icon(
                  _showNew
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                onPressed: () => setState(() => _showNew = !_showNew),
              ),
              validator: (String? v) {
                if (v == null || v.isEmpty) return 'New password is required';
                if (v.length < 8) return 'At least 8 characters';
                return null;
              },
            ),
            _Field(
              controller: _confirmCtrl,
              label: 'Confirm new password',
              icon: Icons.check_circle_outline_rounded,
              obscureText: !_showConfirm,
              suffixIcon: IconButton(
                icon: Icon(
                  _showConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                onPressed: () => setState(() => _showConfirm = !_showConfirm),
              ),
              validator: (String? v) {
                if (v != _newCtrl.text) return 'Passwords do not match';
                return null;
              },
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _DangerRow(
              icon: Icons.logout_rounded,
              label: 'Logout from all devices',
              color: scheme.onSurface,
              onTap: () => widget.onLogoutAll(),
            ),
            const SizedBox(height: 6),
            _DangerRow(
              icon: Icons.delete_outline_rounded,
              label: 'Delete account',
              color: const Color(0xFFC62828),
              onTap: _confirmDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
// 7. 885ERENCES EDIT CARD
// ══════════════════════════════════════════════
class PreferencesEditCard extends StatefulWidget {
  const PreferencesEditCard({
    super.key,
    required this.initialLanguage,
    required this.initialCurrency,
    required this.initialDarkMode,
    required this.languages,
    required this.currencies,
    required this.onSave,
    this.onThemeChanged,
  });

  final String initialLanguage;
  final String initialCurrency;
  final bool initialDarkMode;
  final List<String> languages;
  final List<String> currencies;
  final void Function({
    required String language,
    required String currency,
    required bool darkMode,
  })
  onSave;
  final ValueChanged<bool>? onThemeChanged;

  @override
  State<PreferencesEditCard> createState() => _PreferencesEditCardState();
}

class _PreferencesEditCardState extends State<PreferencesEditCard> {
  late String _language;
  late String _currency;
  late bool _darkMode;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _language = widget.initialLanguage;
    _currency = widget.initialCurrency;
    _darkMode = widget.initialDarkMode;
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    widget.onSave(
      language: _language,
      currency: _currency,
      darkMode: _darkMode,
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return _EditCard(
      title: 'Preferences',
      icon: Icons.tune_rounded,
      onSave: _submit,
      saving: _saving,
      child: Column(
        children: <Widget>[
          _DropdownField<String>(
            label: 'Language',
            icon: Icons.language_rounded,
            value: _language,
            items: widget.languages,
            onChanged: (String? v) {
              if (v != null) setState(() => _language = v);
            },
          ),
          const SizedBox(height: 10),
          _DropdownField<String>(
            label: 'Currency',
            icon: Icons.attach_money_rounded,
            value: _currency,
            items: widget.currencies,
            onChanged: (String? v) {
              if (v != null) setState(() => _currency = v);
            },
          ),
          const SizedBox(height: 4),
          _ToggleRow(
            icon: _darkMode
                ? Icons.dark_mode_outlined
                : Icons.light_mode_outlined,
            title: 'Dark mode',
            subtitle: _darkMode
                ? 'Dark appearance enabled'
                : 'Light appearance enabled',
            value: _darkMode,
            onChanged: (bool v) {
              setState(() => _darkMode = v);
              widget.onThemeChanged?.call(v);
            },
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════
// SHARED PRIVATE BUILDING BLOCKS
// ═════════════════════════════════════════════

class _EditCard extends StatelessWidget {
  const _EditCard({
    required this.title,
    required this.icon,
    required this.child,
    required this.onSave,
    required this.saving,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final VoidCallback onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Header
          Row(
            children: <Widget>[
              Container(
                height: 34,
                width: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: scheme.primary, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
          const SizedBox(height: 16),
          // Save button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: saving ? null : onSave,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: saving
                  ? SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onPrimary,
                      ),
                    )
                  : Text(
                      'Save changes',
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
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
    this.obscureText = false,
    this.maxLines = 1,
    this.inputFormatters,
    this.validator,
    this.hint,
    this.suffixIcon,
    this.onChanged,
    this.focusNode,
    this.errorText,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool obscureText;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final String? hint;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color mutedColor = scheme.onSurface.withValues(
      alpha: isDark ? 0.78 : 0.64,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        obscureText: obscureText,
        maxLines: obscureText ? 1 : maxLines,
        inputFormatters: inputFormatters,
        validator: validator,
        onChanged: onChanged,
        style: AppThemes.poppins(
          context,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          hintStyle: AppThemes.poppins(
            context,
            fontSize: 11,
            color: scheme.onSurface.withValues(alpha: 0.35),
          ),
          labelStyle: AppThemes.poppins(
            context,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: mutedColor,
          ),
          prefixIcon: Icon(
            icon,
            size: 18,
            color: scheme.onSurface.withValues(alpha: 0.52),
          ),
          suffixIcon: suffixIcon,
          filled: true,
          fillColor: scheme.onPrimary.withValues(alpha: 0.03),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: scheme.onSurface.withValues(alpha: 0.14),
              width: 0.7,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: scheme.onSurface.withValues(alpha: 0.14),
              width: 0.7,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: scheme.primary.withValues(alpha: 0.40),
              width: 1,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFC62828), width: 0.8),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFC62828), width: 1),
          ),
          errorStyle: AppThemes.poppins(
            context,
            fontSize: 10,
            color: const Color(0xFFC62828),
          ),
          errorText: errorText,
        ),
      ),
    );
  }
}

class _DropdownField<T> extends StatelessWidget {
  const _DropdownField({
    required this.label,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final T value;
  final List<T> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      icon: Icon(
        Icons.keyboard_arrow_down_rounded,
        color: scheme.onSurface.withValues(alpha: 0.52),
        size: 18,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppThemes.poppins(
          context,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface.withValues(alpha: isDark ? 0.78 : 0.64),
        ),
        prefixIcon: Icon(
          icon,
          size: 18,
          color: scheme.onSurface.withValues(alpha: 0.52),
        ),
        filled: true,
        fillColor: scheme.onPrimary.withValues(alpha: 0.03),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: scheme.onSurface.withValues(alpha: 0.14),
            width: 0.7,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: scheme.onSurface.withValues(alpha: 0.14),
            width: 0.7,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: scheme.primary.withValues(alpha: 0.40),
            width: 1,
          ),
        ),
      ),
      items: items
          .map(
            (T item) => DropdownMenuItem<T>(
              value: item,
              child: Text(
                item.toString(),
                style: AppThemes.poppins(
                  context,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 19, color: scheme.onSurface.withValues(alpha: 0.58)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface.withValues(alpha: 0.56),
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              value: value,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style: AppThemes.poppins(
          context,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface.withValues(alpha: 0.50),
        ),
      ),
    );
  }
}

class _DangerRow extends StatelessWidget {
  const _DangerRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 19, color: color.withValues(alpha: 0.80)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: color.withValues(alpha: 0.40),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════
// SHARED VALIDATOR HELPER
// ═════════════════════════════════════════════
FormFieldValidator<String> _requiredValidator(String fieldName) {
  return (String? value) {
    if (value == null || value.trim().isEmpty) return '$fieldName is required';
    return null;
  };
}
