import 'package:eventpass/app.dart';
import 'package:eventpass/core/auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the account tab shows the person as soon as they are signed in', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (_) async => null,
    );

    await tester.pumpWidget(const EventPassApp());
    await tester.pump();
    // Signed out, these tabs explain themselves instead of jumping to the login screen.
    await tester.tap(find.text('Vé của tôi').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Đăng nhập để mua vé, xem và quản lý vé của bạn.'), findsOneWidget);
    await tester.tap(find.text('Yêu thích').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Đăng nhập để lưu và xem lại các sự kiện yêu thích của bạn.'), findsOneWidget);

    await tester.tap(find.text('Tài khoản').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Đăng ký'), findsOneWidget);

    await auth.save({
      'accessToken': 'a',
      'refreshToken': 'r',
      'user': {'id': 'u1', 'email': 'an@example.com', 'fullName': 'Nguyễn Văn An', 'role': 'CUSTOMER'},
    });
    await tester.pump();
    await tester.pump();
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
    expect(find.text('Đăng ký'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
