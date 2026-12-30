class OperationCancelledException implements Exception {
  const OperationCancelledException();

  @override
  String toString() => 'Operation cancelled by the user.';
}

class OperationCancellationToken {
  bool _isCancelled = false;

  final List<void Function()> _handlers = [];

  bool get isCancelled => _isCancelled;

  void throwIfCancelled() {
    if (_isCancelled) {
      throw const OperationCancelledException();
    }
  }

  void registerCancelHandler(void Function() handler) {
    if (_isCancelled) {
      handler();
      return;
    }

    _handlers.add(handler);
  }

  void unregisterCancelHandler(void Function() handler) {
    _handlers.remove(handler);
  }

  void cancel() {
    if (_isCancelled) return;

    _isCancelled = true;

    final handlers = List<void Function()>.from(_handlers);
    _handlers.clear();

    for (final handler in handlers) {
      try {
        handler();
      } catch (_) {
        // Cancellation must continue even if a handler fails.
      }
    }
  }
}
