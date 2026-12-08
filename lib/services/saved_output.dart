import 'package:cross_file/cross_file.dart';

class SavedOutput {
  const SavedOutput({
    required this.file,
    required this.sizeInBytes,
    required this.modifiedAt,
  });

  final XFile file;
  final int sizeInBytes;
  final DateTime modifiedAt;
}
