import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_tracker/main.dart';

void main() {
  testWidgets('Unauthenticated launch shows Institutional Login Portal', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MeetingTrackerApp());
    await tester.pumpAndSettle();

    expect(find.text('SIGN IN TO YOUR ACCOUNT'), findsOneWidget);
    expect(find.text('SIGN IN TO DOCKET'), findsOneWidget);
  });

  testWidgets('Meeting Tracker App builds and displays main layout in desktop mode', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MeetingTrackerApp(initialAuthenticatedForTest: true));
    await tester.pumpAndSettle();

    // Verify Institutional Branding, Navigation & Fresh Start (no active demo meeting)
    expect(find.text('MEETING TRACKER'), findsOneWidget);
    expect(find.text('Office of the Secretariat'), findsOneWidget);
    expect(find.text('CONVENE FORMAL INSTITUTIONAL SESSION'), findsOneWidget);
    expect(find.text('CONVENE MEETING & OPEN DOCKET'), findsOneWidget);
  });

  testWidgets('Meeting Tracker App renders mobile layout on narrow screens without overflow across all sections', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MeetingTrackerApp(initialAuthenticatedForTest: true));
    await tester.pumpAndSettle();

    // Verify Mobile Bottom Navigation + Drawer button (all Desktop sections available on mobile)
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.text('Meeting'), findsOneWidget);
    expect(find.text('Docket'), findsOneWidget);

    // Open mobile drawer and verify all desktop sections appear cleanly top-to-bottom
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.text('Pending Tasks'), findsOneWidget);

    final drawerScrollable = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    );

    // Navigate across key sections at 400x800 to confirm zero RenderFlex overflow
    for (final label in [
      'Past Meetings Archive',
      'All Tasks Ledger',
      'Pending Tasks',
      'Members Roster',
      'Executive Reports',
      'Admin Settings',
      'Account Activities',
    ]) {
      final target = find.descendant(of: find.byType(Drawer), matching: find.text(label));
      await tester.scrollUntilVisible(target, 120, scrollable: drawerScrollable);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
    }
  });
}
