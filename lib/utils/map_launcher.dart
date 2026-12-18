import 'package:url_launcher/url_launcher.dart';

Future<bool> openDirections({required String destination}) {
  final uri = Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': destination,
    'travelmode': 'driving',
    'dir_action': 'navigate',
  });
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}