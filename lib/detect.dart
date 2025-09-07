import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class PestresysHomePage extends StatefulWidget {
  const PestresysHomePage({super.key});

  @override
  State<PestresysHomePage> createState() => _PestresysHomePageState();
}

class _PestresysHomePageState extends State<PestresysHomePage> {
  File? _selectedImage;
  bool _isLoading = false;

  late Interpreter _interpreter;
  List<String> _labels = [];

  String _detectedLabel = "";
  double _confidence = 0.0;

  @override
  void initState() {
    super.initState();
    _loadModelAndLabels();
  }

  @override
  void dispose() {
    _interpreter.close();
    super.dispose();
  }

  Future<void> _loadModelAndLabels() async {
    try {
      _interpreter = await Interpreter.fromAsset("model.tflite");
      debugPrint("✅ Model loaded");

      final raw =
          await DefaultAssetBundle.of(context).loadString("assets/labels.txt");
      setState(() {
        _labels =
            raw.split("\n").where((e) => e.trim().isNotEmpty).toList();
      });
      debugPrint("✅ Labels loaded: $_labels");
    } catch (e) {
      debugPrint("❌ Failed to load model/labels: $e");
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: source);
    if (image == null) return;

    setState(() {
      _isLoading = true;
      _selectedImage = File(image.path);
    });

    await _runInference(File(image.path));
  }

  Future<void> _runInference(File imageFile) async {
    try {
      final rawImage = imageFile.readAsBytesSync();
      img.Image? imageInput = img.decodeImage(rawImage);
      if (imageInput == null) return;

      // Resize image (assume model input: 224x224)
      final resized = img.copyResize(imageInput, width: 224, height: 224);

      // Convert to tensor format [1,224,224,3]
      var input = List.generate(
        1,
        (_) => List.generate(
          224,
          (y) => List.generate(
            224,
            (x) {
              final pixel = resized.getPixel(x, y);
              final r = img.getRed(pixel) / 255.0;
              final g = img.getGreen(pixel) / 255.0;
              final b = img.getBlue(pixel) / 255.0;
              return [r, g, b];
            },
          ),
        ),
      );

      // Output buffer
      var output =
          List.filled(_labels.length, 0.0).reshape([1, _labels.length]);

      // Run inference
      _interpreter.run(input, output);

      // Find highest score
      double maxScore = -1;
      int maxIndex = -1;
      for (int i = 0; i < _labels.length; i++) {
        if (output[0][i] > maxScore) {
          maxScore = output[0][i];
          maxIndex = i;
        }
      }

      setState(() {
        _confidence = maxScore * 100;
        _detectedLabel =
            maxIndex >= 0 ? _labels[maxIndex] : "Unknown";
        _isLoading = false;
      });

      debugPrint("✅ Prediction: $_detectedLabel ($_confidence %)");
    } catch (e) {
      debugPrint("❌ Error during inference: $e");
      setState(() => _isLoading = false);
    }
  }

  Color _getStatusColor() {
    if (_detectedLabel.contains("healthy")) return Colors.green;
    if (_detectedLabel.contains("low")) return Colors.orange;
    if (_detectedLabel.contains("moderate")) return Colors.orangeAccent;
    if (_detectedLabel.contains("high")) return Colors.red;
    if (_detectedLabel.contains("aphid")) return Colors.purple;
    return Colors.grey;
  }

  IconData _getStatusIcon() {
    if (_detectedLabel.contains("healthy")) return Icons.check_circle;
    if (_detectedLabel.contains("aphid") ||
        _detectedLabel.contains("low") ||
        _detectedLabel.contains("moderate") ||
        _detectedLabel.contains("high")) {
      return Icons.warning;
    }
    return Icons.help_outline;
  }

  String _formatLabel(String label) {
    return label
        .replaceAll("-", " ")
        .split(" ")
        .map((w) => w.isNotEmpty
            ? w[0].toUpperCase() + w.substring(1)
            : w)
        .join(" ");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Pestresys - Sitaw Pest Detection"),
        backgroundColor: Colors.green[700],
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              "Detect aphids and diseases in Sitaw plants",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text("Camera"),
                ),
                ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text("Gallery"),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              height: 300,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(12),
              ),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _selectedImage == null
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.image,
                                size: 60, color: Colors.grey[400]),
                            const SizedBox(height: 10),
                            Text("No image selected",
                                style: TextStyle(color: Colors.grey[500])),
                          ],
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(_selectedImage!,
                              fit: BoxFit.cover),
                        ),
            ),
            const SizedBox(height: 20),
            if (_detectedLabel.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _getStatusColor().withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _getStatusColor(), width: 2),
                ),
                child: Column(
                  children: [
                    Icon(_getStatusIcon(),
                        size: 50, color: _getStatusColor()),
                    const SizedBox(height: 10),
                    Text(
                      _formatLabel(_detectedLabel),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: _getStatusColor(),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "Confidence: ${_confidence.toStringAsFixed(2)}%",
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
