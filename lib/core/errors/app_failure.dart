import 'package:equatable/equatable.dart';
import '../exceptions/app_exception.dart';

/// Structured error representation for ViewModels and UI.
class AppFailure extends Equatable {
  const AppFailure({
    required this.code,
    required this.message,
  });

  final String code;
  final String message;

  factory AppFailure.fromObject(Object error) {
    if (error is AppException) {
      return AppFailure(code: error.code, message: error.message);
    }
    return AppFailure(
      code: 'unexpected-error',
      message: error.toString().replaceFirst('Exception: ', ''),
    );
  }

  @override
  List<Object?> get props => [code, message];
}
