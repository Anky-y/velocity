import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart'; // Keeping your Lucide icon scheme
import 'package:velocity/screens/filePickerPage.dart'; // Adjust path as needed

class PdfToolItem {
  final String name;
  final String description;
  final IconData icon;
  final Widget destination;

  const PdfToolItem({
    required this.name,
    required this.description,
    required this.icon,
    required this.destination,
  });
}

// Local data structure matching your format
final List<PdfToolItem> pdfTools = [
  PdfToolItem(
    name: "PDF Merger",
    description: "Combine multiple PDF files into a single continuous document smoothly.",
    icon: LucideIcons.merge200,
    destination: const FilePickerPage(title: 'PDF Merger', subtitle: 'Select PDFs to merge'),
  ),
  PdfToolItem(
    name: "Page Reordering",
    description: "Rearrange the sequence of pages within your PDF document visually.",
    icon: LucideIcons.fileSpreadsheet200, // Or any relevant Lucide icon
    destination: const FilePickerPage(title: 'Reorder Pages', subtitle: 'Select a PDF file'),
  ),
  PdfToolItem(
    name: "Page Deletion",
    description: "Remove unwanted or blank pages from your PDF file effortlessly.",
    icon: LucideIcons.trash2200,
    destination: const FilePickerPage(title: 'Delete Pages', subtitle: 'Select a PDF file'),
  ),
  PdfToolItem(
    name: "Remove Links",
    description: "Strip out all embedded hyperlinks from the PDF document safely.",
    icon: LucideIcons.link2Off200,
    destination: const FilePickerPage(title: 'Remove Links', subtitle: 'Select a PDF file'),
  ),
  PdfToolItem(
    name: "PDF Splitter",
    description: "Split a PDF file ",
    icon: LucideIcons.link2Off200,
    destination: const FilePickerPage(title: 'Remove Links', subtitle: 'Select a PDF file'),
  ),
];