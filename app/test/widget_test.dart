import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnlock/src/core/theme/app_theme.dart';
import 'package:learnlock/src/core/widgets/select_chip.dart';
import 'package:learnlock/src/core/widgets/stat_card.dart';

void main() {
  testWidgets('design system renders stat card and chip', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              const StatCard(label: 'Answered', value: '12', icon: Icons.quiz_outlined),
              SelectChip(
                label: 'History',
                selected: false,
                showPlus: true,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Answered'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets('SelectChip reports taps', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SelectChip(
              label: 'History',
              selected: false,
              showPlus: true,
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('History'));
    expect(tapped, isTrue);
  });
}
