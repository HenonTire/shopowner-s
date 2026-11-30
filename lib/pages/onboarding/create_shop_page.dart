import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shop_manager/pages/onboarding/import_tutorial_overlay.dart';

import 'package:shop_manager/services/shop_repository.dart';
import 'package:shop_manager/theme/app_themes.dart';

class CreateShopPage extends StatefulWidget {
  const CreateShopPage({super.key});

  @override
  State<CreateShopPage> createState() => _CreateShopPageState();
}

class _CreateShopPageState extends State<CreateShopPage> {
  static const int _totalSteps = 3;

  final PageController _pageController = PageController();
  final GlobalKey<FormState> _basicFormKey = GlobalKey<FormState>();

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _domainCtrl = TextEditingController();
  final TextEditingController _primaryColorCtrl = TextEditingController(text: '#3A7D44');
  final TextEditingController _secondaryColorCtrl = TextEditingController(text: '#FFFFFF');
  final TextEditingController _fontFamilyCtrl = TextEditingController(text: 'Poppins');

  int _currentStep = 0;
  bool _shopCreated = false;

  // Theme step
  List<ShopTheme> _themes = <ShopTheme>[];
  bool _loadingThemes = false;
  String? _themesError;
  int? _selectedThemeId;

  // Appearance step
  Uint8List? _logoBytes;
  String? _logoFileName;
  Uint8List? _bannerBytes;
  String? _bannerFileName;

  bool _isSaving = false;
  String? _error;

  final ImagePicker _picker = ImagePicker();

  static const List<String> _fontOptions = <String>[
    'Poppins', 'Arial', 'Roboto', 'Inter', 'Merriweather', 'Playfair Display', 'Montserrat',
  ];

