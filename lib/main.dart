import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'models/tool.dart';
import 'services/local_file_service.dart';
import 'services/local_tool_store.dart';

const _ink = Color(0xFF20221D);
const _paper = Color(0xFFF7F7F2);
const _muted = Color(0xFF777A72);
const _lime = Color(0xFFD8F27A);

void main() {
  runApp(const UsefulToolsApp());
}

class UsefulToolsApp extends StatelessWidget {
  const UsefulToolsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Useful',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _paper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _ink,
          primary: _ink,
          surface: _paper,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _paper,
          foregroundColor: _ink,
          elevation: 0,
          centerTitle: false,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: _ink,
          contentTextStyle: const TextStyle(color: Colors.white),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      home: const ToolboxHomePage(),
    );
  }
}

class ToolboxHomePage extends StatefulWidget {
  const ToolboxHomePage({
    super.key,
    this.store = const LocalToolStore(),
    this.fileService,
  });

  final LocalToolStore store;
  final LocalFileService? fileService;

  @override
  State<ToolboxHomePage> createState() => _ToolboxHomePageState();
}

class _ToolboxHomePageState extends State<ToolboxHomePage> {
  late final LocalFileService _fileService =
      widget.fileService ?? LocalFileService();
  final _searchController = TextEditingController();

  int _selectedTab = 0;
  ToolCategory _selectedCategory = ToolCategory.all;
  String _query = '';
  Set<String> _favorites = {};
  List<String> _recentToolIds = [];
  List<SavedOutput> _outputs = [];
  bool _isLoadingOutputs = true;
  String? _storageError;
  String? _filesError;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _refreshOutputs();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    try {
      final snapshot = await widget.store.load();
      if (!mounted) return;
      setState(() {
        _favorites = snapshot.favorites;
        _recentToolIds = snapshot.recentToolIds;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _storageError = error.toString());
    }
  }

  Future<void> _refreshOutputs() async {
    setState(() {
      _isLoadingOutputs = true;
      _filesError = null;
    });
    try {
      final outputs = await _fileService.listOutputs();
      if (!mounted) return;
      setState(() {
        _outputs = outputs;
        _isLoadingOutputs = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _filesError = error.toString();
        _isLoadingOutputs = false;
      });
    }
  }

