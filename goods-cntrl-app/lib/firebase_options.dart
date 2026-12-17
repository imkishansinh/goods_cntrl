// File generated for Firebase project `goodscntrl-app`.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBGxJbLjLA2g_shHKNb6cyhb7Fp62lidR4',
    appId: '1:408108103440:android:e88f96b3bcf6a1cecc5795',
    messagingSenderId: '408108103440',
    projectId: 'goodscntrl-app',
    storageBucket: 'goodscntrl-app.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDfQAejb9yljROa25vgqjPvG7juk5qsYJ8',
    appId: '1:408108103440:ios:605a3825811b431bcc5795',
    messagingSenderId: '408108103440',
    projectId: 'goodscntrl-app',
    storageBucket: 'goodscntrl-app.firebasestorage.app',
    iosBundleId: 'com.goodscntrl.goodsCntrl',
  );
}