  @override
  void initState() {
    super.initState();
    for (final TextEditingController c in <TextEditingController>[
      _nameCtrl, _descCtrl, _domainCtrl, _primaryColorCtrl, _secondaryColorCtrl, _fontFamilyCtrl,
    ]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _domainCtrl.dispose();
    _primaryColorCtrl.dispose();
    _secondaryColorCtrl.dispose();
    _fontFamilyCtrl.dispose();
    super.dispose();
  }

  // ── Image helpers ──
  Future<void> _pickLogo() async {
    try {
      final XFile? f = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
      if (f == null || !mounted) return;
      final Uint8List bytes = await f.readAsBytes();
      setState(() {
        _logoBytes = bytes;
        _logoFileName = f.name;
      });
    } on PlatformException catch (_) {
      _snack('Could not open gallery. Check permissions.');
    }
  }

  Future<void> _pickBanner() async {
    try {
      final XFile? f = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (f == null || !mounted) return;
      final Uint8List bytes = await f.readAsBytes();
      setState(() {
        _bannerBytes = bytes;
        _bannerFileName = f.name;
      });
    } on PlatformException catch (_) {
      _snack('Could not open gallery. Check permissions.');
    }
  }

  Color _parseHex(String hex, {Color fallback = Colors.black}) {
    try {
      final String clean = hex.replaceAll('#', '').trim();
      if (clean.length == 6) return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {}
    return fallback;
  }

  bool _isValidHex(String v) => RegExp(r'^#([0-9A-Fa-f]{6})$').hasMatch(v.trim());

  void _snack(String msg, {bool error = false}) {
    final ColorScheme s = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: AppThemes.poppins(context,
              fontSize: 11, fontWeight: FontWeight.w600, color: error ? Colors.red.shade100 : s.onInverseSurface)),
      backgroundColor: error ? Colors.red.shade800 : s.inverseSurface,
    ));
  }

  // ── Navigation ──
  void _goToStep(int step) {
    setState(() => _currentStep = step);
    _pageController.animateToPage(step, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Future<void> _next() async {
    if (_currentStep == 0) {
      if (!(_basicFormKey.currentState?.validate() ?? false)) return;
      if (!_shopCreated) {
        await _createShop();
        return; // _createShop advances the step itself on success
      }
      _goToStep(1);
      return;
    }
    if (_currentStep == 1) {
      await _saveTheme();
      return;
    }
    await _finishAppearance();
  }

  void _back() {
    if (_currentStep > 0) {
      _goToStep(_currentStep - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ── Step 1 submit: create the shop ──
  Future<void> _createShop() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final BackendShopRepository repo = BackendShopRepository();
      await repo.createShop(ShopCreateRequest(
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        domain: _domainCtrl.text.trim().isEmpty ? null : _domainCtrl.text.trim(),
      ));
      if (!mounted) return;
      setState(() => _shopCreated = true);
      _goToStep(1);
      _fetchThemes();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── Step 2: load + save theme ──
  Future<void> _fetchThemes() async {
    setState(() {
      _loadingThemes = true;
      _themesError = null;
    });
    try {
      final List<ShopTheme> themes = await BackendShopRepository().fetchThemes();
      if (!mounted) return;
      setState(() => _themes = themes);
    } catch (e) {
      if (!mounted) return;
      setState(() => _themesError = 'Could not load themes. Pull to retry.');
    } finally {
      if (mounted) setState(() => _loadingThemes = false);
    }
  }

  Future<void> _saveTheme() async {
    // Theme is optional — user can skip and just move on.
    if (_selectedThemeId == null) {
      _goToStep(2);
      return;
    }
    setState(() => _isSaving = true);
    try {
      await BackendShopRepository().updateShop(ShopUpdateRequest(
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        domain: _domainCtrl.text.trim().isEmpty ? null : _domainCtrl.text.trim(),
        themeId: _selectedThemeId,
      ));
      if (!mounted) return;
      _goToStep(2);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save theme selection: $e', error: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── Step 3 submit: appearance, then move on ──
  Future<void> _finishAppearance() async {
    if (!_isValidHex(_primaryColorCtrl.text) || !_isValidHex(_secondaryColorCtrl.text)) {
      _snack('Colours must be valid hex codes, e.g. #3A7D44', error: true);
      return;
    }
    setState(() => _isSaving = true);
    try {
      try {
        await BackendShopRepository().updateThemeSettings(ThemeSettingsUpdateRequest(
          primaryColor: _primaryColorCtrl.text.trim(),
          secondaryColor: _secondaryColorCtrl.text.trim(),
          fontFamily: _fontFamilyCtrl.text.trim(),
          logoBytes: _logoBytes,
          logoFileName: _logoFileName,
          bannerBytes: _bannerBytes,
          bannerFileName: _bannerFileName,
        ));
      } catch (_) {
        if (mounted) _snack('Shop created, but appearance settings couldn\'t be saved. Edit them anytime.', error: true);
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const OnboardingAddProductPage()),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── Mini live preview, shown throughout ──
  Widget _buildPreview(ColorScheme scheme) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final String name = _nameCtrl.text.trim();
    final Color primary = _parseHex(_primaryColorCtrl.text, fallback: scheme.primary);
    final Color secondary = _parseHex(_secondaryColorCtrl.text, fallback: scheme.surface);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2A20) : const Color(0xFFE8F5EE),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: <Widget>[
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(shape: BoxShape.circle, color: primary.withValues(alpha: 0.15)),
                child: _logoBytes != null
                    ? ClipOval(child: Image.memory(_logoBytes!, fit: BoxFit.cover))
                    : Icon(Icons.storefront_outlined, color: primary.withValues(alpha: 0.6), size: 22),
              ),
              Positioned(
                bottom: -2,
                right: -2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: secondary, shape: BoxShape.circle, border: Border.all(color: scheme.surface, width: 2)),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name.isEmpty ? 'Your shop name…' : name,
                  style: AppThemes.poppins(context,
                      fontSize: 14, fontWeight: FontWeight.w700, color: name.isEmpty ? scheme.onSurface.withValues(alpha: 0.35) : scheme.onSurface),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _shopCreated ? 'Shop created — now make it yours' : 'This is how your shop will look',
                  style: AppThemes.poppins(context, fontSize: 10.5, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(ColorScheme scheme, {required String label, String? hint, IconData? icon}) {
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6), width: 0.7),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.5), fontSize: 13),
      prefixIcon: icon != null ? Icon(icon, size: 20, color: scheme.primary) : null,
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.30),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: scheme.primary.withValues(alpha: 0.65), width: 1.0)),
      contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
    );
  }

  // ── Step 1: Shop details ──
  Widget _buildBasicStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Form(
        key: _basicFormKey,
        child: _stepCard(
          scheme,
          icon: Icons.storefront_rounded,
          title: 'Tell us about your shop',
          subtitle: 'This is how customers and Shikela will identify you.',
          children: <Widget>[
            TextFormField(
              controller: _nameCtrl,
              decoration: _fieldDecoration(scheme, label: 'Shop name', hint: 'e.g. Bella\'s Boutique', icon: Icons.badge_outlined),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Enter a shop name (2+ characters)' : null,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: _fieldDecoration(scheme,
                  label: 'Description', hint: 'What do you sell? Tell buyers in a sentence or two.', icon: Icons.notes_rounded),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _domainCtrl,
              decoration: _fieldDecoration(scheme,
                  label: 'Custom domain', hint: 'Optional — e.g. bellas-boutique.com', icon: Icons.link_rounded),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: scheme.errorContainer.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.error_outline_rounded, color: scheme.error, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: TextStyle(color: scheme.error, fontSize: 12.5))),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Step 2: Theme ──
  Widget _buildThemeStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: _stepCard(
        scheme,
        icon: Icons.palette_outlined,
        title: 'Pick a look',
        subtitle: 'A starting point for your storefront layout. You can change this anytime.',
        children: <Widget>[
          if (_loadingThemes)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_themesError != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(_themesError!, style: AppThemes.poppins(context, fontSize: 12, color: scheme.error)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _fetchThemes, child: const Text('Retry')),
              ],
            )
          else if (_themes.isEmpty)
            Text('No themes available yet — you can pick one later from Edit Shop.',
                style: AppThemes.poppins(context, fontSize: 12, color: scheme.onSurfaceVariant))
          else
            ...List<Widget>.generate(_themes.length, (int i) {
              final ShopTheme t = _themes[i];
              final bool selected = _selectedThemeId == t.id;
              return GestureDetector(
                onTap: () => setState(() => _selectedThemeId = t.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: selected ? scheme.primary.withValues(alpha: 0.08) : scheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.6),
                      width: selected ? 1.4 : 0.8,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: t.previewImage != null
                            ? Image.network(t.previewImage!, width: 40, height: 40, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _themeIconFallback(scheme))
                            : _themeIconFallback(scheme),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Text(t.name, style: AppThemes.poppins(context, fontSize: 13, fontWeight: FontWeight.w700)),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(4)),
                                  child: Text('v${t.version}',
                                      style: AppThemes.poppins(context,
                                          fontSize: 8, color: scheme.onSurface.withValues(alpha: 0.45), fontWeight: FontWeight.w500)),
                                ),
                              ],
                            ),
                            if (t.description.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(t.description,
                                  style: AppThemes.poppins(context,
                                      fontSize: 10, color: scheme.onSurface.withValues(alpha: 0.55), fontWeight: FontWeight.w400)),
                            ],
                          ],
                        ),
                      ),
                      if (selected) Icon(Icons.check_circle_rounded, color: scheme.primary, size: 20),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _themeIconFallback(ColorScheme scheme) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
      child: Icon(Icons.web_outlined, color: scheme.primary.withValues(alpha: 0.6), size: 20),
    );
  }

  // ── Step 3: Appearance ──
  Widget _buildAppearanceStep(ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: _stepCard(
        scheme,
        icon: Icons.brush_outlined,
        title: 'Make it yours',
        subtitle: 'Add a logo, banner, and colours — or skip and set these up later.',
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6))),
                child: ClipOval(
                  child: _logoBytes != null
                      ? Image.memory(_logoBytes!, fit: BoxFit.cover)
                      : Icon(Icons.storefront_outlined, color: scheme.onSurface.withValues(alpha: 0.3), size: 28),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickLogo,
                  icon: const Icon(Icons.upload_rounded, size: 15),
                  label: Text(_logoBytes != null ? 'Change logo' : 'Upload logo',
                      style: AppThemes.poppins(context, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text('Banner image', style: AppThemes.poppins(context, fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _pickBanner,
            child: Container(
              height: 100,
              width: double.infinity,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.primary.withValues(alpha: 0.20)),
              ),
              clipBehavior: Clip.antiAlias,
              child: _bannerBytes != null
                  ? Image.memory(_bannerBytes!, fit: BoxFit.cover)
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(Icons.add_photo_alternate_outlined, color: scheme.primary, size: 26),
                          const SizedBox(height: 6),
                          Text('Tap to upload banner',
                              style: AppThemes.poppins(context, fontSize: 11, fontWeight: FontWeight.w600, color: scheme.primary)),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 18),
          Text('Brand colours', style: AppThemes.poppins(context, fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    TextFormField(
                      controller: _primaryColorCtrl,
                      decoration: _fieldDecoration(scheme, label: 'Primary', hint: '#3A7D44'),
                    ),
                    if (!_isValidHex(_primaryColorCtrl.text) && _primaryColorCtrl.text.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text('Invalid hex',
                            style: AppThemes.poppins(context, fontSize: 10, color: Colors.red.shade400, fontWeight: FontWeight.w500)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    TextFormField(
                      controller: _secondaryColorCtrl,
                      decoration: _fieldDecoration(scheme, label: 'Secondary', hint: '#FFFFFF'),
                    ),
                    if (!_isValidHex(_secondaryColorCtrl.text) && _secondaryColorCtrl.text.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text('Invalid hex',
                            style: AppThemes.poppins(context, fontSize: 10, color: Colors.red.shade400, fontWeight: FontWeight.w500)),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Font family', style: AppThemes.poppins(context, fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _fontOptions.contains(_fontFamilyCtrl.text) ? _fontFamilyCtrl.text : _fontOptions.first,
            isExpanded: true,
            decoration: _fieldDecoration(scheme, label: 'Font'),
            items: _fontOptions.map((String f) => DropdownMenuItem<String>(value: f, child: Text(f))).toList(),
            onChanged: (String? v) {
              if (v != null) {
                _fontFamilyCtrl.text = v;
                setState(() {});
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _stepCard(
    ColorScheme scheme, {
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: <BoxShadow>[BoxShadow(color: scheme.primary.withValues(alpha: 0.06), blurRadius: 20, offset: const Offset(0, 6))],
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: scheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: AppThemes.poppins(context, fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: AppThemes.poppins(context, fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.55), fontWeight: FontWeight.w500)),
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

  // ── Header with progress ──
  Widget _buildHeader(BuildContext context, ColorScheme scheme) {
    const List<String> stepLabels = <String>['Shop info', 'Theme', 'Appearance'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(onPressed: _back, icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18)),
              const SizedBox(width: 2),
              Expanded(
                child: Text('Let\'s build your shop', style: AppThemes.poppins(context, fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: List<Widget>.generate(_totalSteps, (int i) {
              final bool done = i < _currentStep;
              final bool active = i == _currentStep;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == _totalSteps - 1 ? 0 : 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        height: 5,
                        decoration: BoxDecoration(
                          color: (done || active) ? scheme.primary : scheme.onSurface.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        stepLabels[i],
                        style: AppThemes.poppins(context,
                            fontSize: 10,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                            color: active ? scheme.primary : scheme.onSurface.withValues(alpha: 0.45)),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildBottomActions(BuildContext context, ColorScheme scheme) {
    final bool isLastStep = _currentStep == _totalSteps - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            if (_currentStep > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSaving ? null : _back,
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: Text('Back', style: AppThemes.poppins(context, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ),
            if (_currentStep > 0) const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _next,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isSaving
                    ? SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onPrimary))
                    : Text(
                        isLastStep ? 'Finish setup' : 'Continue',
                        style: AppThemes.poppins(context, fontSize: 13, fontWeight: FontWeight.w700, color: scheme.onPrimary),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _buildHeader(context, scheme),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: _buildPreview(scheme),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: <Widget>[
                  _buildBasicStep(scheme),
                  _buildThemeStep(scheme),
                  _buildAppearanceStep(scheme),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomActions(context, scheme),
    );
  }
}