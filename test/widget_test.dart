import 'package:flutter_test/flutter_test.dart';
import 'package:student_grade_app/main.dart';

void main() {
  testWidgets('App loads', (WidgetTester tester) async {
    await tester.pumpWidget(const GradeExcelApp());
    expect(find.text('Excel → Grade → Excel'), findsOneWidget);
  });
}