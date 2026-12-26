import 'package:azista_ultra/utilities/leave_portal_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encryptEmpId matches CryptoJS AES-128-CBC PKCS7 sample', () {
    expect(
      LeavePortalCrypto.encryptEmpId('10515'),
      equals('RauB8ugK6CSxXVSm/btSCQ=='),
    );
  });

  test('buildLeaveOverviewUrl URL-encodes accessRef query param', () {
    final url = LeavePortalCrypto.buildLeaveOverviewUrl(
      baseUrl: 'https://services.heterohcl.com/sales-portal/#/astra-ffa-leaveoverview',
      empId: '10515',
    );
    expect(
      url,
      equals(
        'https://services.heterohcl.com/sales-portal/#/astra-ffa-leaveoverview?accessRef=RauB8ugK6CSxXVSm%2FbtSCQ%3D%3D',
      ),
    );
  });
}
