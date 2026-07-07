import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

class PdfProcessingCompletePage extends StatelessWidget {
  final Map<String, File> resultFiles;

  const PdfProcessingCompletePage({super.key, required this.resultFiles});

  void _shareAll() {
    final files = resultFiles.values.map((f) => XFile(f.path)).toList();

    SharePlus.instance.share(
      ShareParams(files: files, text: "Processed PDF from Velocity"),
    );
  }

  @override
  Widget build(BuildContext context) {
    final main = resultFiles['main'];
    final extracted = resultFiles['extracted'];

    return Scaffold(
      backgroundColor: const Color(0xFF121315),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 40),

              const Icon(
                Icons.check_circle,
                size: 90,
                color: Color(0xFF64FFDA),
              ),

              const SizedBox(height: 20),

              const Text(
                "PDF Ready",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              Text(
                "Your document has been processed",
                style: TextStyle(color: Colors.grey[400]),
              ),

              const SizedBox(height: 40),

              if (main != null) _fileTile(context, "Main PDF", main.path),

              if (extracted != null)
                _fileTile(context, "Extracted Pages", extracted.path),

              const Spacer(),

              ElevatedButton.icon(
                onPressed: _shareAll,
                icon: const Icon(Icons.share),
                label: const Text("Share All"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF64FFDA),
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(50),
                ),
              ),

              const SizedBox(height: 12),

              TextButton(
                onPressed: () =>
                    Navigator.of(context).popUntil((r) => r.isFirst),
                child: const Text(
                  "Back to Home",
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fileTile(BuildContext context, String title, String path) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf, color: Colors.white70),
          const SizedBox(width: 12),

          Expanded(
            child: Text(title, style: const TextStyle(color: Colors.white)),
          ),

          TextButton(
            onPressed: () => OpenFilex.open(path),
            child: const Text("Open"),
          ),
        ],
      ),
    );
  }
}
