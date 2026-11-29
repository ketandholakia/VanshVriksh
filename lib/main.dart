import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/vanshvriksh_app.dart';

void main() {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();

      // Uncaught asynchronous errors from anywhere in the app — outside
      // provider bodies, which Riverpod already contains — reach the platform
      // dispatcher. By default they terminate the process; returning true
      // marks them handled so a single background failure cannot take the
      // user's family tree app down. VanshVriksh has no crash reporting by
      // design, so the error is only reported to the local console.
      PlatformDispatcher.instance.onError = (error, stackTrace) {
        FlutterError.presentError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'vanshvriksh',
          ),
        );
        return true;
      };

      runApp(const ProviderScope(child: VanshVrikshApp()));
    },
    (error, stackTrace) {
      // Last resort for errors that escape the dispatcher too (for example
      // anything thrown synchronously while the app is starting up).
      FlutterError.presentError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'vanshvriksh',
        ),
      );
    },
  );
}
