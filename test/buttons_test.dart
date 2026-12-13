import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/theme.dart';

void main() {
  testWidgets('action labels stay white and readable on both fills', (
    tester,
  ) async {
    void tap() {}
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: Column(
            children: [
              NbBtn('Save', onTap: tap, icon: Icons.save),
              NbBtn('Back', onTap: tap, primary: false),
              NbBtn('Waiting', busy: true, onTap: tap),
              TextButton(onPressed: tap, child: const Text('Cancel')),
              NbChip('Ask', onTap: tap),
              const NbChip('Status', fill: C.slip),
              Seg<int>(
                options: const {0: 'Notebook', 1: 'Studio'},
                value: 0,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    for (final label in [
      'Save',
      'Back',
      'Waiting',
      'Cancel',
      'Ask',
      'Notebook',
      'Studio',
    ]) {
      final text = tester.widget<RichText>(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      );
      expect(text.text.style?.color, Colors.white, reason: label);
    }
    expect(tester.widget<Icon>(find.byIcon(Icons.save)).color, Colors.white);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .color,
      Colors.white,
    );
    expect(tester.widget<Text>(find.text('Status')).style?.color, C.ink);
    for (final fill in [C.action, C.secondary]) {
      expect(
        1.05 / (fill.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}
