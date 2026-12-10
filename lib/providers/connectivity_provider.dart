import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final connectivityProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  final initial = await connectivity.checkConnectivity();
  yield _online(initial);
  await for (final results in connectivity.onConnectivityChanged) {
    yield _online(results);
  }
});

bool _online(List<ConnectivityResult> results) {
  return results.any((result) => result != ConnectivityResult.none);
}
