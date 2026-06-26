import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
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

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBHWTVREOmYx413lZf7k76vI-yZWYTXnAk',
    appId: '1:777116520273:web:placeholder',
    messagingSenderId: '777116520273',
    projectId: 'triptracker-19e2e',
    authDomain: 'triptracker-19e2e.firebaseapp.com',
    storageBucket: 'triptracker-19e2e.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBHWTVREOmYx413lZf7k76vI-yZWYTXnAk',
    appId: '1:777116520273:android:26d7542048eba1c099cd70',
    messagingSenderId: '777116520273',
    projectId: 'triptracker-19e2e',
    storageBucket: 'triptracker-19e2e.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBHWTVREOmYx413lZf7k76vI-yZWYTXnAk',
    appId: '1:777116520273:ios:placeholder',
    messagingSenderId: '777116520273',
    projectId: 'triptracker-19e2e',
    storageBucket: 'triptracker-19e2e.firebasestorage.app',
    iosBundleId: 'com.example.myApp',
  );
}
