import 'dart:math';

import '../api/models.dart';
import '../library/library_models.dart';

/// 1-based position in the current queue, for example `2/803`.
///
/// [index] is 0-based. The total is the queue length, not an album track number.
String formatQueueIndex(int index, int total) {
  if (total <= 0 || index < 0 || index >= total) return '0/0';
  return '${index + 1}/$total';
}

/// True when [position] has reached at least half of [duration].
bool listenReachedHalf(Duration position, Duration duration) {
  if (duration <= Duration.zero || position.isNegative) return false;
  return position.inMicroseconds * 2 >= duration.inMicroseconds;
}

/// Counts a listen once per play. A new [trackId] starts a new play.
class ListenGate {
  int? _trackId;
  bool _counted = false;

  /// Returns true only on the update that first crosses halfway.
  bool shouldCount({
    required int trackId,
    required Duration position,
    required Duration duration,
  }) {
    if (_trackId != trackId) {
      _trackId = trackId;
      _counted = false;
    }
    if (_counted || !listenReachedHalf(position, duration)) return false;
    _counted = true;
    return true;
  }
}

/// `44.1 kHz 320 kbps mp3`. Missing pieces are left out.
String formatAudioQuality({
  int? sampleRate,
  int? bitrate,
  String? codec,
}) {
  final parts = <String>[];
  if (sampleRate != null && sampleRate > 0) {
    parts.add('${formatSampleRateKhz(sampleRate)} kHz');
  }
  if (bitrate != null && bitrate > 0) {
    parts.add('${formatBitrateKbps(bitrate)} kbps');
  }
  final format = codec?.trim().toLowerCase();
  if (format != null && format.isNotEmpty) parts.add(format);
  return parts.join(' ');
}

/// Hertz as a kHz number without the unit. `44100` is `44.1`, `48000` is `48`.
String formatSampleRateKhz(int hz) {
  if (hz % 1000 == 0) return '${hz ~/ 1000}';
  final tenths = (hz / 100).round();
  final whole = tenths ~/ 10;
  final fraction = tenths.abs() % 10;
  if (fraction == 0) return '$whole';
  return '$whole.$fraction';
}

/// Bits per second become kbps. Values under 1000 are already kbps.
int formatBitrateKbps(int bitrate) {
  if (bitrate >= 1000) return (bitrate / 1000).round();
  return bitrate;
}

/// `m:ss` or `h:mm:ss`.
String formatPlaybackClock(Duration duration) {
  final clamped = duration.isNegative ? Duration.zero : duration;
  final total = clamped.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final secondText = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final minuteText = minutes.toString().padLeft(2, '0');
    return '$hours:$minuteText:$secondText';
  }
  return '$minutes:$secondText';
}

bool trackMatches(MusicTrack track, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return track.title.toLowerCase().contains(needle) ||
      track.artist.toLowerCase().contains(needle) ||
      track.album.toLowerCase().contains(needle);
}

List<MusicTrack> filterTracks(List<MusicTrack> tracks, String query) {
  if (query.trim().isEmpty) return List<MusicTrack>.of(tracks);
  return [
    for (final track in tracks)
      if (trackMatches(track, query)) track,
  ];
}

/// Track number ascending, missing numbers last, then title.
int compareAlbumTracks(MusicTrack a, MusicTrack b) {
  final aNumber = a.trackNumber;
  final bNumber = b.trackNumber;
  if (aNumber == null && bNumber != null) return 1;
  if (aNumber != null && bNumber == null) return -1;
  if (aNumber != null && bNumber != null && aNumber != bNumber) {
    return aNumber.compareTo(bNumber);
  }
  return naturalCompare(a.title, b.title);
}

int compareArtists(MusicArtistGroup a, MusicArtistGroup b) =>
    naturalCompare(a.artist, b.artist);

int compareAlbumGroups(MusicAlbumGroup a, MusicAlbumGroup b) {
  final byAlbum = naturalCompare(a.album, b.album);
  if (byAlbum != 0) return byAlbum;
  return naturalCompare(a.artist, b.artist);
}

List<MusicTrack> playbackQueue(
  List<MusicTrack> tracks, {
  required bool shuffle,
  Random? random,
}) {
  final copy = List<MusicTrack>.of(tracks);
  if (shuffle && copy.length > 1) copy.shuffle(random ?? Random());
  return copy;
}
