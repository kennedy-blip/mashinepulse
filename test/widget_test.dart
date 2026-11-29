import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mashinepulse/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('workspace starts with the MashinePulse analyzer', (tester) async {
    await tester.pumpWidget(const MashinePulseApp());
    await tester.pumpAndSettle();
    expect(find.text('MASHINEPULSE'), findsOneWidget);
    expect(find.text('Live analyzer'), findsOneWidget);
  });
}
