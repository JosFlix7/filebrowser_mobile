import 'package:filebrowser_mobile/src/ui/playback/spectrogram_seek_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('spectrogram columns sit on the right and older ones move left', () {
    const width = 100.0;
    const column = spectrumColumnWidth;
    expect(
      spectrumColumnLeft(index: 2, count: 3, viewWidth: width, columnWidth: column),
      width - column,
    );
    expect(
      spectrumColumnLeft(index: 0, count: 3, viewWidth: width, columnWidth: column),
      width - 3 * column,
    );
    expect(
      spectrumColumnLeft(index: 0, count: 40, viewWidth: width),
      lessThan(0),
    );
    expect(
      spectrumColumnLeft(index: 39, count: 40, viewWidth: width),
      width - spectrumColumnWidth,
    );
  });
}
