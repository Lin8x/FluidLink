import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/mirror/h264.dart';
import 'package:fluidlink/mirror/phone_share.dart';

/// Unit types in [d], in order.
List<int> types(List<int> d) => [
  for (var i = 0; i + 3 < d.length; i++)
    if (d[i] == 0 && d[i + 1] == 0 && d[i + 2] == 1) d[i + 3] & 31,
];

void main() {
  final video = File('test/fixtures/screen.h264').readAsBytesSync();
  // Where each full picture starts.
  final full = [
    for (var i = 0; i + 4 < video.length; i++)
      if (video[i] == 0 && video[i + 1] == 0 && video[i + 2] == 1 && video[i + 3] & 31 == 5) i,
  ];

  test('the test video has its header only once, like a phone’s', () {
    expect(types(video).where((t) => t == 7), hasLength(1));
    expect(full.length, greaterThan(1));
  });

  test('a late player gets the header, the last full picture and all since, however the bytes were cut', () {
    for (final seed in [1, 2, 3]) {
      final r = Random(seed);
      final tail = H264Tail();
      var i = 0;
      while (i < video.length) {
        final n = min(video.length - i, seed == 1 ? 1 : 1 + r.nextInt(1500));
        tail.add(Uint8List.sublistView(video, i, i + n));
        i += n;
        final last = full.where((f) => f + 4 <= i).lastOrNull;
        if (seed == 1 && i % 997 != 0 || last == null) continue;
        final got = tail.replay;
        // 12: the filler the video player needs before it starts.
      expect(types(got).take(4), [12, 7, 8, 5]);
        final since = i - last;
        expect(got.sublist(got.length - since), video.sublist(last, i));
        expect(types(got).where((t) => t == 5), hasLength(1));
      }
    }
  });

  test('before the first full picture nothing is lost', () {
    final tail = H264Tail()..add(Uint8List.sublistView(video, 0, 20));
    expect(tail.replay, video.sublist(0, 20));
  });

  test('several players at once, each from a full picture', () async {
    final s = PhoneShare(connect: () => throw UnimplementedError());
    await s.openPlayer();
    final port = int.parse(s.videoUrl!.split(':').last);
    Future<List<int>> join() async {
      final got = <int>[];
      (await Socket.connect('127.0.0.1', port)).listen(got.addAll, onError: (_) {});
      await Future.delayed(const Duration(milliseconds: 200));
      return got;
    }

    final half = video.length ~/ 2 + 7;
    s.onVideo(Uint8List.sublistView(video, 0, half));
    final one = await join(), two = await join();
    s.onVideo(Uint8List.sublistView(video, half));
    await Future.delayed(const Duration(milliseconds: 200));
    for (final got in [one, two, await join()]) {
      // 12: the filler the video player needs before it starts.
      expect(types(got).take(4), [12, 7, 8, 5]);
      expect(got.sublist(got.length - 1000), video.sublist(video.length - 1000));
    }
    s.closePlayer();
  });

  test('scrcpy packets become a plain stream that marks the end of each picture, however they were cut', () {
    List<int> packet(int flags, List<int> d) => [flags, 0, 0, 0, 0, 0, 0, 9, 0, 0, 0, d.length, ...d];
    final all = [
      ...packet(0x40, [0, 0, 0, 1, 7, 1]),
      ...packet(0x20, [0, 0, 0, 1, 5, 2]),
      ...packet(0, [0, 0, 0, 1, 1, 3]),
    ];
    for (final cut in [1, 5, 13, all.length]) {
      final s = ScrcpyPackets();
      final out = <int>[];
      for (var i = 0; i < all.length; i += cut) {
        out.addAll(s.add(Uint8List.fromList(all.sublist(i, i + cut > all.length ? all.length : i + cut))));
      }
      expect(out, [0, 0, 0, 1, 7, 1, 0, 0, 0, 1, 5, 2, ...kPictureEnd, 0, 0, 0, 1, 1, 3, ...kPictureEnd]);
    }
  });
}
