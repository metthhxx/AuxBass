import 'package:flutter_test/flutter_test.dart';

import 'package:aux_player/models/album.dart';
import 'package:aux_player/models/artist.dart';
import 'package:aux_player/models/global_user.dart';
import 'package:aux_player/models/music_tag.dart';
import 'package:aux_player/models/paged_albums.dart';
import 'package:aux_player/models/playlist.dart';
import 'package:aux_player/models/track.dart';
import 'package:aux_player/models/user.dart';

/// G6: тесты моделей — толерантный разбор (D6) и вычисляемые поля.
void main() {
  group('Track.fromJson', () {
    test('разбирает полный ответ бэкенда', () {
      final t = Track.fromJson({
        'id': 7,
        'title': 'Phonk Drive',
        'artist': 'MC Pluck',
        'duration': 187,
        'cover_url': '/api/images/abc',
        'album_name': 'Night Ride',
        'file_name': 'phonk.mp3',
        'telegram_file_id': 'AgACAgIAAxkBAAI',
        'play_count': 1234,
        'is_liked': true,
      });

      expect(t.id, 7);
      expect(t.title, 'Phonk Drive');
      expect(t.artist, 'MC Pluck');
      expect(t.duration, 187);
      expect(t.albumName, 'Night Ride');
      expect(t.telegramFileId, 'AgACAgIAAxkBAAI');
      expect(t.playCount, 1234);
      expect(t.isLiked, isTrue);
    });

    test('строковые id/duration не роняют разбор', () {
      final t = Track.fromJson({
        'id': '7',
        'title': 'X',
        'artist': 'Y',
        'duration': '187',
        'play_count': '42',
      });

      expect(t.id, 7);
      expect(t.duration, 187);
      expect(t.playCount, 42);
    });

    test('отсутствующие поля дают безопасные значения', () {
      final t = Track.fromJson(<String, dynamic>{});

      expect(t.id, 0);
      expect(t.title, 'Без названия');
      expect(t.artist, 'Неизвестный исполнитель');
      expect(t.duration, 0);
      expect(t.isLiked, isFalse);
    });

    test('title берётся из file_name, если title пуст', () {
      final t = Track.fromJson({'file_name': 'track.mp3'});
      expect(t.title, 'track.mp3');
    });

    test('вложенный album отдаёт name и cover_url', () {
      final t = Track.fromJson({
        'id': 1,
        'title': 'A',
        'artist': 'B',
        'album': {'name': 'Album X', 'cover_url': '/api/images/z'},
      });

      expect(t.albumName, 'Album X');
      expect(t.coverUrl, '/api/images/z');
    });

    test('playCount из альтернативных ключей', () {
      expect(Track.fromJson({'plays': 5}).playCount, 5);
      expect(Track.fromJson({'playCount': 6}).playCount, 6);
    });
  });

  group('Track вычисляемые поля', () {
    Track make({int duration = 0, int playCount = 0, String? cover}) => Track(
          id: 1,
          title: 't',
          artist: 'a',
          duration: duration,
          playCount: playCount,
          coverUrl: cover,
        );

    test('formattedDuration', () {
      expect(make(duration: 0).formattedDuration, '00:00');
      expect(make(duration: 9).formattedDuration, '00:09');
      expect(make(duration: 65).formattedDuration, '01:05');
      expect(make(duration: 3600).formattedDuration, '60:00');
    });

    test('formattedPlayCount', () {
      expect(make(playCount: 0).formattedPlayCount, '0');
      expect(make(playCount: 999).formattedPlayCount, '999');
      expect(make(playCount: 1000).formattedPlayCount, '1.0k');
      expect(make(playCount: 15000).formattedPlayCount, '15k');
      expect(make(playCount: 2000000).formattedPlayCount, '2.0M');
    });

    test('fullCoverUrl: относительный путь → абсолютный', () {
      expect(make(cover: '/api/images/x').fullCoverUrl,
          'https://aux.ganj4craft.ru/api/images/x');
    });

    test('fullCoverUrl: свой домен не проксируется', () {
      expect(
        make(cover: 'https://aux.ganj4craft.ru/api/images/x').fullCoverUrl,
        'https://aux.ganj4craft.ru/api/images/x',
      );
    });

    test('fullCoverUrl: внешний URL идёт через прокси', () {
      final url = make(cover: 'https://i.scdn.co/image/abc').fullCoverUrl;
      expect(url, startsWith('https://aux.ganj4craft.ru/api/images/proxy?url='));
    });

    test('fullCoverUrl: пустое значение → null', () {
      expect(make(cover: null).fullCoverUrl, isNull);
      expect(make(cover: '').fullCoverUrl, isNull);
      expect(make(cover: 'null').fullCoverUrl, isNull);
    });

    test('toJson/fromJson — round-trip', () {
      final original = Track(
        id: 3,
        title: 'T',
        artist: 'A',
        duration: 100,
        coverUrl: '/c',
        albumName: 'Al',
        fileName: 'f.mp3',
        telegramFileId: 'tg',
        playCount: 9,
        isLiked: true,
      );
      final restored = Track.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.title, original.title);
      expect(restored.artist, original.artist);
      expect(restored.duration, original.duration);
      expect(restored.coverUrl, original.coverUrl);
      expect(restored.albumName, original.albumName);
      expect(restored.telegramFileId, original.telegramFileId);
      expect(restored.playCount, original.playCount);
      expect(restored.isLiked, original.isLiked);
    });
  });

  group('Playlist.fromJson', () {
    test('полный ответ', () {
      final p = Playlist.fromJson({
        'id': 5,
        'name': 'My Mix',
        'cover_url': '/c',
        'track_count': 12,
        'description': 'desc',
      });
      expect(p.id, 5);
      expect(p.name, 'My Mix');
      expect(p.trackCount, 12);
      expect(p.description, 'desc');
    });

    test('пустой ответ не бросает', () {
      final p = Playlist.fromJson(<String, dynamic>{});
      expect(p.id, 0);
      expect(p.name, 'Без названия');
      expect(p.trackCount, 0);
    });
  });

  group('User.fromJson', () {
    test('альтернативные ключи аватара', () {
      expect(User.fromJson({'avatar_url': 'a'}).avatarUrl, 'a');
      expect(User.fromJson({'avatarUrl': 'b'}).avatarUrl, 'b');
      expect(User.fromJson({'avatar': 'c'}).avatarUrl, 'c');
    });

    test('строковый id', () {
      expect(User.fromJson({'id': '77'}).id, 77);
    });
  });

  group('GlobalUser.fromJson', () {
    test('displayName fallback на username', () {
      expect(GlobalUser.fromJson({'id': 1, 'username': 'neo'}).displayName, 'neo');
    });

    test('displayName fallback на User #id', () {
      expect(GlobalUser.fromJson({'id': 9}).displayName, 'User #9');
    });
  });

  group('Artist.fromJson', () {
    test('trackCount по умолчанию = длина списка треков', () {
      final a = Artist.fromJson({
        'name': 'A',
        'tracks': [
          {'id': 1, 'title': 't1', 'artist': 'A', 'duration': 1},
          {'id': 2, 'title': 't2', 'artist': 'A', 'duration': 1},
        ],
      });
      expect(a.trackCount, 2);
    });

    test('имя из поля artist, если name нет', () {
      expect(Artist.fromJson({'artist': 'X'}).name, 'X');
    });
  });

  group('Album.fromJson', () {
    test('totalTracks по умолчанию = trackCount', () {
      final a = Album.fromJson({'id': 1, 'title': 'T', 'track_count': 4});
      expect(a.trackCount, 4);
      expect(a.totalTracks, 4);
    });

    test('title из name, artist из artist_name', () {
      final a = Album.fromJson({'id': 1, 'name': 'N', 'artist_name': 'AR'});
      expect(a.title, 'N');
      expect(a.artist, 'AR');
    });
  });

  group('MusicTag.fromJson', () {
    test('объект с name/count', () {
      final t = MusicTag.fromJson({'name': 'phonk', 'count': 12});
      expect(t.name, 'phonk');
      expect(t.count, 12);
    });

    test('альтернативные ключи', () {
      final t = MusicTag.fromJson({'tag': 'dnb', 'track_count': 3});
      expect(t.name, 'dnb');
      expect(t.count, 3);
    });
  });

  group('PagedAlbums', () {
    test('hasMore и nextOffset работают корректно', () {
      final page = PagedAlbums(
        total: 120,
        offset: 50,
        limit: 50,
        items: List.generate(
          50,
          (i) => Album(id: i, title: 'Album $i', artist: 'Artist $i'),
        ),
      );
      expect(page.hasMore, isTrue);
      expect(page.nextOffset, 100);
      expect(PagedAlbums.empty.hasMore, isFalse);
      expect(PagedAlbums.empty.nextOffset, 0);
    });
  });
}
