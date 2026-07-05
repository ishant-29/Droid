import 'package:flutter_test/flutter_test.dart';
import 'package:droid/core/utils/logger.dart';

void main() {
  group('Logger', () {
    test('info logs without error', () {
      expect(() => Logger.info('Test', 'hello'), returnsNormally);
    });

    test('warning logs without error', () {
      expect(() => Logger.warning('Test', 'warning msg'), returnsNormally);
      expect(
        () => Logger.warning('Test', 'warning msg', 'context'),
        returnsNormally,
      );
    });

    test('error logs without error', () {
      expect(() => Logger.error('Test', 'error msg'), returnsNormally);
      expect(
        () => Logger.error('Test', 'error msg', 'err', StackTrace.current),
        returnsNormally,
      );
    });
  });
}
