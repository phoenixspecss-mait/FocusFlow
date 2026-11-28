import 'dart:async';

import 'package:FocusFlow/views/progress_view.dart';
import 'package:FocusFlow/views/widgets/skeleton_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Progress keeps a steady skeleton visible while stats load', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});

    const storage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final pendingRead = Completer<String?>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storage, (_) => pendingRead.future);
    addTearDown(() => messenger.setMockMethodCallHandler(storage, null));

    await tester.pumpWidget(const MaterialApp(home: ProgressView()));
    await tester.pumpAndSettle();

    expect(find.byType(ProgressViewSkeleton), findsOneWidget);
    expect(find.bySemanticsLabel('Loading progress'), findsOneWidget);
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.byType(ShaderMask), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    pendingRead.complete(null);
    await tester.pumpAndSettle();
    expect(find.byType(ProgressViewSkeleton), findsNothing);
    expect(find.text('No accounts connected'), findsOneWidget);
  });
}
