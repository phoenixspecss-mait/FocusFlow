import 'package:FocusFlow/services/database/database_provider.dart';
import 'package:FocusFlow/services/database/database_service.dart';
import 'package:FocusFlow/views/widgets/profile_details_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('missing profile details can be saved and do not prompt again', (
    tester,
  ) async {
    final store = _ProfileStore({'totalSessions': 2});
    await _openHome(tester, store);

    final name = find.widgetWithText(TextFormField, 'Name');
    final phone = find.widgetWithText(TextFormField, 'Phone number (optional)');
    final save = find.text('Save profile');

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter your name.'), findsOneWidget);

    await tester.enterText(name, '  Asha Patel  ');
    await tester.enterText(phone, 'invalid');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(store.savedUserId, isNull);

    await tester.enterText(phone, '+1 202 555 0147');
    store.failNextSave = true;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t save your profile. Please try again.'),
      findsOneWidget,
    );

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.savedUserId, 'demo-user');
    expect(store.data, {
      'name': 'Asha Patel',
      'phoneNumber': '+1 202 555 0147',
      'totalSessions': 2,
    });

    await _openHome(tester, store);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('profile setup permits skipping or saving without a phone', (
    tester,
  ) async {
    final store = _ProfileStore({});
    await _openHome(tester, store);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(store.savedUserId, isNull);
    expect(find.byType(AlertDialog), findsNothing);

    await _openHome(tester, store);
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Asha');
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.data, {'name': 'Asha'});
  });
}

Future<void> _openHome(WidgetTester tester, _ProfileStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => promptForMissingProfileDetails(
              context,
              database: DatabaseService(store),
              ownerUserId: 'demo-user',
            ),
            child: const Text('Open Home'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open Home'));
  await tester.pumpAndSettle();
}

class _ProfileStore implements DatabaseProvider {
  _ProfileStore(this.data);

  final Map<String, dynamic> data;
  String? savedUserId;
  bool failNextSave = false;

  @override
  Future<Map<String, dynamic>> getUserProfile({
    required String ownerUserId,
  }) async => Map.of(data);

  @override
  Future<void> updateProfileDetails({
    required String ownerUserId,
    required String name,
    required String? phoneNumber,
  }) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Simulated save failure');
    }
    savedUserId = ownerUserId;
    data['name'] = name;
    if (phoneNumber == null) {
      data.remove('phoneNumber');
    } else {
      data['phoneNumber'] = phoneNumber;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
