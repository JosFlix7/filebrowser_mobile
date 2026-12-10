import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:filebrowser_mobile/src/library/library_models.dart';
import 'package:filebrowser_mobile/src/playback/playback_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

void main() {
  test('the session keeps previous, next, favorite, stop, and play or pause',
      () {
    final playing = mediaSessionControls(playing: true, favorite: false);
    final paused = mediaSessionControls(playing: false, favorite: true);
    expect(playing.map((control) => control.action).toList(), [
      MediaAction.skipToPrevious,
      MediaAction.pause,
      MediaAction.skipToNext,
      MediaAction.custom,
      MediaAction.stop,
    ]);
    expect(playing[3].customAction?.name, 'favorite');
    expect(playing[3].androidIcon, androidNotificationFavoriteOutlineIcon);
    expect(paused[3].androidIcon, androidNotificationFavoriteIcon);
    expect(paused[1].action, MediaAction.play);
    expect(playing[4].action, MediaAction.stop);
    expect(playing[4].customAction, isNull);
    expect(playing[4].androidIcon, androidNotificationCloseIcon);
  });

  test('favorite icon follows the current track favorite flag', () {
    final loved = _track(favorite: true);
    final plain = _track(favorite: false);
    expect(
      mediaSessionControls(playing: true, favorite: loved.favorite)[3]
          .androidIcon,
      androidNotificationFavoriteIcon,
    );
    expect(
      mediaSessionControls(playing: false, favorite: plain.favorite)[3]
          .androidIcon,
      androidNotificationFavoriteOutlineIcon,
    );
  });

  test('an open queue does not look idle to the media session', () {
    expect(
      mediaSessionProcessingState(
        ProcessingState.idle,
        queueOpen: true,
        stopped: false,
      ),
      AudioProcessingState.loading,
    );
    expect(
      mediaSessionProcessingState(
        ProcessingState.idle,
        queueOpen: true,
        stopped: true,
      ),
      AudioProcessingState.idle,
    );
    expect(
      mediaSessionProcessingState(
        ProcessingState.ready,
        queueOpen: true,
        stopped: false,
      ),
      AudioProcessingState.ready,
    );
    expect(
      mediaSessionProcessingState(
        ProcessingState.ready,
        queueOpen: true,
        stopped: false,
        notificationHidden: true,
      ),
      AudioProcessingState.idle,
    );
  });

  test('the notification icon is a monochrome drawable', () {
    expect(androidMediaNotificationIcon, 'drawable/ic_stat_music_note');
    final icon =
        File('android/app/src/main/res/drawable/ic_stat_music_note.xml');
    expect(icon.existsSync(), isTrue);
    final text = icon.readAsStringSync();
    expect(text, contains('#FFFFFFFF'));
    expect(text, isNot(contains('ic_launcher')));
  });

  test('release builds keep the notification icons', () {
    final keep = File('android/app/src/main/res/raw/keep.xml');
    expect(keep.existsSync(), isTrue);
    final text = keep.readAsStringSync();
    expect(text, contains('@drawable/ic_stat_music_note'));
    expect(text, contains('@$androidNotificationFavoriteIcon'));
    expect(text, contains('@$androidNotificationFavoriteOutlineIcon'));
    expect(text, contains('@$androidNotificationCloseIcon'));
    for (final icon in [
      androidNotificationFavoriteIcon,
      androidNotificationFavoriteOutlineIcon,
      androidNotificationCloseIcon,
    ]) {
      final file = File('android/app/src/main/res/$icon.xml');
      expect(file.existsSync(), isTrue, reason: icon);
      final drawable = file.readAsStringSync();
      expect(drawable, contains('#FFFFFFFF'), reason: icon);
    }
  });
}

MusicTrack _track({required bool favorite}) {
  return MusicTrack(
    id: 1,
    rootId: 1,
    source: 'disk',
    path: '/Music/a.mp3',
    folderPath: '/Music',
    name: 'a.mp3',
    size: 10,
    title: 'Song',
    artist: 'Artist',
    album: 'Album',
    favorite: favorite,
    playCount: 0,
    metadataPending: false,
  );
}
