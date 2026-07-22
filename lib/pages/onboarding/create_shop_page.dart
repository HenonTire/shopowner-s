import 'package:flutter/material.dart';
import 'package:shop_manager/services/shop_repository.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/pages/onboarding/product_tutorial_overlay.dart';

class CreateShopPage extends StatefulWidget {
  const CreateShopPage({super.key});

  @override
  State<CreateShopPage> createState() => _CreateShopPageState();
}

class _CreateShopPageState extends State<CreateShopPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _domainCtrl = TextEditingController();
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _domainCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    try {
      final ShopCreateRequest req = ShopCreateRequest(
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        domain: _domainCtrl.text.trim().isEmpty ? null : _domainCtrl.text.trim(),
      );
      final BackendShopRepository repo = BackendShopRepository();
      await repo.createShop(req);

      if (!mounted) return;
      // Go to product tutorial which wraps AddProductPage
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const OnboardingAddProductPage()));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create your shop'),
        backgroundColor: scheme.surface,
        foregroundColor: scheme.primary,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Shop name'),
                      validator: (v) => (v == null || v.trim().length < 2) ? 'Enter shop name' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _descCtrl,
                      decoration: const InputDecoration(labelText: 'Description'),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _domainCtrl,
                      decoration: const InputDecoration(labelText: 'Domain (optional)'),
                    ),
                    const SizedBox(height: 12),
                    if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                        const SizedBox(width: 12),
                        ElevatedButton(onPressed: _isSaving ? null : _submit, child: const Text('Create shop')),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Live preview
                    Card(
                      margin: const EdgeInsets.only(top: 16),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_nameCtrl.text.isEmpty ? 'Your shop name...' : _nameCtrl.text, style: AppThemes.poppins(context, fontSize: 16, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Text(_descCtrl.text.isEmpty ? 'Short description visible to buyers.' : _descCtrl.text, style: AppThemes.poppins(context, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
