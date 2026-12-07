import 'package:flutter/material.dart';
import 'package:shop_manager/pages/main_navigation_page.dart';

/// The existing seller landing destination is the first tab of
/// [MainNavigationPage]. This app uses page-based navigation, not named routes.
WidgetBuilder get sellerHomePageBuilder =>
    (BuildContext context) => const MainNavigationPage();

void replaceWithSellerHome(
  BuildContext context, {
  WidgetBuilder? pageBuilder,
}) {
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: pageBuilder ?? sellerHomePageBuilder),
    (Route<dynamic> route) => false,
  );
}
