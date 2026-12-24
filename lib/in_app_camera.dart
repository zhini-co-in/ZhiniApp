import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;

/// Android-la app-kulla camera, iPhone-la pazhaya maadhiri
Future<XFile?> takePhoto(BuildContext context) {
  if (!Platform.isAndroid) {
    return ImagePicker().pickImage(
        source: ImageSource.camera, imageQuality: 50, maxWidth: 1000);
  }
  return Navigator.push<XFile>(
      context, MaterialPageRoute(builder: (_) => const _CameraPage()));
}

class _CameraPage extends StatefulWidget {
  const _CameraPage();

  @override
  State<_CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<_CameraPage> {
  CameraController? _controller;
  String? _error;
  bool _taking = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first);
      final controller =
          CameraController(back, ResolutionPreset.high, enableAudio: false);
      await controller.initialize();
      if (!mounted) return controller.dispose();
      setState(() => _controller = controller);
    } catch (e) {
      debugPrint('❌ camera error: $e');
      if (mounted) {
        setState(() => _error = 'Could not open the camera. Check permission.');
      }
    }
  }

  Future<void> _capture() async {
    if (_taking) return;
    _taking = true;
    try {
      final file = await _controller!.takePicture();
      if (mounted) Navigator.pop(context, file);
    } catch (e) {
      debugPrint('❌ capture error: $e');
      _taking = false;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller != null;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(
        child: ready
            ? CameraPreview(_controller!)
            : _error != null
                ? Text(_error!, style: const TextStyle(color: Colors.white))
                : const CircularProgressIndicator(),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: ready
          ? FloatingActionButton.large(
              onPressed: _capture, child: const Icon(Icons.camera_alt))
          : null,
    );
  }
}