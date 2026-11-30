part of 'trip_components.dart';

/// Google Maps in dark mode, in the app's dark greys. Shop and landmark
/// icons are hidden so the route and pins stand out. Light mode keeps
/// Google's own style.
const _darkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1d1f24"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#9aa0a8"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#17181c"}]},
  {"featureType": "administrative", "elementType": "geometry.stroke",
    "stylers": [{"color": "#3a3d45"}]},
  {"featureType": "administrative.locality", "elementType": "labels.text.fill",
    "stylers": [{"color": "#d5d7db"}]},
  {"featureType": "poi", "elementType": "labels",
    "stylers": [{"visibility": "off"}]},
  {"featureType": "poi.park", "elementType": "geometry",
    "stylers": [{"color": "#1b2a22"}]},
  {"featureType": "road", "elementType": "geometry",
    "stylers": [{"color": "#33363e"}]},
  {"featureType": "road", "elementType": "geometry.stroke",
    "stylers": [{"color": "#17181c"}]},
  {"featureType": "road.highway", "elementType": "geometry",
    "stylers": [{"color": "#474c58"}]},
  {"featureType": "road.highway", "elementType": "labels.text.fill",
    "stylers": [{"color": "#c3c6cc"}]},
  {"featureType": "transit", "elementType": "geometry",
    "stylers": [{"color": "#2a2c33"}]},
  {"featureType": "transit", "elementType": "labels.icon",
    "stylers": [{"visibility": "off"}]},
  {"featureType": "water", "elementType": "geometry",
    "stylers": [{"color": "#0e1a2b"}]},
  {"featureType": "water", "elementType": "labels.text.fill",
    "stylers": [{"color": "#5f7a99"}]}
]
''';
