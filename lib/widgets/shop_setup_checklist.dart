import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> completeShopSetupChecklistItem(String item) async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  await preferences.remove('shop_setup_checklist_$item');
}

Future<bool> shopSetupIntroWasSeen() async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  return preferences.getBool('shop_setup_suppliers_marketers_seen') == true;
}

Future<void> markShopSetupIntroSeen() async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  await preferences.setBool('shop_setup_suppliers_marketers_seen', true);
}

class ShopSetupChecklist extends StatelessWidget {
  const ShopSetupChecklist({
    super.key,
    required this.payment,
    required this.delivery,
    required this.onPayment,
    required this.onDelivery,
    required this.onDismiss,
  });

  final bool payment;
  final bool delivery;
  final VoidCallback onPayment;
  final VoidCallback onDelivery;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Finish setting up your shop',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Dismiss checklist',
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          if (payment)
            TextButton.icon(
              onPressed: onPayment,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Add payout method'),
            ),
          if (delivery)
            TextButton.icon(
              onPressed: onDelivery,
              icon: const Icon(Icons.local_shipping_outlined),
              label: const Text('Set delivery'),
            ),
        ],
      ),
    );
  }
}
