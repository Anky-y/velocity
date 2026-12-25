enum OperationFailureCategory {
  source('SOURCE FILE'),
  requirements('MISSING REQUIREMENTS'),
  compatibility('COMPATIBILITY'),
  output('OUTPUT'),
  processing('PROCESSING');

  final String label;

  const OperationFailureCategory(this.label);
}

class OperationFailure {
  final OperationFailureCategory category;

  // Machine-readable identifier.
  final String code;

  // Short, user-facing explanation.
  final String message;

  // Technical details for debugging.
  final String? technicalDetails;

  const OperationFailure({
    required this.category,
    required this.code,
    required this.message,
    this.technicalDetails,
  });

  // Fallback for errors we haven't explicitly classified.
  factory OperationFailure.fromException(Object error) {
    if (error is OperationFailureException) {
      return error.failure;
    }

    return OperationFailure(
      category: OperationFailureCategory.processing,
      code: 'processing_failed',
      message: "Couldn't process this file",
      technicalDetails: error.toString(),
    );
  }
}

class OperationFailureException implements Exception {
  final OperationFailure failure;

  const OperationFailureException(this.failure);

  @override
  String toString() => failure.message;
}
