import 'package:material_ui/material_ui.dart';

/// Se muestra al arrancar, mientras se recupera la sesión guardada.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Cargando…'),
          ],
        ),
      ),
    );
  }
}
