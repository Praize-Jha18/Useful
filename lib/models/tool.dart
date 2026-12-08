import 'package:material_ui/material_ui.dart';

enum ToolCategory {
  all('All tools'),
  images('Images'),
  pdf('PDF'),
  text('Text');

  const ToolCategory(this.label);

  final String label;
}

class ToolDefinition {
  const ToolDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.icon,
    required this.accent,
    this.isAvailable = false,
  });

  final String id;
  final String name;
  final String description;
  final ToolCategory category;
  final IconData icon;
  final Color accent;
  final bool isAvailable;
}

const toolCatalog = <ToolDefinition>[
  ToolDefinition(
    id: 'compress-image',
    name: 'Compress image',
    description: 'Make photos smaller, keep them looking great.',
    category: ToolCategory.images,
    icon: Icons.compress_rounded,
    accent: Color(0xFFB8D7FF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'resize-image',
    name: 'Resize image',
    description: 'Get the right dimensions in a couple of taps.',
    category: ToolCategory.images,
    icon: Icons.photo_size_select_large_rounded,
    accent: Color(0xFFFFC7AE),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'image-to-pdf',
    name: 'Image to PDF',
    description: 'Turn a photo into a shareable PDF.',
    category: ToolCategory.pdf,
    icon: Icons.picture_as_pdf_rounded,
    accent: Color(0xFFFFB8B8),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'background-remover',
    name: 'Background remover',
    description: 'Cut out a subject from your photo.',
    category: ToolCategory.images,
    icon: Icons.auto_fix_high_rounded,
    accent: Color(0xFFD8C5FF),
  ),
  ToolDefinition(
    id: 'pdf-compressor',
    name: 'Compress PDF',
    description: 'Shrink a PDF before you send it.',
    category: ToolCategory.pdf,
    icon: Icons.data_object_rounded,
    accent: Color(0xFFFFD98A),
  ),
  ToolDefinition(
    id: 'merge-pdfs',
    name: 'Merge PDFs',
    description: 'Bring separate documents together.',
    category: ToolCategory.pdf,
    icon: Icons.library_add_rounded,
    accent: Color(0xFFA8E6CF),
  ),
  ToolDefinition(
    id: 'word-counter',
    name: 'Word counter',
    description: 'Count words, characters, and reading time.',
    category: ToolCategory.text,
    icon: Icons.short_text_rounded,
    accent: Color(0xFFAEDFE2),
  ),
  ToolDefinition(
    id: 'qr-maker',
    name: 'QR code maker',
    description: 'Make a QR code for a link or a note.',
    category: ToolCategory.text,
    icon: Icons.qr_code_2_rounded,
    accent: Color(0xFFE9C7F5),
  ),
];
