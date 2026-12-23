import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/presentation/scanner_support.dart';

/// Campo para agregar un código de barras: Enter lo agrega (así funciona un
/// lector USB, que escribe y manda Enter) y, donde hay cámara, un botón abre
/// el escáner.
class BarcodeInput extends StatefulWidget {
  const BarcodeInput({
    super.key,
    this.fieldKey,
    required this.onSubmitted,
    this.errorText,
    this.enabled = true,
    this.label = 'Agregar código de barras',
  });

  final Key? fieldKey;

  /// Recibe el código ya recortado y válido; devuelve un error para mostrar
  /// bajo el campo o `null` si se agregó (el campo se vacía).
  final FutureOr<String?> Function(String code) onSubmitted;

  /// Error externo (p. ej. `barcode_taken`).
  final String? errorText;
  final bool enabled;
  final String label;

  @override
  State<BarcodeInput> createState() => _BarcodeInputState();
}

class _BarcodeInputState extends State<BarcodeInput> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(String text) async {
    final code = text.trim();
    if (code.isEmpty) return;
    if (!barcodePattern.hasMatch(code)) {
      setState(() => _error = barcodeRuleMessage);
      return;
    }
    setState(() => _busy = true);
    final error = await widget.onSubmitted(code);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) _controller.clear();
    });
    _focus.requestFocus();
  }

  Future<void> _scan() async {
    final code = await context.push<String>('/scan');
    if (!mounted) return;
    if (code == null) {
      // "Escribir el código": el foco queda en el campo.
      _focus.requestFocus();
      return;
    }
    _controller.text = code;
    await _submit(code);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: widget.fieldKey,
      controller: _controller,
      focusNode: _focus,
      enabled: widget.enabled && !_busy,
      autocorrect: false,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: 'Escribe o escanea y pulsa Enter',
        errorText: _error ?? widget.errorText,
        prefixIcon: const Icon(Icons.qr_code_2),
        suffixIcon: cameraScanSupported()
            ? IconButton(
                tooltip: 'Escanear con la cámara',
                icon: const Icon(Icons.photo_camera_outlined),
                onPressed: widget.enabled ? _scan : null,
              )
            : null,
      ),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: _submit,
    );
  }
}
