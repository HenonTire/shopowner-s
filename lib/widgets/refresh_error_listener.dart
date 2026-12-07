import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void listenForRefreshFailure<T>(
  WidgetRef ref,
  BuildContext context,
  ProviderListenable<AsyncValue<T>> provider,
  VoidCallback retry,
) {
  ref.listen<AsyncValue<T>>(provider, (
    AsyncValue<T>? previous,
    AsyncValue<T> next,
  ) {
    if (!next.hasError || !next.hasValue || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text("Couldn't refresh."),
          action: SnackBarAction(label: 'Retry', onPressed: retry),
        ),
      );
  });
}
