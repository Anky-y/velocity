import 'dart:io';
import 'package:flutter/material.dart';
import 'package:velocity/models/pdfPageModel.dart';
import 'package:velocity/screens/pdfToolkitScreens/pdfCompletedPage.dart';
import 'package:velocity/services/PDF%20Toolkit/pdfProcessingEngine.dart';

class PdfProcessingPage extends StatefulWidget {
  final List<PdfPageModel> pages;
  final String originalPdfPath;

  const PdfProcessingPage({
    super.key,
    required this.pages,
    required this.originalPdfPath,
  });

  @override
  State<PdfProcessingPage> createState() => _PdfProcessingPageState();
}
class _PdfProcessingPageState extends State<PdfProcessingPage> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  bool _isProcessingComplete = false;

  @override
  void initState() {
    super.initState();
    
    // Setup an animation controller to smoothly animate the progress bar
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000), // Target time to reach 90%
    );

    // Start a smooth, linear crawl from 0.0 to 0.9
    _animationController.animateTo(0.9, curve: Curves.easeOutCubic);

    _run();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      final result = await PdfProcessingEngine.applyChanges(
        originalPdfPath: widget.originalPdfPath,
        modifiedPages: widget.pages,
        outputDirectoryPath: "/storage/emulated/0/Download",
      );

      // Heavy lifting is done! Rapidly snap the progress bar to 100% smoothly
      _isProcessingComplete = true;
      await _animationController.animateTo(1.0, duration: const Duration(milliseconds: 300));

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PdfProcessingCompletePage(resultFiles: result),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Processing failed: $e")));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121315),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Animate the progress bar dynamically using AnimatedBuilder
              AnimatedBuilder(
                animation: _animationController,
                builder: (context, child) {
                  return LinearProgressIndicator(
                    value: _animationController.value,
                    backgroundColor: Colors.white12,
                    color: Colors.blue,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(4),
                  );
                },
              ),
              const SizedBox(height: 24),
              const Text(
                "Processing PDF...",
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}