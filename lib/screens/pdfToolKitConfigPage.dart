import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:velocity/models/pdfPageModel.dart';

class PdfEditorPage extends StatefulWidget {
  final List<PdfPageModel> pages;
  const PdfEditorPage({super.key, required this.pages});

  @override
  State<PdfEditorPage> createState() => _PdfEditorPageState();
}

class _PdfEditorPageState extends State<PdfEditorPage> {
  late List<PdfPageModel> _pages;
  final ScrollController _scrollController = ScrollController();

  // State configuration sets
  final Set<String> _deletedPageIds = {};
  final Set<String> _extractedPageIds = {};
  final Set<String> _selectedPageIds = {};
  final Map<String, int> _rotations = {};

  // Deterministic dragging registries
  final Set<String> _draggingPageIds = {};
  Timer? _scrollTimer;
  double _scrollSpeed = 0.0;

  @override
  void initState() {
    super.initState();
    _pages = List.from(widget.pages);
  }

  @override
  void dispose() {
    _stopScrollTimer();
    _scrollController.dispose();
    super.dispose();
  }

  // --- STATE MUTATORS ---

  void _addBlankPageAt(int insertIndex) {
    setState(() {
      int nextIndex = 1;
      if (_pages.isNotEmpty) {
        nextIndex =
            _pages
                .map((p) => p.originalIndex)
                .reduce((max, val) => val > max ? val : max) +
            1;
      }

      final blankPage = PdfPageModel(
        sourcePdfPath: null,
        originalIndex: nextIndex,
        thumbnail: Uint8List(0),
      );

      _pages.insert(insertIndex, blankPage);
    });
  }

  void _toggleDelete(String id) {
    setState(() {
      if (_deletedPageIds.contains(id)) {
        _deletedPageIds.remove(id);
      } else {
        _deletedPageIds.add(id);
        _extractedPageIds.remove(id);
        _selectedPageIds.remove(id);
        _draggingPageIds.remove(id);
      }
    });
  }

  void _rotatePage(String id) {
    setState(() {
      _rotations[id] = ((_rotations[id] ?? 0) + 1) % 4;
    });
  }

  void _toggleExtraction(String id) {
    if (_deletedPageIds.contains(id)) return;
    setState(() {
      if (_extractedPageIds.contains(id)) {
        _extractedPageIds.remove(id);
      } else {
        _extractedPageIds.add(id);
      }
    });
  }

  void _toggleSelection(String id) {
    if (_deletedPageIds.contains(id)) return;
    setState(() {
      if (_selectedPageIds.contains(id)) {
        _selectedPageIds.remove(id);
      } else {
        _selectedPageIds.add(id);
      }
    });
  }

  // --- RAW POINTER SCROLL ENGINE ---

  void _updateDragScroll(double globalY) {
    final screenHeight = MediaQuery.of(context).size.height;
    final double topZone = 140.0;
    final double bottomZone = screenHeight - 120.0;

    if (globalY < topZone) {
      _scrollSpeed = -16.0;
    } else if (globalY > bottomZone) {
      _scrollSpeed = 16.0;
    } else {
      _scrollSpeed = 0.0;
    }

    if (_scrollSpeed != 0.0) {
      _startScrollTimer();
    } else {
      _stopScrollTimer();
    }
  }

