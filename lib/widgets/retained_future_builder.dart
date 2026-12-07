import 'package:flutter/widgets.dart';

/// A FutureBuilder that keeps the last successful value available while a
/// replacement request is loading or has failed.
class RetainedFutureBuilder<T> extends StatefulWidget {
  const RetainedFutureBuilder({
    super.key,
    required this.future,
    required this.builder,
  });

  final Future<T>? future;
  final Widget Function(
    BuildContext context,
    AsyncSnapshot<T> snapshot,
    bool refreshFailed,
  )
  builder;

  @override
  State<RetainedFutureBuilder<T>> createState() =>
      _RetainedFutureBuilderState<T>();
}

class _RetainedFutureBuilderState<T> extends State<RetainedFutureBuilder<T>> {
  T? _lastData;
  bool _hasLastData = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: widget.future,
      builder: (BuildContext context, AsyncSnapshot<T> snapshot) {
        if (snapshot.hasData) {
          _lastData = snapshot.data;
          _hasLastData = true;
        }
        if (snapshot.hasError && _hasLastData) {
          return widget.builder(
            context,
            AsyncSnapshot<T>.withData(ConnectionState.done, _lastData as T),
            true,
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            _hasLastData) {
          return widget.builder(
            context,
            AsyncSnapshot<T>.withData(ConnectionState.waiting, _lastData as T),
            false,
          );
        }
        return widget.builder(context, snapshot, false);
      },
    );
  }
}
