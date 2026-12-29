import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/presentation/scanner_support.dart';
import 'package:cobros_front/features/pos/data/pos_api.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/pos_providers.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// `<SKU> no tiene precio; no se puede vender` (R2).
String withoutPriceMessage(String sku) =>
    '$sku no tiene precio; no se puede vender';

/// Búsqueda del POS (design §16.6): escribir busca por texto (debounce de
/// 250 ms); Enter con un código (`posLookupCode`) lo busca exacto y lo
/// agrega, y si no existe busca por texto sin error. La cámara (donde hay)
/// lee un código. Solo la primera página: con más de 20 resultados pide
/// escribir más letras.
class ProductSearchPanel extends ConsumerStatefulWidget {
  const ProductSearchPanel({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  ConsumerState<ProductSearchPanel> createState() => _ProductSearchPanelState();
}

class _ProductSearchPanelState extends ConsumerState<ProductSearchPanel> {
  static const Duration _debounce = Duration(milliseconds: 250);

  final _text = TextEditingController();
  Timer? _timer;
  String _query = '';
  String? _message;

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  static String _clean(String text) {
    var value = text.trim();
    if (value.length > posSearchMaxLength) {
      value = value.substring(0, posSearchMaxLength).trim();
    }
    return value;
  }

  void _onChanged(String text) {
    _timer?.cancel();
    _timer = Timer(_debounce, () {
      if (!mounted) return;
      setState(() {
        _query = _clean(text);
        _message = null;
      });
    });
  }

  void _focus() => widget.focusNode.requestFocus();

  /// Agrega [variant] o explica por qué no.
  void _add(PosVariant variant) {
    if (!variant.sellable) {
      setState(() => _message = withoutPriceMessage(variant.sku));
      _focus();
      return;
    }
    if (ref.read(cartControllerProvider.notifier).add(variant)) {
      _timer?.cancel();
      _text.clear();
      setState(() {
        _query = '';
        _message = null;
      });
    }
    _focus();
  }

  void _failed(Object error) {
    final failure = SalesFailure.from(error);
    if (posSessionLostCodes.contains(failure.code)) {
      ref.invalidate(currentCashSessionProvider);
    }
    setState(() => _message = failure.message);
    _focus();
  }

  Future<PosVariant?> _byCode(String code, {required bool fromCamera}) async {
    try {
      return await ref.read(posApiProvider).byCode(code);
    } catch (e) {
      final failure = SalesFailure.from(e);
      if (failure.statusCode == 404) {
        if (fromCamera && mounted) {
          setState(() => _message = 'No se encontró el código «$code»');
          _focus();
        }
        return null;
      }
      if (mounted) _failed(e);
      rethrow;
    }
  }

  Future<void> _submit(String text) async {
    _timer?.cancel();
    final code = _clean(text);
    if (code.isEmpty) return _focus();
    if (posLookupCode.hasMatch(code)) {
      try {
        final variant = await _byCode(code, fromCamera: false);
        if (!mounted) return;
        if (variant != null) return _add(variant);
      } catch (_) {
        return;
      }
    }
    // Texto libre o código sin coincidencia exacta: búsqueda por texto.
    setState(() {
      _query = code;
      _message = null;
    });
    _focus();
  }

  Future<void> _scan() async {
    final code = await context.push<String>('/scan');
    if (code == null || !mounted) return;
    try {
      final variant = await _byCode(code, fromCamera: true);
      if (variant != null && mounted) _add(variant);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final message = _message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('pos-search'),
                  controller: _text,
                  focusNode: widget.focusNode,
                  autofocus: true,
                  maxLength: posSearchMaxLength,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    labelText: 'Buscar o escanear',
                    hintText: 'Nombre, SKU o código de barras (F2)',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                  onChanged: _onChanged,
                  onSubmitted: _submit,
                ),
              ),
              if (cameraScanSupported()) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  key: const Key('pos-scan'),
                  tooltip: 'Escanear código',
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: _scan,
                ),
              ],
            ],
          ),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              message,
              key: const Key('pos-search-message'),
              style: TextStyle(color: colors.error),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(child: _results()),
      ],
    );
  }

  Widget _results() {
    final query = _query;
    if (query.isEmpty) return const SizedBox.shrink();
    // R3: un 409 de sesión en la búsqueda refresca la sesión.
    ref.listen(posSearchProvider(query), (_, next) {
      if (next case AsyncError(:final error)) {
        final failure = SalesFailure.from(error);
        if (posSessionLostCodes.contains(failure.code)) {
          ref.invalidate(currentCashSessionProvider);
        }
      }
    });
    final search = ref.watch(posSearchProvider(query));
    return switch (search) {
      AsyncData(:final value) when value.items.isEmpty => Center(
        child: Text(
          'Sin resultados para «$query»',
          key: const Key('pos-no-results'),
        ),
      ),
      AsyncData(:final value) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (value.total > value.items.length)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                'Hay más resultados; escribe más letras',
                key: Key('pos-more-results'),
              ),
            ),
          Expanded(
            child: ListView(
              children: [
                for (final v in value.items)
                  ListTile(
                    key: Key('pos-result-${v.variantId}'),
                    enabled: v.sellable,
                    title: Text(
                      v.variantName == 'Única'
                          ? v.productName
                          : '${v.productName} · ${v.variantName}',
                    ),
                    subtitle: Text(
                      '${v.sku} · Existencia ${v.unit.format(v.onHand)}',
                    ),
                    trailing: Text(
                      v.price == null ? 'Sin precio' : formatMxn(v.price!),
                    ),
                    onTap: v.sellable ? () => _add(v) : null,
                  ),
              ],
            ),
          ),
        ],
      ),
      AsyncError(:final error) => Center(
        child: Text(
          SalesFailure.from(error).message,
          textAlign: TextAlign.center,
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}
