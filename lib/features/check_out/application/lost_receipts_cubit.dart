import '../../../core/state/resilient_cubit.dart';
import 'check_out_flow_cubit.dart';

/// Receipts of closed stays that never reached this device, for the notice of
/// the check-out page.
class LostReceiptsCubit extends ResilientCubit<List<LostReceipt>> {
  LostReceiptsCubit(this._flow) : super(const []);

  final CheckOutFlowCubit _flow;

  /// Only the latest answer counts.
  int _token = 0;

  /// Asks again. While a charge runs its answer is still on its way.
  Future<void> load() async {
    if (_flow.state.isBusy) {
      return;
    }
    final token = ++_token;
    final lost = await _flow.lostReceipts();
    if (token == _token) {
      emit(lost);
    }
  }
}
