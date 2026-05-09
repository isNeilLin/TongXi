import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    required this.currentUrl,
    required this.pickedFile,
    required this.onPicked,
    super.key,
  });

  final String? currentUrl;
  final File? pickedFile;
  final ValueChanged<File> onPicked;

  Future<void> _pick(BuildContext context) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (x != null) onPicked(File(x.path));
  }

  @override
  Widget build(BuildContext context) {
    ImageProvider? img;
    if (pickedFile != null) {
      img = FileImage(pickedFile!);
    } else if (currentUrl != null) {
      img = NetworkImage(currentUrl!);
    }
    return GestureDetector(
      onTap: () => _pick(context),
      child: Stack(
        alignment: Alignment.bottomRight,
        children: [
          CircleAvatar(
            radius: 48,
            backgroundImage: img,
            child: img == null ? const Icon(Icons.person, size: 48) : null,
          ),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
