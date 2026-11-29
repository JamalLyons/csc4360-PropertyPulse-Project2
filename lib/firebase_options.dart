// File generated for PropertyPulse (property-pulse-csc4360).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web - '
        'you can reconfigure this by running the FlutterFire CLI again.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCumSI24w-SJg7QnT0X9EKOCnFNW_7qY9w',
    appId: '1:1099299338620:android:62f0ca810af5d5068eccf9',
    messagingSenderId: '1099299338620',
    projectId: 'property-pulse-csc4360',
    storageBucket: 'property-pulse-csc4360.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBfHQ009SMW0YQLX9Lp64YZUoHgiM4Nohw',
    appId: '1:1099299338620:ios:acf2d28eee90463d8eccf9',
    messagingSenderId: '1099299338620',
    projectId: 'property-pulse-csc4360',
    storageBucket: 'property-pulse-csc4360.firebasestorage.app',
    iosClientId: '1099299338620-r2qgn2chqok9p7hncvm2abqpm2nbfsha.apps.googleusercontent.com',
    iosBundleId: 'com.example.propertyPulse',
  );
}
