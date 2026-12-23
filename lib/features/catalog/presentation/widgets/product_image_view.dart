import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';

/// Imagen de un producto. El contenido exige el token, así que se descarga
/// con Dio y se muestra con [Image.memory].
class ProductImageView extends ConsumerWidget {
  const ProductImageView({
    super.key,
    required this.productId,
    required this.imageId,
    this.size = 96,
  });

  final String productId;
  final String imageId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(
      productImageBytesProvider((productId: productId, imageId: imageId)),
    );
    final colors = Theme.of(context).colorScheme;
    Widget placeholder(IconData icon) => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(child: Icon(icon, color: colors.outline)),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: bytes.when(
          data: (data) => data.isEmpty
              ? placeholder(Icons.image_not_supported_outlined)
              : Image.memory(
                  data,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      placeholder(Icons.broken_image_outlined),
                ),
          loading: () => const Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => placeholder(Icons.broken_image_outlined),
        ),
      ),
    );
  }
}
