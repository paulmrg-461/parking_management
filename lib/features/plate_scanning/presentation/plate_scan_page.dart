import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';
import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../application/plate_scanning_cubit.dart';
import '../domain/normalize_plate.dart';
import '../domain/ports/plate_image_capture.dart';

/// Captures a vehicle plate via camera OCR, with an always-reachable manual
/// entry fallback. Pops the confirmed, normalized candidate plate.
class PlateScanPage extends StatefulWidget {
  const PlateScanPage({super.key, required this.capture});

  /// Camera port (injected by the router from get_it; fakes in tests).
  final PlateImageCapture capture;

  @override
  State<PlateScanPage> createState() => _PlateScanPageState();
}

class _PlateScanPageState extends State<PlateScanPage> {
  final _plateController = TextEditingController();

  @override
  void dispose() {
    _plateController.dispose();
    super.dispose();
  }

  Future<void> _captureAndScan(BuildContext context) async {
    final cubit = context.read<PlateScanningCubit>();
    cubit.startCapture();
    final XFile? image;
    try {
      image = await widget.capture.capture();
    } catch (_) {
      cubit.captureFailed();
      return;
    }
    if (image == null) {
      cubit.enterManually();
      return;
    }
    await cubit.scan(image);
  }

  void _confirm(BuildContext context) {
    try {
      Navigator.of(context).pop(normalizePlate(_plateController.text));
    } on ValidationFailure {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.scanEmpty)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.scanTitle)),
      body: BlocConsumer<PlateScanningCubit, PlateScanningState>(
        listener: _syncControllerWithState,
        builder: (context, state) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (context.read<PlateScanningCubit>().isScanSupported)
                FilledButton.icon(
                  onPressed: () => _captureAndScan(context),
                  icon: const Icon(Icons.camera_alt),
                  label: Text(context.l10n.scanCapture),
                ),
              if (state is PlateScanningScanning)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (state is PlateScanningFailure)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    context.l10n.errorText(state.message, state.failure),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (state is PlateScanningManualEntry)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(context.l10n.scanManualHint),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _plateController,
                decoration: InputDecoration(labelText: context.l10n.plateLabel),
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () =>
                    context.read<PlateScanningCubit>().enterManually(),
                child: Text(context.l10n.scanManual),
              ),
              FilledButton(
                onPressed: () => _confirm(context),
                child: Text(context.l10n.actionConfirm),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _syncControllerWithState(
    BuildContext context,
    PlateScanningState state,
  ) {
    if (state is PlateScanningSuccess) {
      _plateController.text = state.candidatePlate;
    } else if (state is PlateScanningManualEntry) {
      _plateController.text = state.prefill;
    }
  }
}
