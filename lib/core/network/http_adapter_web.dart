import 'package:dio/browser.dart';
import 'package:dio/dio.dart';

/// Web: `withCredentials` hace que el navegador mande la cookie del refresh
/// (solo a `/api/v1/auth`, por su `Path`) y guarde la que devuelve la API.
void configureHttpAdapter(Dio dio) {
  dio.httpClientAdapter = BrowserHttpClientAdapter(withCredentials: true);
}
