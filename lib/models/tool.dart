import 'package:material_ui/material_ui.dart';

enum ToolCategory {
  all('All tools'),
  images('Images'),
  pdf('PDF'),
  text('Text'),
  developer('Developer & code');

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
    description: 'Create a smaller, rasterized PDF copy on-device.',
    category: ToolCategory.pdf,
    icon: Icons.data_object_rounded,
    accent: Color(0xFFFFD98A),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'merge-pdfs',
    name: 'Merge PDFs',
    description: 'Combine multiple PDFs on your device.',
    category: ToolCategory.pdf,
    icon: Icons.library_add_rounded,
    accent: Color(0xFFA8E6CF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'split-pdf',
    name: 'Split PDF',
    description: 'Separate a PDF at selected page boundaries.',
    category: ToolCategory.pdf,
    icon: Icons.call_split_rounded,
    accent: Color(0xFFC9D8FF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'rotate-pdf',
    name: 'Rotate PDF',
    description: 'Rotate every page in a PDF.',
    category: ToolCategory.pdf,
    icon: Icons.rotate_90_degrees_cw_rounded,
    accent: Color(0xFFFFC7AE),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'pdf-to-images',
    name: 'PDF to images',
    description: 'Export each PDF page as a PNG image.',
    category: ToolCategory.pdf,
    icon: Icons.image_outlined,
    accent: Color(0xFFB8D7FF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'pdf-to-word',
    name: 'PDF to Word',
    description: 'Extract selectable PDF text into an editable DOCX.',
    category: ToolCategory.pdf,
    icon: Icons.article_outlined,
    accent: Color(0xFFD8C5FF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'sign-pdf',
    name: 'Sign PDF',
    description: 'Draw and place a signature on a PDF page.',
    category: ToolCategory.pdf,
    icon: Icons.draw_rounded,
    accent: Color(0xFFA8E6CF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'word-to-pdf',
    name: 'Word to PDF',
    description: 'Convert a DOCX document to PDF on-device.',
    category: ToolCategory.pdf,
    icon: Icons.description_outlined,
    accent: Color(0xFFFFD98A),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'word-counter',
    name: 'Word counter',
    description: 'Count words, characters, and reading time.',
    category: ToolCategory.text,
    icon: Icons.short_text_rounded,
    accent: Color(0xFFAEDFE2),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'qr-maker',
    name: 'QR code maker',
    description: 'Make a QR code for a link or a note.',
    category: ToolCategory.text,
    icon: Icons.qr_code_2_rounded,
    accent: Color(0xFFE9C7F5),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'json-viewer',
    name: 'JSON viewer',
    description: 'Open and format a JSON file on your device.',
    category: ToolCategory.developer,
    icon: Icons.data_object_rounded,
    accent: Color(0xFFFFD98A),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'csv-viewer',
    name: 'CSV viewer',
    description: 'Browse spreadsheet rows and columns from a CSV file.',
    category: ToolCategory.developer,
    icon: Icons.table_chart_outlined,
    accent: Color(0xFFA8E6CF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'markdown-viewer',
    name: 'Markdown viewer',
    description: 'Read Markdown files as formatted previews on your device.',
    category: ToolCategory.developer,
    icon: Icons.text_snippet_outlined,
    accent: Color(0xFFC9D8FF),
    isAvailable: true,
  ),
  ToolDefinition(
    id: 'html-viewer',
    name: 'HTML viewer',
    description: 'Preview static HTML pages without running scripts.',
    category: ToolCategory.developer,
    icon: Icons.code_rounded,
    accent: Color(0xFFFFC7AE),
    isAvailable: true,
  ),
];
