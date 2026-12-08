import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:useful_tools/main.dart';
import 'package:useful_tools/services/local_file_service.dart';

class _TestFileService extends LocalFileService {
  @override
  Future<List<SavedOutput>> listOutputs() async => [];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows tool catalog and saved tools navigation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: ToolboxHomePage(fileService: _TestFileService())),
    );
    await tester.pumpAndSettle();

    expect(find.text('useful'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Compress image'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Compress image'), findsOneWidget);
    expect(find.text('Image to PDF'), findsOneWidget);

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();

    expect(find.text('Your go-tos.'), findsOneWidget);
    expect(find.text('Nothing saved yet'), findsOneWidget);
  });
}
