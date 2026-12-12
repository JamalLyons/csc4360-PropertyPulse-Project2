import 'package:firebase_storage/firebase_storage.dart';

import '../models/listing.dart';

/// Uploads listing photos to Cloud Storage.
abstract class ListingImageUploader {
  Future<UploadedListingImage> upload({
    required String sellerId,
    required String listingId,
    required ListingImageDraft image,
    required bool forceFailure,
    required void Function(double progress) onProgress,
  });
}

class FirebaseListingImageUploader implements ListingImageUploader {
  FirebaseListingImageUploader([FirebaseStorage? storage])
      : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  @override
  Future<UploadedListingImage> upload({
    required String sellerId,
    required String listingId,
    required ListingImageDraft image,
    required bool forceFailure,
    required void Function(double progress) onProgress,
  }) async {
    if (forceFailure) onProgress(0.4);
    ListingImageGuard.check(
      byteLength: image.bytes.length,
      contentType: image.contentType,
      forceFailure: forceFailure,
    );

    final extension = image.contentType == 'image/png' ? 'png' : 'jpg';
    final name = DateTime.now().microsecondsSinceEpoch;
    final path = 'listings/$sellerId/$listingId/$name.$extension';
    final ref = _storage.ref(path);
    final task = ref.putData(
      image.bytes,
      SettableMetadata(contentType: image.contentType),
    );
    final subscription = task.snapshotEvents.listen((snapshot) {
      final total = snapshot.totalBytes;
      if (total > 0) onProgress(snapshot.bytesTransferred / total);
    });
    try {
      await task;
    } on FirebaseException catch (error) {
      throw ListingImageException(error.message ?? 'Image upload failed.');
    } finally {
      await subscription.cancel();
    }
    final url = await ref.getDownloadURL();
    onProgress(1);
    return UploadedListingImage(url: url, path: path);
  }
}
