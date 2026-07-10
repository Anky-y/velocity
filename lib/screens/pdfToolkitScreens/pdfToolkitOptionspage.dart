import 'package:flutter/material.dart';
import 'package:velocity/data/operation_type_data.dart';
import 'package:velocity/data/pdf_toolkit.dart';
import 'package:velocity/models/fileOperationModel.dart';
import 'package:velocity/screens/mainScreens/SettingsPage.dart';
import 'package:velocity/screens/configScreens/compressorConfigPage.dart';
import 'package:velocity/screens/sharedScreens/filePickerPage.dart';
import 'package:velocity/screens/mainScreens/recentFilesPage.dart';
import 'package:velocity/widgets/banner_ad_widget.dart';

class PdfTookKitOptions extends StatelessWidget {
  const PdfTookKitOptions({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        title: Text("PDF TOOLKIT".toUpperCase()),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(pdfTools.length, (index) {
              final tool = pdfTools[index];
              return _buildToolCard(context, tool);
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildToolCard(BuildContext context, PdfToolItem tool) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Highlighted Icon Container
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    tool.icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                ),

                // Start Text Button
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => tool.destination),
                    );
                  },
                  child: const Text(
                    "Start",
                    style: TextStyle(
                      fontFamily: 'JetBrainsMonoVariable',
                      fontSize: 20,
                      fontVariations: <FontVariation>[
                        FontVariation('wght', 400.0),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Title
            Text(
              tool.name,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                fontFamily: 'JetBrainsMonoVariable',
                fontVariations: const <FontVariation>[
                  FontVariation('wght', 200.0),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // Description text adapting to dark/light theme
            Text(
              tool.description,
              style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey[400]
                    : Colors.grey[600],
                height: 1.4,
                fontFamily: "InterVariable",
                fontVariations: const <FontVariation>[
                  FontVariation('wght', 500.0),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}