import '../constants/api_endpoints.dart';

class ImageUrlUtils {
  ImageUrlUtils._();

  static const String baseUrl = ApiEndpoints.imageBaseUrl;

  static String resolve(dynamic value) {
    final path = _imagePath(value);
    if (path.isEmpty || path == 'null') return '';
    final uri = Uri.tryParse(path);
    if (uri != null && uri.hasScheme) return path;
    final relativePath = path.replaceFirst(RegExp(r'^/+'), '');
    return Uri.parse(baseUrl).resolve(relativePath).toString();
  }

  static String _imagePath(dynamic value) {
    if (value == null) return '';
    if (value is Map) {
      const keys = <String>[
        'key',
        'fileKey',
        'imageKey',
        'profileImageKey',
        'url',
        'fileUrl',
        'imageUrl',
        'path',
        'location',
      ];
      for (final key in keys) {
        final nested = value[key];
        final path = _imagePath(nested);
        if (path.isNotEmpty) return path;
      }
      return '';
    }
    if (value is List) {
      for (final item in value) {
        final path = _imagePath(item);
        if (path.isNotEmpty) return path;
      }
      return '';
    }
    return value.toString().trim();
  }
}
