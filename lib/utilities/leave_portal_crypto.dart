import 'package:encrypt/encrypt.dart' as encrypt;

class LeavePortalCrypto {
  static const String _secretKey = 'Hetero@Secret@16';
  static const String _secretIv = 'Hetero@Vector@16';

  static String encryptEmpId(String empId) {
    final key = encrypt.Key.fromUtf8(_secretKey);
    final iv = encrypt.IV.fromUtf8(_secretIv);
    final encrypter = encrypt.Encrypter(
      encrypt.AES(key, mode: encrypt.AESMode.cbc, padding: 'PKCS7'),
    );
    return encrypter.encrypt(empId.trim(), iv: iv).base64;
  }

  static String buildLeaveOverviewUrl({
    required String baseUrl,
    required String empId,
  }) {
    final accessRef = Uri.encodeQueryComponent(encryptEmpId(empId));
    return '$baseUrl?accessRef=$accessRef';
  }
}
