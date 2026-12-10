const String kApiBaseUrl = String.fromEnvironment(
  'EMOSENSE_API_URL',
  defaultValue: 'http://192.168.1.12:8000',
);

Uri apiUri(String path) {
  final base = kApiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
  return Uri.parse('$base/$path');
}