  void _startScrollTimer() {
    if (_scrollTimer != null) return;

    _scrollTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (!mounted || _scrollSpeed == 0.0) {
        _stopScrollTimer();
        return;
      }

      final double currentOffset = _scrollController.offset;
      double newOffset = currentOffset + _scrollSpeed;

      if (newOffset < 0) newOffset = 0;
      if (newOffset > _scrollController.position.maxScrollExtent) {
        newOffset = _scrollController.position.maxScrollExtent;
      }

      if (newOffset != currentOffset) {
        _scrollController.jumpTo(newOffset);
      }
    });
  }

  void _stopScrollTimer() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
    _scrollSpeed = 0.0;
  }

  void _moveBatchPages(
    List<PdfPageModel> draggingItems,
    PdfPageModel anchor,
    int targetIndex,
  ) {
    if (targetIndex < 0 || targetIndex >= _pages.length) return;
    if (_pages[targetIndex] == anchor) return;

    setState(() {
      final List<PdfPageModel> remaining = _pages
          .where((p) => !draggingItems.contains(p))
          .toList();
      final int anchorIndexInBatch = draggingItems.indexOf(anchor);

      int insertIndex = targetIndex - anchorIndexInBatch;
      insertIndex = insertIndex.clamp(0, remaining.length);

      remaining.insertAll(insertIndex, draggingItems);
      _pages = remaining;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("PDF Toolkit"), centerTitle: true),
      body: Listener(
        onPointerMove: (event) {
          if (_draggingPageIds.isNotEmpty) {
            _updateDragScroll(event.position.dy);
          }
        },
        onPointerUp: (_) {
          setState(() {
            _draggingPageIds.clear();
            _stopScrollTimer();
          });
        },
        child: Column(
          children: [
            _buildInfoCard(),
            Expanded(child: _buildGrid()),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    final activeCount = _pages.length - _deletedPageIds.length;
    final extractCount = _extractedPageIds.length;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Theme.of(context).colorScheme.surfaceContainer,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Document.pdf",
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                "$activeCount active pages",
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (extractCount > 0) ...[
                const SizedBox(width: 8),
                Text(
                  "· $extractCount marked for extraction",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    final double screenWidth = MediaQuery.of(context).size.width;
    final int crossAxisCount = (screenWidth / 180).floor().clamp(2, 6);

    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      itemCount: _pages.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 0,
        mainAxisSpacing: 0,
        childAspectRatio: 0.64,
      ),
      itemBuilder: (context, index) {
        final page = _pages[index];
        final String pageId = page.originalIndex.toString();
        final isDeleted = _deletedPageIds.contains(pageId);

        final double gridWidth = screenWidth - 48;
        final double itemWidth = gridWidth / crossAxisCount - 24;
        final double itemHeight = itemWidth / 0.72;

        Widget cardContent;

        if (isDeleted) {
          cardContent = _buildPageCard(page, pageId, index);
        } else {
          final List<PdfPageModel> currentBatch =
              _selectedPageIds.contains(pageId)
              ? _pages
                    .where(
                      (p) =>
                          _selectedPageIds.contains(p.originalIndex.toString()),
                    )
                    .toList()
              : [page];

          cardContent = DragTarget<Map<String, dynamic>>(
            key: ValueKey(pageId),
            onWillAcceptWithDetails: (details) {
              final draggingBatch = details.data['batch'] as List<PdfPageModel>;
              final anchorPage = details.data['anchor'] as PdfPageModel;

              if (draggingBatch.contains(page)) return false;

              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _moveBatchPages(draggingBatch, anchorPage, index);
                }
              });
              return true;
            },
            builder: (context, candidateData, rejectedData) {
              return LongPressDraggable<Map<String, dynamic>>(
                data: {'batch': currentBatch, 'anchor': page},
                delay: const Duration(milliseconds: 250),
                onDragStarted: () {
                  setState(() {
                    for (var p in currentBatch) {
                      _draggingPageIds.add(p.originalIndex.toString());
                    }
                  });
                },
                onDragEnd: (_) {
                  setState(() {
                    _draggingPageIds.clear();
                    _stopScrollTimer();
                  });
                },
                onDraggableCanceled: (_, __) {
                  setState(() {
                    _draggingPageIds.clear();
                    _stopScrollTimer();
                  });
                },
                feedback: Material(
                  color: Colors.transparent,
                  child: Transform.scale(
                    scale: 1.04,
                    child: _buildFeedbackStack(
                      page,
                      currentBatch,
                      itemWidth,
                      itemHeight,
                    ),
                  ),
                ),
                childWhenDragging: _buildPageCard(page, pageId, index),
                child: _buildPageCard(page, pageId, index),
              );
            },
          );
        }

        return Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: cardContent,
            ),

            // LEFT INNER EDGE: Adds a page BEFORE this page index (Safe inside grid coordinates)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: _buildFloatingGutterButton(insertIndex: index),
              ),
            ),

            // RIGHT INNER EDGE: Only rendered on the absolute last item to append pages at the end
            if (index == _pages.length - 1)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _buildFloatingGutterButton(insertIndex: index + 1),
                ),
              ),
          ],
        );
      },
    );
  }

  // Restored clean look: A simple circle containing only the add button setup
  Widget _buildFloatingGutterButton({required int insertIndex}) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: Colors.black12),
      ),
      child: Material(
        color: Colors.transparent,
        type: MaterialType.circle,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _addBlankPageAt(insertIndex),
          child: const Center(
            child: Icon(Icons.add, size: 18, color: Colors.blueGrey),
          ),
        ),
      ),
    );
  }

  Widget _buildFeedbackStack(
    PdfPageModel activePage,
    List<PdfPageModel> batch,
    double width,
    double height,
  ) {
    if (batch.length <= 1) {
      return SizedBox(
        width: width,
        height: height,
        child: Opacity(
          opacity: 0.9,
          child: _buildPageCard(
            activePage,
            activePage.originalIndex.toString(),
            _pages.indexOf(activePage),
            isFeedback: true,
          ),
        ),
      );
    }

    final List<PdfPageModel> visualStack = batch.take(3).toList();
    visualStack.remove(activePage);
    visualStack.add(activePage);

    return SizedBox(
      width: width + 24,
      height: height + 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: List.generate(visualStack.length, (stackIndex) {
          final pageItem = visualStack[stackIndex];
          final depthIndex = (visualStack.length - 1) - stackIndex;

          return Positioned(
            left: depthIndex * 8.0,
            top: depthIndex * 8.0,
            child: Transform.rotate(
              angle: depthIndex * -0.04,
              child: SizedBox(
                width: width,
                height: height,
                child: Opacity(
                  opacity: depthIndex == 0 ? 1.0 : 0.65,
                  child: _buildPageCard(
                    pageItem,
                    pageItem.originalIndex.toString(),
                    _pages.indexOf(pageItem),
                    isFeedback: true,
                    showBatchCounter: depthIndex == 0,
                    totalBatchSize: batch.length,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildPageCard(
    PdfPageModel page,
    String id,
    int index, {
    bool isFeedback = false,
    bool showBatchCounter = false,
    int totalBatchSize = 0,
  }) {
    final isDeleted = _deletedPageIds.contains(id);
    final isExtracted = _extractedPageIds.contains(id);
    final isSelected = _selectedPageIds.contains(id);
    final isCurrentlyDragging = _draggingPageIds.contains(id);
    final quarterTurns = _rotations[id] ?? 0;
    final bool isBlankPage = page.sourcePdfPath == null;

    Color cardBackgroundColor = Theme.of(context).colorScheme.surfaceContainer;
    Color borderColor = Colors.transparent;
    Color thumbnailOverlayColor = Colors.transparent;

    if (isExtracted) {
      borderColor = Theme.of(context).colorScheme.primary;
    } else if (isSelected) {
      borderColor = Theme.of(context).colorScheme.primary;
      cardBackgroundColor = Theme.of(
        context,
      ).colorScheme.primaryContainer.withOpacity(0.4);
      thumbnailOverlayColor = Theme.of(
        context,
      ).colorScheme.primary.withOpacity(0.12);
    } else if (isDeleted) {
      borderColor = Colors.grey.withValues(alpha: 0.3);
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          color: cardBackgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: borderColor,
              width: isSelected ? 3.5 : (isExtracted ? 2.5 : 1.0),
            ),
          ),
          elevation: isDeleted ? 0 : (isFeedback ? 12 : (isSelected ? 5 : 2)),
          child: Opacity(
            opacity: isDeleted
                ? 0.35
                : (isCurrentlyDragging && !isFeedback ? 0.20 : 1.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    color: Colors.black12.withOpacity(0.05),
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: RotatedBox(
                        quarterTurns: quarterTurns,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (isBlankPage)
                              Center(
                                child: AspectRatio(
                                  aspectRatio: 0.72,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(4),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 4,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            else
                              Image.memory(
                                page.thumbnail,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) {
                                  return Container(
                                    color: Colors.white,
                                    child: const Center(
                                      child: Icon(
                                        Icons.note_alt_outlined,
                                        color: Colors.black12,
                                        size: 36,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            if (isSelected)
                              Container(color: thumbnailOverlayColor),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  color: isSelected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : Colors.transparent,
                  child: Text(
                    isBlankPage ? "blank" : "Page $id",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : (isBlankPage ? Colors.blueGrey : null),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        if (!isDeleted && !isFeedback)
          Positioned(
            top: 6,
            left: 6,
            child: _buildCircularActionButton(
              icon: isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              iconColor: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.black54,
              backgroundColor: Colors.white,
              onTap: () => _toggleSelection(id),
            ),
          ),

        if (isFeedback && showBatchCounter && totalBatchSize > 1)
          Positioned(
            top: -10,
            right: -10,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 6,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              child: Center(
                child: Text(
                  "$totalBatchSize",
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),

        if (isDeleted)
          Positioned.fill(
            child: Center(
              child: FilledButton.icon(
                onPressed: () => _toggleDelete(id),
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: const Text("Restore", style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black87,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),

        if (!isDeleted && !isFeedback)
          Positioned(
            top: 4,
            right: 4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildCircularActionButton(
                  icon: isExtracted
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  iconColor: isExtracted ? Colors.amber : Colors.black87,
                  backgroundColor: isExtracted
                      ? Theme.of(context).colorScheme.primaryContainer
                      : Colors.white,
                  onTap: () => _toggleExtraction(id),
                ),
                const SizedBox(width: 4),
                _buildCircularActionButton(
                  icon: Icons.rotate_right_rounded,
                  onTap: () => _rotatePage(id),
                ),
                const SizedBox(width: 4),
                _buildCircularActionButton(
                  icon: Icons.close_rounded,
                  iconColor: Colors.redAccent,
                  onTap: () => _toggleDelete(id),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCircularActionButton({
    required IconData icon,
    required VoidCallback onTap,
    Color iconColor = Colors.black87,
    Color backgroundColor = Colors.white,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: backgroundColor,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 15, color: iconColor),
      ),
    );
  }

  Widget _buildBottomBar() {
    final extractCount = _extractedPageIds.length;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _finalize,
          child: Text(
            extractCount > 0
                ? "EXTRACT $extractCount SEPARATE PAGES"
                : "SAVE EDITED DOCUMENT",
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              letterSpacing: .5,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _finalize() async {
  final extractCount = _extractedPageIds.length;

  // 1. Show a loading overlay while the PDF engine processes
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) => const PopScope(
      canPop: false, // Prevent breaking out mid-process
      child: Center(
        child: CircularProgressIndicator(),
      ),
    ),
  );

  try {
    // Artificial delay example: replace with your actual file writing/processing async code if needed
    await Future.delayed(const Duration(milliseconds: 600));

    if (extractCount > 0) {
      // --- MODE A: EXTRACT PAGES ---
      // Collects only marked pages in their current arranged sequence
      final List<Map<String, dynamic>> pagesToExtract = _pages
          .where((page) => _extractedPageIds.contains(page.originalIndex.toString()))
          .map((page) {
            final String id = page.originalIndex.toString();
            return {
              'model': page,
              'sourcePath': page.sourcePdfPath,     // null if blank page
              'originalIndex': page.originalIndex,
              'rotationDegrees': (_rotations[id] ?? 0) * 90,
              'isBlank': page.sourcePdfPath == null,
            };
          })
          .toList();

      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        
        // Return payload back to the calling screen
        Navigator.pop(context, {
          'action': 'extract',
          'pages': pagesToExtract,
        });
      }
    } else {
      // --- MODE B: SAVE EDITED DOCUMENT ---
      // Filters out deleted pages and maps the current sequence order
      final List<Map<String, dynamic>> finalManifest = _pages
          .where((page) => !_deletedPageIds.contains(page.originalIndex.toString()))
          .map((page) {
            final String id = page.originalIndex.toString();
            return {
              'sourcePath': page.sourcePdfPath,     // null if blank page
              'originalIndex': page.originalIndex,
              'rotationDegrees': (_rotations[id] ?? 0) * 90,
              'isBlank': page.sourcePdfPath == null,
            };
          })
          .toList();

      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        
        // Return payload back to the calling screen
        Navigator.pop(context, {
          'action': 'save',
          'manifest': finalManifest,
        });
      }
    }
  } catch (error) {
    if (mounted) {
      Navigator.pop(context); // Dismiss loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to finalize document: $error"),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }
}
}
