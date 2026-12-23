import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/product_detail_page.dart';
import 'package:cobros_front/features/catalog/presentation/scanner_support.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/product_image_view.dart';

/// Mensaje cuando el código escaneado no corresponde a un producto activo.
const String barcodeNotFoundMessage =
    'No hay un producto activo con ese código';

/// Lista de productos (`/products`) con búsqueda (Enter recarga: sirve para
/// lectores USB), cámara donde hay soporte, filtros y "Cargar más".
class ProductsListPage extends ConsumerStatefulWidget {
  const ProductsListPage({super.key});

  @override
  ConsumerState<ProductsListPage> createState() => _ProductsListPageState();
}

class _ProductsListPageState extends ConsumerState<ProductsListPage> {
  static const int _pageSize = 20;

  final _search = TextEditingController();
  final List<ProductSummary> _items = [];
  CatalogStatus _status = CatalogStatus.active;
  String? _categoryId;
  String? _brandId;
  int _page = 0;
  int _total = 0;
  bool _loading = false;
  String? _error;

  /// Sube en cada [_reload]: la respuesta de una consulta anterior (filtro o
  /// búsqueda que ya cambió) se descarta.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _generation++;
    _items.clear();
    _page = 0;
    _total = 0;
    // La carga en curso (si la hay) queda obsoleta: se manda la nueva.
    _loading = false;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    final search = _search.text.trim();
    try {
      final result = await ref
          .read(catalogApiProvider)
          .list(
            search: search.length > searchMax
                ? search.substring(0, searchMax)
                : search,
            categoryId: _categoryId,
            brandId: _brandId,
            status: _status,
            page: _page + 1,
            pageSize: _pageSize,
          );
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      final message = AuthFailure.from(e).message;
      setState(() {
        _loading = false;
        _error = message;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Al volver del detalle, la lista se recarga.
  Future<void> _open(String id) async {
    await context.push<Object?>('/products/$id');
    if (mounted) await _reload();
  }

  /// El alta vuelve con el id del producto nuevo: se recarga la lista y se
  /// abre su detalle (donde se suben las imágenes).
  Future<void> _create() async {
    final id = await context.push<String>('/products/new');
    if (!mounted) return;
    await _reload();
    if (id != null && mounted) await _open(id);
  }

  Future<void> _scan() async {
    final code = await context.push<String>('/scan');
    if (code == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final found = await ref.read(catalogApiProvider).lookupBarcode(code);
      if (mounted) await _open(found.productId);
    } catch (e) {
      final failure = AuthFailure.from(e);
      if (!mounted) return;
      if (failure.code == 'barcode_not_found') {
        messenger.showSnackBar(
          const SnackBar(content: Text(barcodeNotFoundMessage)),
        );
        _search.text = code;
      } else {
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canCreate = user?.can('products.create') ?? false;
    final categories = ref.watch(activeCategoriesProvider).value ?? const [];
    final brands = ref.watch(activeBrandsProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Productos')),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              key: const Key('products-new'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo producto'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('products-search'),
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Buscar',
                      hintText: 'Nombre, SKU o código de barras',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Buscar',
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: _reload,
                      ),
                    ),
                    onSubmitted: (_) => _reload(),
                  ),
                ),
                if (cameraScanSupported()) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    key: const Key('products-scan'),
                    tooltip: 'Escanear código',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _scan,
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String?>(
                  key: const Key('products-category'),
                  value: categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  hint: const Text('Todas las categorías'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todas las categorías'),
                    ),
                    for (final c in categories)
                      DropdownMenuItem(value: c.id, child: Text(c.path)),
                  ],
                  onChanged: (value) {
                    setState(() => _categoryId = value);
                    _reload();
                  },
                ),
                DropdownButton<String?>(
                  key: const Key('products-brand'),
                  value: brands.any((b) => b.id == _brandId) ? _brandId : null,
                  hint: const Text('Todas las marcas'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todas las marcas'),
                    ),
                    for (final b in brands)
                      DropdownMenuItem(value: b.id, child: Text(b.name)),
                  ],
                  onChanged: (value) {
                    setState(() => _brandId = value);
                    _reload();
                  },
                ),
                SegmentedButton<CatalogStatus>(
                  key: const Key('products-status'),
                  segments: const [
                    ButtonSegment(
                      value: CatalogStatus.active,
                      label: Text('Activos'),
                    ),
                    ButtonSegment(
                      value: CatalogStatus.inactive,
                      label: Text('Inactivos'),
                    ),
                    ButtonSegment(
                      value: CatalogStatus.all,
                      label: Text('Todos'),
                    ),
                  ],
                  selected: {_status},
                  onSelectionChanged: (selection) {
                    setState(() => _status = selection.first);
                    _reload();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_items.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _reload,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        );
      }
      return const Center(child: Text('No hay productos'));
    }
    final hasMore = _items.length < _total;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: _items.length + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : OutlinedButton(
                      key: const Key('products-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final item = _items[index];
        final imageId = item.primaryImageId;
        return ListTile(
          key: Key('product-row-${item.id}'),
          leading: imageId == null
              ? const SizedBox.square(
                  dimension: 48,
                  child: Icon(Icons.inventory_2_outlined),
                )
              : ProductImageView(
                  productId: item.id,
                  imageId: imageId,
                  size: 48,
                ),
          title: Text(item.name),
          subtitle: Text(
            [item.primarySku ?? 'Sin SKU', priceLabel(item)].join(' · '),
          ),
          trailing: ProductStatusChip(isActive: item.isActive),
          onTap: () => _open(item.id),
        );
      },
    );
  }
}

/// Precio de la fila: único, rango o "Sin precio".
String priceLabel(ProductSummary item) {
  final min = item.priceMin;
  final max = item.priceMax;
  if (min == null) return 'Sin precio';
  if (max == null || max == min) return formatMxn(min);
  return '${formatMxn(min)} – ${formatMxn(max)}';
}
