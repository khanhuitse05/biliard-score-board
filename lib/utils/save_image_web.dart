import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Downloads [png], since a web page cannot write to the photo gallery.
/// Returns a message for the user.
Future<String> saveImage(Uint8List png, {required String name}) async {
  final blob = web.Blob(
    [png.toJS].toJS,
    web.BlobPropertyBag(type: 'image/png'),
  );
  final url = web.URL.createObjectURL(blob);
  web.HTMLAnchorElement()
    ..href = url
    ..download = '$name.png'
    ..click();
  // The browser still reads the URL right after the click.
  Future<void>.delayed(
    const Duration(minutes: 1),
    () => web.URL.revokeObjectURL(url),
  );
  return 'Image downloaded';
}
