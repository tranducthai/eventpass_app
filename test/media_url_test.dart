import 'package:eventpass/core/config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('images are read from the host the API is on', () {
    expect(Config.mediaUrl('/event/media/files/banner/a.webp'), 'https://eventpass.ap.vn/event/media/files/banner/a.webp');
    expect(Config.mediaUrl('http://localhost:4000/event/media/files/a.webp'), 'https://eventpass.ap.vn/event/media/files/a.webp');
    expect(Config.mediaUrl('https://x.vn/a.png'), 'https://x.vn/a.png');
  });
}
