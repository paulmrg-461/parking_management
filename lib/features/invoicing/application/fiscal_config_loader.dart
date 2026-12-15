import '../../../core/error/failure.dart';
import '../domain/entities/fiscal_settings.dart';
import '../domain/repositories/invoicing_repository.dart';

/// Loads the lot's fiscal configuration for the check-out receipt. Best
/// effort: an error or a disabled mode simply issues nothing.
class FiscalConfigLoader {
  FiscalConfigLoader(this._repository);

  final InvoicingRepository _repository;

  Future<FiscalConfig?> load() async {
    try {
      final config = await _repository.config();
      return config.enabled ? config : null;
    } on Failure {
      return null;
    }
  }
}