  Future<void> _toggleFavorite(ToolDefinition tool) async {
    final wasFavorite = _favorites.contains(tool.id);
    setState(() {
      if (wasFavorite) {
        _favorites.remove(tool.id);
      } else {
        _favorites.add(tool.id);
      }
    });
    try {
      await widget.store.setFavorite(tool.id, isFavorite: !wasFavorite);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        if (wasFavorite) {
          _favorites.add(tool.id);
        } else {
          _favorites.remove(tool.id);
        }
      });
      _showMessage('Could not update favorites: $error');
    }
  }

  Future<void> _openTool(ToolDefinition tool) async {
    if (!tool.isAvailable) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${tool.name} is on the way'),
          content: const Text(
            'We are building this tool next. Your files stay on your device '
            'when you use the tools that are ready today.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      return;
    }

    try {
      final recent = await widget.store.recordUse(tool.id);
      if (mounted) setState(() => _recentToolIds = recent);
    } on Exception catch (error) {
      if (mounted) _showMessage('Could not save recent tools: $error');
    }
    if (!mounted) return;

    final savedOutput = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _paper,
      builder: (context) =>
          ToolWorkflowSheet(tool: tool, fileService: _fileService),
    );
    if (savedOutput == true) {
      await _refreshOutputs();
      if (mounted) {
        setState(() => _selectedTab = 2);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  List<ToolDefinition> get _visibleTools {
    final normalizedQuery = _query.trim().toLowerCase();
    return toolCatalog.where((tool) {
      final matchesTab = _selectedTab != 1 || _favorites.contains(tool.id);
      final matchesCategory =
          _selectedTab == 1 ||
          _selectedCategory == ToolCategory.all ||
          tool.category == _selectedCategory;
      final matchesQuery =
          normalizedQuery.isEmpty ||
          tool.name.toLowerCase().contains(normalizedQuery) ||
          tool.description.toLowerCase().contains(normalizedQuery);
      return matchesTab && matchesCategory && matchesQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _selectedTab,
          children: [
            _buildToolsPage(),
            _buildFavoritesPage(),
            _buildFilesPage(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) {
          setState(() => _selectedTab = index);
          if (index == 2) _refreshOutputs();
        },
        backgroundColor: _paper,
        indicatorColor: _lime,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Tools',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_open_rounded),
            label: 'My files',
          ),
        ],
      ),
    );
  }

  Widget _buildToolsPage() {
    final tools = _visibleTools;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildBrandRow(),
              const SizedBox(height: 27),
              const Text(
                'Little tools.\nBig time-savers.',
                style: TextStyle(
                  color: _ink,
                  fontSize: 36,
                  height: 1.04,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.6,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Handy fixes for all the digital stuff in your day.',
                style: TextStyle(color: _muted, fontSize: 15),
              ),
              const SizedBox(height: 22),
              _buildSearchField(),
              const SizedBox(height: 22),
              _buildSpotlight(),
              const SizedBox(height: 27),
              _buildSectionTitle('Pick a tool', '${toolCatalog.length} tools'),
              const SizedBox(height: 13),
              _buildCategoryFilters(),
              if (_storageError != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(message: 'Local preferences: $_storageError'),
              ],
              const SizedBox(height: 14),
              if (_recentToolIds.isNotEmpty && _query.isEmpty)
                _buildRecentTools(),
              if (tools.isEmpty)
                const _EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No tools found',
                  message: 'Try a different search or category.',
                )
              else
                _buildToolGrid(tools),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildBrandRow() {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: _ink,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(Icons.auto_awesome_rounded, color: _lime, size: 21),
        ),
        const SizedBox(width: 10),
        const Text(
          'useful',
          style: TextStyle(
            color: _ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: const Color(0xFFE9E9E1)),
          ),
          child: const Row(
            children: [
              Icon(Icons.shield_outlined, size: 15, color: _muted),
              SizedBox(width: 5),
              Text(
                'On-device',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _query = value),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'What do you need to do?',
        hintStyle: const TextStyle(color: _muted, fontSize: 14),
        prefixIcon: const Icon(Icons.search_rounded, color: _ink),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE9E9E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE9E9E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _ink, width: 1.3),
        ),
      ),
    );
  }

  Widget _buildSpotlight() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(19, 18, 18, 17),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 3,
            top: 4,
            child: Transform.rotate(
              angle: -.22,
              child: const Icon(
                Icons.auto_awesome_mosaic_rounded,
                color: Color(0xFF41453A),
                size: 74,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: _lime,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'YOUR EVERYDAY TOOLBOX',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: .7,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Less app-hopping.\nMore getting it done.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
              const SizedBox(height: 13),
              const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, color: _lime, size: 14),
                  SizedBox(width: 6),
                  Text(
                    'Your files stay on this device',
                    style: TextStyle(color: Color(0xFFD1D3CA), fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, String detail) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -.5,
          ),
        ),
        const Spacer(),
        Text(
          detail,
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: ToolCategory.values.map((category) {
          final selected = category == _selectedCategory;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(category.label),
              selected: selected,
              onSelected: (_) => setState(() => _selectedCategory = category),
              showCheckmark: false,
              selectedColor: _ink,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: selected ? _ink : const Color(0xFFE9E9E1),
              ),
              labelStyle: TextStyle(
                color: selected ? Colors.white : _ink,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRecentTools() {
    final recent = _recentToolIds
        .map((id) => toolCatalog.where((tool) => tool.id == id).firstOrNull)
        .whereType<ToolDefinition>()
        .toList();
    if (recent.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 21),
      child: Column(
        children: [
          _buildSectionTitle('Pick up where you left off', 'RECENT'),
          const SizedBox(height: 10),
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: 9),
              itemBuilder: (context, index) {
                final tool = recent[index];
                return ActionChip(
                  avatar: Icon(tool.icon, size: 17, color: _ink),
                  label: Text(tool.name),
                  onPressed: () => _openTool(tool),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFE9E9E1)),
                  labelStyle: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolGrid(List<ToolDefinition> tools) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 640 ? 3 : 2;
        return GridView.builder(
          itemCount: tools.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 11,
            mainAxisSpacing: 11,
            mainAxisExtent: 174,
          ),
          itemBuilder: (context, index) {
            final tool = tools[index];
            return _ToolCard(
              tool: tool,
              isFavorite: _favorites.contains(tool.id),
              onTap: () => _openTool(tool),
              onFavoriteTap: () => _toggleFavorite(tool),
            );
          },
        );
      },
    );
  }

  Widget _buildFavoritesPage() {
    final tools = _visibleTools;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 27, 20, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildBrandRow(),
              const SizedBox(height: 28),
              const Text(
                'Your go-tos.',
                style: TextStyle(
                  color: _ink,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.4,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Keep the tools you use most close by.',
                style: TextStyle(color: _muted, fontSize: 14),
              ),
              if (_storageError != null) ...[
                const SizedBox(height: 14),
                _ErrorBanner(message: 'Local preferences: $_storageError'),
              ],
              const SizedBox(height: 22),
              if (tools.isEmpty)
                const _EmptyState(
                  icon: Icons.bookmark_border_rounded,
                  title: 'Nothing saved yet',
                  message: 'Tap the bookmark on a tool to keep it here.',
                )
              else
                _buildToolGrid(tools),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildFilesPage() {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 27, 20, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildBrandRow(),
              const SizedBox(height: 28),
              const Text(
                'Made by you.',
                style: TextStyle(
                  color: _ink,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.4,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Finished files, saved on this device.',
                style: TextStyle(color: _muted, fontSize: 14),
              ),
              const SizedBox(height: 22),
              if (_filesError != null)
                _ErrorBanner(
                  message: 'Could not load your files: $_filesError',
                  onRetry: _refreshOutputs,
                )
              else if (_isLoadingOutputs)
                const Padding(
                  padding: EdgeInsets.all(36),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_outputs.isEmpty)
                const _EmptyState(
                  icon: Icons.folder_open_rounded,
                  title: 'Your files will show up here',
                  message: 'Run a tool and its result will be saved privately on this device.',
                )
              else
                ..._outputs.map(_buildOutputTile),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildOutputTile(SavedOutput output) {
    final isPdf = output.file.path.toLowerCase().endsWith('.pdf');
    final filename = output.file.path.split(Platform.pathSeparator).last;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE9E9E1)),
      ),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: isPdf ? const Color(0xFFFFE6E2) : const Color(0xFFE7F0FF),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
              color: _ink,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_formatBytes(output.sizeInBytes)} · ${_formatDate(output.modifiedAt)}',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Share $filename',
            onPressed: () => _shareFile(output.file),
            icon: const Icon(Icons.ios_share_rounded, size: 20, color: _ink),
          ),
        ],
      ),
    );
  }

  Future<void> _shareFile(File file) async {
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } on Exception catch (error) {
      if (mounted) _showMessage('Could not share this file: $error');
    }
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.tool,
    required this.isFavorite,
    required this.onTap,
    required this.onFavoriteTap,
  });

  final ToolDefinition tool;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onFavoriteTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 13, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: const Color(0xFFE9E9E1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: tool.accent,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(tool.icon, color: _ink, size: 21),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: onFavoriteTap,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 33,
                      height: 33,
                    ),
                    tooltip: isFavorite ? 'Remove from saved' : 'Save tool',
                    icon: Icon(
                      isFavorite
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 19,
                      color: isFavorite ? _ink : _muted,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                tool.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tool.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10.5,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Icon(
                    tool.isAvailable
                        ? Icons.arrow_forward_rounded
                        : Icons.schedule_rounded,
                    size: 13,
                    color: _ink,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    tool.isAvailable ? 'READY TO USE' : 'COMING SOON',
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .55,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ToolWorkflowSheet extends StatefulWidget {
  const ToolWorkflowSheet({
    required this.tool,
    required this.fileService,
    super.key,
  });

  final ToolDefinition tool;
  final LocalFileService fileService;

  @override
  State<ToolWorkflowSheet> createState() => _ToolWorkflowSheetState();
}

class _ToolWorkflowSheetState extends State<ToolWorkflowSheet> {
  XFile? _input;
  File? _output;
  bool _busy = false;
  int _quality = 76;
  int _maxDimension = 1600;
  String? _error;

  bool get _isPdfTool => widget.tool.id == 'image-to-pdf';
  bool get _isResizeTool => widget.tool.id == 'resize-image';

  Future<void> _chooseImage() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final picked = await widget.fileService.pickImage();
      if (!mounted) return;
      if (picked != null) {
        setState(() {
          _input = picked;
          _output = null;
        });
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createOutput() async {
    final input = _input;
    if (input == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final output = _isPdfTool
          ? await widget.fileService.imageToPdf(input)
          : await widget.fileService.compressImage(
              input: input,
              quality: _isResizeTool ? 94 : _quality,
              maxDimension: _maxDimension,
            );
      if (mounted) setState(() => _output = output);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareOutput() async {
    final output = _output;
    if (output == null) return;
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile(output.path)]));
    } on Exception catch (error) {
      if (mounted) setState(() => _error = 'Could not share this file: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD8D9D1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 23),
            Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: widget.tool.accent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(widget.tool.icon, color: _ink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.tool.name,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.5,
                        ),
                      ),
                      Text(
                        _isPdfTool
                            ? 'Convert a photo into a PDF, on your device.'
                            : _isResizeTool
                            ? 'Choose a maximum width and save a resized copy.'
                            : 'Make a smaller JPEG copy, right on your device.',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (_output != null)
              _buildSuccessState()
            else ...[
              if (_input == null)
                _buildPickerPrompt()
              else
                _buildSelectedImage(),
              if (_input != null && !_isPdfTool) ...[
                const SizedBox(height: 20),
                _buildOptions(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                _ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : _input == null
                    ? _chooseImage
                    : _createOutput,
                style: FilledButton.styleFrom(
                  backgroundColor: _ink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(53),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _input == null
                            ? Icons.add_photo_alternate_outlined
                            : _isPdfTool
                            ? Icons.picture_as_pdf_rounded
                            : Icons.auto_awesome_rounded,
                        size: 19,
                      ),
                label: Text(
                  _busy
                      ? 'Working on it...'
                      : _input == null
                      ? 'Choose an image'
                      : _isPdfTool
                      ? 'Create PDF'
                      : _isResizeTool
                      ? 'Resize and save'
                      : 'Compress and save',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Nothing is uploaded. Your original stays untouched.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPickerPrompt() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9E9E1)),
      ),
      child: const Column(
        children: [
          Icon(Icons.add_photo_alternate_outlined, size: 32, color: _muted),
          SizedBox(height: 10),
          Text(
            'Start with an image',
            style: TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Choose a photo from your library.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedImage() {
    final input = _input!;
    return Container(
      height: 170,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFE9E9E1),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(input.path), fit: BoxFit.cover),
          Positioned(
            left: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .72),
                borderRadius: BorderRadius.circular(9),
              ),
              child: FutureBuilder<int>(
                future: input.length(),
                builder: (context, snapshot) => Text(
                  snapshot.hasData
                      ? '${_formatBytes(snapshot.data!)} · Original'
                      : 'Selected image',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 9,
            top: 9,
            child: IconButton.filledTonal(
              onPressed: _busy ? null : _chooseImage,
              tooltip: 'Choose a different image',
              icon: const Icon(Icons.edit_rounded),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptions() {
    if (_isResizeTool) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MAXIMUM DIMENSION',
            style: TextStyle(
              color: _muted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: .7,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            children: [800, 1200, 1600, 2400].map((dimension) {
              return ChoiceChip(
                label: Text('${dimension}px'),
                selected: _maxDimension == dimension,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _maxDimension = dimension),
                showCheckmark: false,
                selectedColor: _lime,
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE9E9E1)),
              );
            }).toList(),
          ),
          const SizedBox(height: 7),
          const Text(
            'Saved as JPEG. Transparent areas become white.',
            style: TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'JPEG QUALITY',
              style: TextStyle(
                color: _muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .7,
              ),
            ),
            const Spacer(),
            Text(
              '$_quality%',
              style: const TextStyle(
                color: _ink,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        Slider(
          value: _quality.toDouble(),
          min: 35,
          max: 95,
          divisions: 12,
          activeColor: _ink,
          onChanged: _busy
              ? null
              : (value) => setState(() => _quality = value.round()),
        ),
        const SizedBox(height: 2),
        const Text(
          'MAXIMUM DIMENSION',
          style: TextStyle(
            color: _muted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: .7,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [1200, 1600, 2400].map((dimension) {
            return ChoiceChip(
              label: Text('${dimension}px'),
              selected: _maxDimension == dimension,
              onSelected: _busy
                  ? null
                  : (_) => setState(() => _maxDimension = dimension),
              showCheckmark: false,
              selectedColor: _lime,
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFE9E9E1)),
            );
          }).toList(),
        ),
        const SizedBox(height: 7),
        const Text(
          'Saved as JPEG. Transparent areas become white.',
          style: TextStyle(color: _muted, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildSuccessState() {
    final output = _output!;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9E9E1)),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: _lime,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded, color: _ink),
          ),
          const SizedBox(height: 11),
          const Text(
            'All done!',
            style: TextStyle(
              color: _ink,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${output.path.split(Platform.pathSeparator).last} · '
            '${_formatBytes(output.lengthSync())}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, fontSize: 11),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _shareOutput,
                  icon: const Icon(Icons.ios_share_rounded, size: 17),
                  label: const Text('Share'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 31),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFE9E9E1)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: _muted),
          const SizedBox(height: 11),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9E5),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFF9D3A2D)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFF78291F), fontSize: 12),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'am' : 'pm';
  return '${local.day}/${local.month}/${local.year} · $hour:$minute $period';
}
