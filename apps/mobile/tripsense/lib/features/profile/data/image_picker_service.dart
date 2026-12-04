import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// An image chosen by the user, read into memory for upload.
class PickedImage {
  const PickedImage(this.bytes, this.filename);

  final Uint8List bytes;
  final String filename;
}

/// Gallery access behind an interface so screens stay testable.
abstract interface class ImagePickerService {
  /// Returns null when the user cancels (or the picker fails).
  Future<PickedImage?> pickFromGallery();
}

class DeviceImagePickerService implements ImagePickerService {
  DeviceImagePickerService([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedImage?> pickFromGallery() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        imageQuality: 85,
      );
      if (file == null) return null;
      return PickedImage(await file.readAsBytes(), file.name);
    } on Object {
      return null;
    }
  }
}

final imagePickerServiceProvider = Provider<ImagePickerService>(
  (ref) => DeviceImagePickerService(),
);
