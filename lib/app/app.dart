import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/app/theme/app_theme.dart';

class CobrosApp extends ConsumerWidget {
  const CobrosApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Cobros',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      // Textos del framework (selector de fechas, tooltips) en español.
      locale: const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
