import 'package:flutter/services.dart' show rootBundle;
import 'package:injectable/injectable.dart';

/// Seam over rootBundle so anything reading bundled assets (seed loader)
/// is unit-testable without a Flutter binding.
abstract class AssetReader {
  Future<String> readString(String path);
}

@LazySingleton(as: AssetReader)
class RootBundleAssetReader implements AssetReader {
  @override
  Future<String> readString(String path) => rootBundle.loadString(path);
}
