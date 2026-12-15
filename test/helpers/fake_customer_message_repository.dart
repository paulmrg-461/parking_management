import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/customer_messages/domain/repositories/customer_message_repository.dart';

class FakeCustomerMessageRepository implements CustomerMessageRepository {
  final List<({String phone, String template, List<String> params})> sent = [];
  Failure? error;

  @override
  Future<void> enqueueWhatsapp({
    required String phone,
    required String template,
    required List<String> params,
    String language = 'es',
  }) async {
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    sent.add((phone: phone, template: template, params: params));
  }
}
