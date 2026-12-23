import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/product_image_view.dart';

/// Galería del producto: miniaturas con la principal marcada y, con
/// `products.update`, subir (galería o cámara), quitar, marcar principal y
/// mover. Llama a [onChanged] después de cada cambio.
class ProductImagesSection extends ConsumerStatefulWidget {
  const ProductImagesSection({
    super.key,
    required this.product,
    required this.canEdit,
    required this.onChanged,
  });

  final ProductDetail product;
  final bool canEdit;
  final VoidCallback onChanged;

  @override
  ConsumerState<ProductImagesSection> createState() =>
      _ProductImagesSectionState();
}

class _ProductImagesSectionState extends ConsumerState<ProductImagesSection> {
  final _picker = ImagePicker();
  late final bool _cameraAvailable = _supportsCamera();
  bool _busy = false;

  bool _supportsCamera() {
    try {
      return _picker.supportsImageSource(ImageSource.camera);
    } catch (_) {
      return false;
    }
  }

  String get _productId => widget.product.id;

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      widget.onChanged();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload(ImageSource source) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el selector de fotos')),
      );
      return;
    }
    if (file == null || !mounted) return;
    final picked = file;
    await _run(() async {
      final bytes = await picked.readAsBytes();
      await ref
          .read(catalogApiProvider)
          .uploadImage(
            _productId,
            bytes,
            filename: 'imagen.${_extension(picked)}',
          );
    }, 'Imagen subida');
  }

  /// Extensión para el nombre que se manda (el servidor lo ignora).
  static String _extension(XFile file) {
    final mime = file.mimeType ?? '';
    if (mime.endsWith('png')) return 'png';
    if (mime.endsWith('webp')) return 'webp';
    final name = file.name.toLowerCase();
    if (name.endsWith('.png')) return 'png';
    if (name.endsWith('.webp')) return 'webp';
    return 'jpg';
  }

  Future<void> _move(int index, int delta) {
    final ids = [for (final i in widget.product.images) i.id];
    final id = ids.removeAt(index);
    ids.insert(index + delta, id);
    return _run(
      () => ref.read(catalogApiProvider).reorderImages(_productId, ids),
      'Orden actualizado',
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.product.images;
    final api = ref.read(catalogApiProvider);
    final canAdd = widget.canEdit && !_busy && images.length < maxImages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Imágenes', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (images.isEmpty)
          const Text('Sin imágenes')
        else
          SizedBox(
            height: widget.canEdit ? 160 : 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final image = images[index];
                return Column(
                  children: [
                    Badge(
                      isLabelVisible: image.isPrimary,
                      label: const Text('Principal'),
                      child: ProductImageView(
                        productId: _productId,
                        imageId: image.id,
                      ),
                    ),
                    if (widget.canEdit)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Mover a la izquierda',
                            icon: const Icon(Icons.chevron_left),
                            onPressed: _busy || index == 0
                                ? null
                                : () => _move(index, -1),
                          ),
                          IconButton(
                            tooltip: 'Marcar como principal',
                            icon: Icon(
                              image.isPrimary ? Icons.star : Icons.star_border,
                            ),
                            onPressed: _busy || image.isPrimary
                                ? null
                                : () => _run(
                                    () => api.setPrimaryImage(
                                      _productId,
                                      image.id,
                                    ),
                                    'Imagen principal actualizada',
                                  ),
                          ),
                          IconButton(
                            tooltip: 'Quitar imagen',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _busy
                                ? null
                                : () => _run(
                                    () => api.removeImage(_productId, image.id),
                                    'Imagen quitada',
                                  ),
                          ),
                          IconButton(
                            tooltip: 'Mover a la derecha',
                            icon: const Icon(Icons.chevron_right),
                            onPressed: _busy || index == images.length - 1
                                ? null
                                : () => _move(index, 1),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        if (widget.canEdit) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('product-upload-image'),
                onPressed: canAdd ? () => _upload(ImageSource.gallery) : null,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Subir imagen'),
              ),
              if (_cameraAvailable)
                OutlinedButton.icon(
                  onPressed: canAdd ? () => _upload(ImageSource.camera) : null,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Tomar foto'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'JPEG, PNG o WebP de hasta ${AppConfig.imageMaxMb} MB; hasta '
            '$maxImages imágenes.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
