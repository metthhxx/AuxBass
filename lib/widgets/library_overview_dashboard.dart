import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../services/audio_player_handler.dart';
import '../services/paged_virtual_controller.dart';
import '../theme/app_theme.dart';
import 'scroll_aware_image.dart';
import 'skeleton_widgets.dart';
import 'track_action_sheet.dart';
import 'track_playing_builder.dart';
import 'track_tile.dart';

class LibraryOverviewDashboard extends StatelessWidget {
  final PagedVirtualController<Track> libraryVirtual;
  final PagedVirtualController<Album> albumsVirtual;
  final PagedVirtualController<Artist> artistsVirtual;
  final List<Playlist> playlists;
  final List<Track> historyTracks;
  final AudioPlayerHandler audioHandler;
  final VoidCallback onShuffleAll;
  final VoidCallback onOpenTracks;
  final VoidCallback onOpenPlaylists;
  final VoidCallback onOpenAlbums;
  final VoidCallback onOpenArtists;
  final VoidCallback onOpenHistory;
  final VoidCallback onCreatePlaylist;
  final void Function(Playlist playlist) onOpenPlaylist;
  final void Function(Album album) onOpenAlbum;
  final void Function(Artist artist) onOpenArtist;

  const LibraryOverviewDashboard({
    super.key,
    required this.libraryVirtual,
    required this.albumsVirtual,
    required this.artistsVirtual,
    required this.playlists,
    required this.historyTracks,
    required this.audioHandler,
    required this.onShuffleAll,
    required this.onOpenTracks,
    required this.onOpenPlaylists,
    required this.onOpenAlbums,
    required this.onOpenArtists,
    required this.onOpenHistory,
    required this.onCreatePlaylist,
    required this.onOpenPlaylist,
    required this.onOpenAlbum,
    required this.onOpenArtist,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        _buildTracksSection(),
        const SizedBox(height: 18),
        _buildPlaylistsSection(context),
        const SizedBox(height: 18),
        _buildArtistsSection(context),
        const SizedBox(height: 18),
        _buildAlbumsSection(context),
        if (historyTracks.isNotEmpty) ...[
          const SizedBox(height: 18),
          _buildHistorySection(),
        ],
      ],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    int? count,
    VoidCallback? onTapTitle,
    List<Widget> actions = const [],
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: onTapTitle,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  if (count != null && count > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.bg3,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }

  Widget _buildSeeAllButton(String label, VoidCallback onTap) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, size: 16, color: AppTheme.textSecondary),
        ],
      ),
    );
  }

  Widget _buildTracksSection() {
    return ListenableBuilder(
      listenable: libraryVirtual,
      builder: (context, _) {
        final total = libraryVirtual.total;
        final previewCount = total > 5 ? 5 : total;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: 'Все треки',
              count: total,
              onTapTitle: onOpenTracks,
              actions: [
                if (total > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: FilledButton.tonalIcon(
                      onPressed: onShuffleAll,
                      icon: const Icon(Icons.shuffle_rounded, size: 15),
                      label: const Text('Перемешать', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accent.withAlpha(38),
                        foregroundColor: AppTheme.accentLight,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                _buildSeeAllButton('Все', onOpenTracks),
              ],
            ),
            if (libraryVirtual.isInitialLoading && total == 0)
              Column(
                children: List.generate(5, (_) => const TrackSkeleton()),
              )
            else if (total == 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: Center(
                  child: Text(
                    'В вашей медиатеке пока нет треков',
                    style: TextStyle(color: AppTheme.textMuted),
                  ),
                ),
              )
            else ...[
              for (int i = 0; i < previewCount; i++)
                _buildPreviewTrackRow(i),
              if (total > 5)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onOpenTracks,
                      icon: const Icon(Icons.queue_music_rounded, size: 18),
                      label: Text('Показать все треки ($total)'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textPrimary,
                        side: const BorderSide(color: AppTheme.bg4),
                        backgroundColor: AppTheme.bg2,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPreviewTrackRow(int index) {
    final track = libraryVirtual.itemAt(index);
    if (track == null) return const TrackSkeleton();
    return TrackPlayingBuilder(
      currentTrack: audioHandler.currentTrackNotifier,
      trackId: track.id,
      builder: (context, isPlaying) => TrackTile(
        track: track,
        isPlaying: isPlaying,
        audioHandler: audioHandler,
        onTap: () {
          final loaded = libraryVirtual.loadedItems;
          final idx = loaded.indexWhere((t) => t.id == track.id);
          audioHandler.playTrackList(loaded, idx >= 0 ? idx : 0);
        },
      ),
    );
  }

  Widget _buildPlaylistsSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'Плейлисты',
          count: playlists.length,
          onTapTitle: onOpenPlaylists,
          actions: [
            IconButton(
              onPressed: onCreatePlaylist,
              icon: const Icon(Icons.add_rounded, size: 20, color: AppTheme.accentLight),
              visualDensity: VisualDensity.compact,
              tooltip: 'Создать плейлист',
            ),
            if (playlists.isNotEmpty) _buildSeeAllButton('Все', onOpenPlaylists),
          ],
        ),
        if (playlists.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              onTap: onCreatePlaylist,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.bg2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.bg4),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.add_circle_outline_rounded, color: AppTheme.accentLight),
                    SizedBox(width: 12),
                    Text(
                      'Создать первый плейлист',
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 180,
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: playlists.length > 10 ? 10 : playlists.length,
              itemBuilder: (context, idx) {
                final pl = playlists[idx];
                return GestureDetector(
                  onTap: () => onOpenPlaylist(pl),
                  onLongPress: () {
                    HapticFeedback.mediumImpact();
                    TrackActionSheet.showForPlaylist(
                      context,
                      playlist: pl,
                      audioHandler: audioHandler,
                    );
                  },
                  child: Container(
                    width: 132,
                    margin: const EdgeInsets.only(right: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: 132,
                            height: 132,
                            child: pl.fullCoverUrl != null
                                ? ScrollAwareImage(
                                    imageUrl: pl.fullCoverUrl!,
                                    memCacheWidth: 260,
                                    memCacheHeight: 260,
                                    fit: BoxFit.cover,
                                    placeholder: Container(
                                      color: AppTheme.bg2,
                                      child: const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight, size: 34),
                                    ),
                                    errorWidget: Container(
                                      color: AppTheme.bg2,
                                      child: const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight, size: 34),
                                    ),
                                  )
                                : Container(
                                    color: AppTheme.bg2,
                                    child: const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight, size: 34),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.textPrimary),
                        ),
                        Text(
                          '${pl.trackCount} треков',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildArtistsSection(BuildContext context) {
    return ListenableBuilder(
      listenable: artistsVirtual,
      builder: (context, _) {
        final total = artistsVirtual.total;
        if (artistsVirtual.isInitialLoading && total == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader(title: 'Артисты'),
              SizedBox(
                height: 152,
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: 5,
                  itemBuilder: (_, __) => _buildHorizontalCircleSkeleton(),
                ),
              ),
            ],
          );
        }

        if (total == 0) return const SizedBox.shrink();

        final count = total > 10 ? 10 : total;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: 'Артисты',
              count: total,
              onTapTitle: onOpenArtists,
              actions: [_buildSeeAllButton('Все', onOpenArtists)],
            ),
            SizedBox(
              height: 156,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: count,
                itemBuilder: (context, idx) {
                  final art = artistsVirtual.itemAt(idx);
                  if (art == null) return _buildHorizontalCircleSkeleton();
                  return GestureDetector(
                    onTap: () => onOpenArtist(art),
                    onLongPress: () {
                      HapticFeedback.mediumImpact();
                      TrackActionSheet.showForArtist(
                        context,
                        artistName: art.name,
                        audioHandler: audioHandler,
                      );
                    },
                    child: Container(
                      width: 108,
                      margin: const EdgeInsets.only(right: 12),
                      child: Column(
                        children: [
                          ClipOval(
                            child: SizedBox(
                              width: 104,
                              height: 104,
                              child: art.imageUrl != null
                                  ? ScrollAwareImage(
                                      imageUrl: art.imageUrl!,
                                      memCacheWidth: 220,
                                      memCacheHeight: 220,
                                      fit: BoxFit.cover,
                                      placeholder: Container(
                                        color: AppTheme.bg2,
                                        child: const Icon(Icons.person_rounded, color: AppTheme.textMuted, size: 36),
                                      ),
                                      errorWidget: Container(
                                        color: AppTheme.bg2,
                                        child: const Icon(Icons.person_rounded, color: AppTheme.textMuted, size: 36),
                                      ),
                                    )
                                  : Container(
                                      color: AppTheme.bg2,
                                      child: const Icon(Icons.person_rounded, color: AppTheme.textMuted, size: 36),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            art.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.textPrimary),
                          ),
                          Text(
                            '${art.trackCount} треков',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAlbumsSection(BuildContext context) {
    return ListenableBuilder(
      listenable: albumsVirtual,
      builder: (context, _) {
        final total = albumsVirtual.total;
        if (albumsVirtual.isInitialLoading && total == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader(title: 'Альбомы'),
              SizedBox(
                height: 180,
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: 5,
                  itemBuilder: (_, __) => _buildHorizontalCardSkeleton(),
                ),
              ),
            ],
          );
        }

        if (total == 0) return const SizedBox.shrink();

        final count = total > 10 ? 10 : total;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: 'Альбомы',
              count: total,
              onTapTitle: onOpenAlbums,
              actions: [_buildSeeAllButton('Все', onOpenAlbums)],
            ),
            SizedBox(
              height: 180,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: count,
                itemBuilder: (context, idx) {
                  final alb = albumsVirtual.itemAt(idx);
                  if (alb == null) return _buildHorizontalCardSkeleton();
                  return GestureDetector(
                    onTap: () => onOpenAlbum(alb),
                    onLongPress: () {
                      HapticFeedback.mediumImpact();
                      TrackActionSheet.showForAlbum(
                        context,
                        album: alb,
                        audioHandler: audioHandler,
                      );
                    },
                    child: Container(
                      width: 132,
                      margin: const EdgeInsets.only(right: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(
                              width: 132,
                              height: 132,
                              child: alb.coverUrl != null
                                  ? ScrollAwareImage(
                                      imageUrl: alb.coverUrl!,
                                      memCacheWidth: 260,
                                      memCacheHeight: 260,
                                      fit: BoxFit.cover,
                                      placeholder: Container(
                                        color: AppTheme.bg2,
                                        child: const Icon(Icons.album_rounded, color: AppTheme.textMuted, size: 36),
                                      ),
                                      errorWidget: Container(
                                        color: AppTheme.bg2,
                                        child: const Icon(Icons.album_rounded, color: AppTheme.textMuted, size: 36),
                                      ),
                                    )
                                  : Container(
                                      color: AppTheme.bg2,
                                      child: const Icon(Icons.album_rounded, color: AppTheme.textMuted, size: 36),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            alb.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.textPrimary),
                          ),
                          Text(
                            alb.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHistorySection() {
    final count = historyTracks.length > 10 ? 10 : historyTracks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'История',
          count: historyTracks.length,
          onTapTitle: onOpenHistory,
          actions: [_buildSeeAllButton('Все', onOpenHistory)],
        ),
        SizedBox(
          height: 176,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: count,
            itemBuilder: (context, idx) {
              final tr = historyTracks[idx];
              return GestureDetector(
                onTap: () => audioHandler.playTrackList(historyTracks, idx),
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  TrackActionSheet.show(
                    context,
                    track: tr,
                    audioHandler: audioHandler,
                  );
                },
                child: Container(
                  width: 126,
                  margin: const EdgeInsets.only(right: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 126,
                          height: 126,
                          child: tr.fullCoverUrl != null
                              ? ScrollAwareImage(
                                  imageUrl: tr.fullCoverUrl!,
                                  memCacheWidth: 250,
                                  memCacheHeight: 250,
                                  fit: BoxFit.cover,
                                  placeholder: Container(
                                    color: AppTheme.bg2,
                                    child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted, size: 32),
                                  ),
                                  errorWidget: Container(
                                    color: AppTheme.bg2,
                                    child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted, size: 32),
                                  ),
                                )
                              : Container(
                                  color: AppTheme.bg2,
                                  child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted, size: 32),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppTheme.textPrimary),
                      ),
                      Text(
                        tr.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHorizontalCardSkeleton() {
    return SkeletonPulse(
      child: Container(
        width: 132,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                color: AppTheme.bg3,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 12,
              width: 96,
              decoration: BoxDecoration(
                color: AppTheme.bg3,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 5),
            Container(
              height: 10,
              width: 68,
              decoration: BoxDecoration(
                color: AppTheme.bg2,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHorizontalCircleSkeleton() {
    return SkeletonPulse(
      child: Container(
        width: 108,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: const BoxDecoration(
                color: AppTheme.bg3,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 12,
              width: 78,
              decoration: BoxDecoration(
                color: AppTheme.bg3,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
