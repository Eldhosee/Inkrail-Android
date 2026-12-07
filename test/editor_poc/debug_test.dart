/// Debug test to understand controller behavior
import 'package:flutter_test/flutter_test.dart';
import 'package:inkrail_android/presentation/widgets/editor/inkrail_text_controller.dart';
import 'package:inkrail_android/core/text_format.dart';

void main() {
  test('Debug: Basic insert and emphasis', () {
    final controller = InkrailTextController();

    print('Initial: text="${controller.text}", selection=${controller.selection}, runs=${controller.runs}');

    controller.insertText('Hello ');
    print('After insertText("Hello "): text="${controller.text}", selection=${controller.selection}, runs=${controller.runs}');

    controller.applyEmphasis(TextEmphasis.bold);
    print('After applyEmphasis(bold): text="${controller.text}", selection=${controller.selection}, runs=${controller.runs}');

    controller.insertText('Bold');
    print('After insertText("Bold"): text="${controller.text}", selection=${controller.selection}, runs=${controller.runs}');

    controller.applyEmphasis(TextEmphasis.bold);
    print('After applyEmphasis(bold): text="${controller.text}", selection=${controller.selection}, runs=${controller.runs}');

    expect(controller.text, equals('Hello Bold'));
  });
}