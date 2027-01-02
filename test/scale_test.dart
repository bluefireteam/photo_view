import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

void main() {
  double resolve(
    PhotoViewScale scale, {
    Size viewport = const Size(400, 300),
    Size child = const Size(100, 50),
  }) {
    return scale.resolve(viewportSize: viewport, childSize: child);
  }

  group('PhotoViewScale', () {
    test('absolute does not depend on the sizes', () {
      expect(resolve(const PhotoViewScale.absolute(3)), 3);
    });

    test('contained shows everything', () {
      expect(resolve(const PhotoViewScale.contained()), 4);
      expect(resolve(const PhotoViewScale.contained(0.5)), 2);
    });

    test('covered leaves no gap', () {
      expect(resolve(const PhotoViewScale.covered()), 6);
      expect(resolve(const PhotoViewScale.covered(1.5)), 9);
    });

    test('sides without a limit do not count', () {
      const wide = Size(double.infinity, 300);
      const tall = Size(400, double.infinity);
      expect(resolve(const PhotoViewScale.contained(), viewport: wide), 6);
      expect(resolve(const PhotoViewScale.covered(), viewport: wide), 6);
      expect(resolve(const PhotoViewScale.contained(), viewport: tall), 4);
      expect(resolve(const PhotoViewScale.covered(), viewport: tall), 4);
      expect(
        resolve(const PhotoViewScale.covered(), viewport: Size.infinite),
        1,
      );
    });

    test('is equal to another one that resolves to the same', () {
      expect(
        const PhotoViewScale.contained(0.8 * 1),
        const PhotoViewScale.contained(0.8),
      );
      expect(
        const PhotoViewScale.contained(0.8),
        isNot(const PhotoViewScale.contained(0.5)),
      );
      expect(
        const PhotoViewScale.contained(),
        isNot(const PhotoViewScale.covered()),
      );
      expect(
        const PhotoViewScale.absolute(1),
        isNot(const PhotoViewScale.contained()),
      );
    });

    test('has a readable description', () {
      expect(
        '${const PhotoViewScale.contained(0.8)}',
        'PhotoViewScale.contained(0.8)',
      );
    });
  });

  // PhotoViewComputedScale is deprecated, but it has to work.
  // ignore_for_file: deprecated_member_use_from_same_package
  group('PhotoViewComputedScale', () {
    test('means the same as PhotoViewScale', () {
      expect(resolve(PhotoViewComputedScale.contained), 4);
      expect(resolve(PhotoViewComputedScale.contained * 0.5), 2);
      expect(resolve(PhotoViewComputedScale.covered / 2), 3);
    });

    test('keeps every multiplier of a chain', () {
      expect(resolve(PhotoViewComputedScale.contained * 0.5 * 0.5), 1);
      expect(resolve(PhotoViewComputedScale.contained * 3 / 2), 6);
    });

    test('is different if the multiplier is', () {
      expect(
        PhotoViewComputedScale.contained * 0.5,
        isNot(PhotoViewComputedScale.contained * 0.8),
      );
      expect(
        PhotoViewComputedScale.contained * 0.5,
        PhotoViewComputedScale.contained * 0.5,
      );
    });
  });

  test('defaultScaleStateCycle goes back to initial', () {
    expect(PhotoViewScaleState.values.map(defaultScaleStateCycle), [
      PhotoViewScaleState.covering,
      PhotoViewScaleState.originalSize,
      PhotoViewScaleState.initial,
      PhotoViewScaleState.initial,
      PhotoViewScaleState.initial,
    ]);
  });
}
