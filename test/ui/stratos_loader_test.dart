import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/widgets/playback/stratos_loader.dart';

void main() {
  testWidgets('StratosLoader exposes a Loading label and paints', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(const MaterialApp(home: Center(child: StratosLoader(size: 96))));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.byType(StratosLoader), findsOneWidget);
    handle.dispose();
  });

  testWidgets('small size builds under reduced motion', (t) async {
    await t.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: Center(child: StratosLoader(size: 24))),
    ));
    await t.pump(const Duration(milliseconds: 500));
  });
}
