/// Access token de la sesión actual. Vive solo en memoria, en todas las
/// plataformas: nunca se guarda en disco.
class AccessTokenHolder {
  String? token;

  void clear() => token = null;
}
