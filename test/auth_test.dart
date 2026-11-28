import 'package:FocusFlow/services/auth/auth_exceptions.dart';
import 'package:FocusFlow/services/auth/auth_provider.dart';
import 'package:FocusFlow/services/auth/auth_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Authentication provider', () {
    final provider = mockAuthProvider();
    test('Should not be initialized to begin with ', () {
      expect(provider.isinitialized, false);
    });

    test('Cannot log out if not initialized', () {
      expect(
        provider.Logout(),
        throwsA(const TypeMatcher<notInitializedexception>()),
      );
    });
    test('Should be able to be initialized', () async {
      await provider.initialize();
      expect(provider.isinitialized, true);
    });

    test('User should be null after initialization', () {
      expect(provider.currentUser, null);
    });

    test(
      'Should be able to initialize before 2 seconds',
      () async {
        await provider.initialize();
        expect(provider.isinitialized, true);
      },
      timeout: const Timeout(Duration(seconds: 2)),
    );

    test('Create user should delegate to login function', () async {
      final badEmailuser = provider.createUser(
        email: 'foo@bar.com',
        password: 'foobarbaz',
      );
      await expectLater(badEmailuser, throwsA(isA<UserNotLoggedinException>()));

      final user = await provider.createUser(
        email: 'demo@example.com',
        password: 'foobarbaz',
      );
      expect(provider.currentUser, user);
      expect(user.isEmailVeified, false);
    });

    test('A signed-in user can verify their email', () async {
      await provider.sendEmailVerification();
      final user = provider.currentUser;
      expect(user, isNotNull);
      expect(user!.isEmailVeified, true);
    });

    test('Should be able to log out and log in agian', () async {
      await provider.Logout();
      expect(provider.currentUser, isNull);
      await provider.logIn(email: 'demo@example.com', password: 'foobarbaz');
      expect(provider.currentUser, isNotNull);
    });
  });
}

class notInitializedexception implements Exception {}

class mockAuthProvider implements AuthProvider {
  AuthUser? _user;
  var _isinitialized = false;
  bool get isinitialized => _isinitialized;
  @override
  Future<void> Logout() async {
    if (!isinitialized) throw notInitializedexception();
    if (_user == null) throw UserNotFoundException();
    await Future.delayed(Duration(seconds: 1));
    _user = null;
  }

  @override
  Future<AuthUser> createUser({
    required String email,
    required String password,
  }) async {
    if (!isinitialized) throw notInitializedexception();
    await Future.delayed(Duration(seconds: 1));
    return logIn(email: email, password: password);
  }

  @override
  // TODO: implement currentUser
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> getupdateduser() {
    // TODO: implement getupdateduser
    throw UnimplementedError();
  }

  @override
  Future<void> initialize() async {
    await Future.delayed(Duration(seconds: 1));
    _isinitialized = true;
  }

  @override
  Future<AuthUser> logIn({required String email, required String password}) {
    if (!isinitialized) throw notInitializedexception();
    if (email == 'foo@bar.com') throw UserNotLoggedinException();
    if (password == 'foobar') throw WrongPassAuthException();
    final user = AuthUser(id: 'demo', email: email, isEmailVeified: false);
    _user = user;
    return Future.value(user);
  }

  @override
  Future<void> sendEmailVerification() async {
    if (!isinitialized) throw notInitializedexception();
    final user = _user;
    if (user == null) throw UserNotFoundException();
    final newuser = AuthUser(
      id: user.id,
      email: user.email,
      isEmailVeified: true,
    );
    _user = newuser;
  }
}
