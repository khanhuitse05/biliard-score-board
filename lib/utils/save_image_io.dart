import 'dart:typed_data';

import 'package:gal/gal.dart';

/// Saves [png] to the photo gallery and returns a message for the user.
Future<String> saveImage(Uint8List png, {required String name}) async {
  try {
    await Gal.putImageBytes(png, name: name);
    return 'Saved to your gallery';
  } on GalException catch (e) {
    return switch (e.type) {
      GalExceptionType.permissionDenied =>
        'Allow photo access in Settings to save images',
      GalExceptionType.notEnoughSpace => 'Not enough space to save the image',
      _ => 'Could not save the image',
    };
  }
}
