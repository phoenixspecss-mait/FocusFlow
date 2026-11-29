import 'package:firebase_auth/firebase_auth.dart';

Uri webApiUri(String resource, Map<String, String> query) =>
    Uri.base.resolveUri(Uri(path: '/api/$resource', queryParameters: query));

Future<String?> webApiToken() =>
    FirebaseAuth.instance.currentUser?.getIdToken().timeout(
      const Duration(seconds: 10),
    ) ??
    Future.value(null);
