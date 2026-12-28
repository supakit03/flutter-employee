import 'package:bizcore_employee/data/cookie_jar.dart';
import 'package:bizcore_employee/data/server_address.dart';
import 'package:bizcore_employee/screens/file_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the BizCore address', () {
    test('is https unless it is a computer on the same network', () {
      expect('${parseServerAddress(' bizcore.example.com ')}', 'https://bizcore.example.com');
      expect('${parseServerAddress('https://bizcore.example.com/apps?x=1')}', 'https://bizcore.example.com');
      expect('${parseServerAddress('192.168.1.20:3000')}', 'http://192.168.1.20:3000');
      expect('${parseServerAddress('localhost:3000')}', 'http://localhost:3000');
    });

    test('is refused when a password would travel in the open, or it makes no sense', () {
      for (final bad in [
        'http://bizcore.example.com',
        'http://172.32.0.1',
        '',
        'ftp://a.com',
        'https://a@b.com',
        'a b',
      ]) {
        expect(() => parseServerAddress(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('cookies', () {
    test('are kept, replaced and removed as BizCore says', () {
      final jar = CookieJar();
      expect(jar.read(['__Secure-bizcore.session_token=a%2Bb; Max-Age=600; HttpOnly', 'x=1']), isTrue);
      expect(jar.header, '__Secure-bizcore.session_token=a%2Bb; x=1');
      expect(jar.hasSession, isTrue);
      expect(jar.read(['x=1; Path=/']), isFalse);
      jar.read(['x=; Max-Age=0']);
      expect(CookieJar.fromStorage(jar.toStorage()).header, '__Secure-bizcore.session_token=a%2Bb');
      expect(CookieJar.fromStorage('broken').header, '');
    });

    test('keep only "Remember this phone" after signing out', () {
      final jar = CookieJar({'bizcore.session_token': 's', 'bizcore.trust_device': 't', 'other': 'o'})..endSession();
      expect(jar.header, 'bizcore.trust_device=t');
    });
  });

  test('a file name can never lead out of its folder', () {
    expect(safeFileName('../../etc/passwd'), '_.._etc_passwd');
    expect(safeFileName('..'), 'file');
    expect(safeFileName('ใบเสร็จ มกราคม.pdf'), 'ใบเสร็จ มกราคม.pdf');
    expect(safeFileName('${'a' * 200}.pdf'), endsWith('.pdf'));
  });
}
