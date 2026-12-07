import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_manager/widgets/retained_future_builder.dart';

void main() {
  testWidgets('refresh failure retains old content and offers retry', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_HarnessState> key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key));
    await tester.pumpAndSettle();
    expect(find.text('Loaded report'), findsOneWidget);

    key.currentState!.refreshWithFailure();
    await tester.pump();
    key.currentState!.completeFailure();
    await tester.pump();
    await tester.pump();
    expect(find.text('Loaded report'), findsOneWidget);
    expect(find.text('Couldn’t refresh. Retry'), findsOneWidget);
  });

  testWidgets('one section failure does not replace another section', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: _IndependentSections()));
    await tester.pumpAndSettle();
    expect(find.text('Working section'), findsOneWidget);
    expect(find.text('Other section failed'), findsOneWidget);
  });
}

class _Harness extends StatefulWidget {
  const _Harness({super.key});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  Future<String> _future = Future<String>.value('Loaded report');
  Completer<String>? _failure;

  void refreshWithFailure() {
    _failure = Completer<String>();
    setState(() {
      _future = _failure!.future;
    });
  }

  void completeFailure() => _failure!.completeError(StateError('offline'));

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: RetainedFutureBuilder<String>(
        future: _future,
        builder:
            (
              BuildContext context,
              AsyncSnapshot<String> snapshot,
              bool refreshFailed,
            ) => Column(
              children: <Widget>[
                Text(snapshot.data ?? 'Loading'),
                if (refreshFailed) const Text('Couldn’t refresh. Retry'),
              ],
            ),
      ),
    ),
  );
}

class _IndependentSections extends StatelessWidget {
  const _IndependentSections();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: <Widget>[
        RetainedFutureBuilder<String>(
          future: Future<String>.value('Working section'),
          builder: (BuildContext context, AsyncSnapshot<String> snapshot, _) =>
              Text(snapshot.data ?? 'Loading'),
        ),
        RetainedFutureBuilder<String>(
          future: Future<String>.error(StateError('offline')),
          builder:
              (
                BuildContext context,
                AsyncSnapshot<String> snapshot,
                bool refreshFailed,
              ) => Text(
                snapshot.hasError
                    ? 'Other section failed'
                    : (refreshFailed
                          ? 'Couldn’t refresh. Retry'
                          : 'Other section'),
              ),
        ),
      ],
    ),
  );
}
