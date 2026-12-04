package ru.pohib.playlistplayer.data

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Transaction
import kotlinx.coroutines.flow.Flow

@Dao
interface PlaylistDao {
    @Query("SELECT * FROM playlists WHERE isSinglesBucket = 1 LIMIT 1")
    suspend fun findSinglesBucket(): PlaylistEntity?

    @Query("SELECT * FROM playlists WHERE id = :playlistId LIMIT 1")
    suspend fun getPlaylist(playlistId: String): PlaylistEntity?

    @Query("SELECT * FROM playlists WHERE sourceUrl = :sourceUrl LIMIT 1")
    suspend fun findPlaylistBySourceUrl(sourceUrl: String): PlaylistEntity?

    @Query("SELECT * FROM playlists WHERE sourceUrl LIKE :sourcePattern LIMIT 1")
    suspend fun getPlaylistByAppleMusicId(sourcePattern: String): PlaylistEntity?

    @Query("SELECT * FROM playlists ORDER BY CASE WHEN id = '00000000-0000-0000-0000-00000000FA70' THEN 0 ELSE 1 END, isPinned DESC, sortOrder, title, id")
    fun observePlaylists(): Flow<List<PlaylistEntity>>

    @Query("SELECT * FROM playlists ORDER BY CASE WHEN id = '00000000-0000-0000-0000-00000000FA70' THEN 0 ELSE 1 END, isPinned DESC, sortOrder, title, id")
    suspend fun getAllPlaylists(): List<PlaylistEntity>

    @Query("UPDATE playlists SET sortOrder = :sortOrder WHERE id = :playlistId")
    suspend fun updatePlaylistOrder(playlistId: String, sortOrder: Int)

    @Query("SELECT * FROM tracks WHERE playlistId = :playlistId ORDER BY sortOrder, id")
    fun observeTracks(playlistId: String): Flow<List<TrackEntity>>

    @Query("SELECT * FROM tracks ORDER BY playlistId, sortOrder, id")
    fun observeAllTracks(): Flow<List<TrackEntity>>

    @Query("SELECT * FROM tracks WHERE playlistId = :playlistId ORDER BY sortOrder, id")
    suspend fun getTracks(playlistId: String): List<TrackEntity>

    @Query("SELECT * FROM tracks")
    suspend fun getAllTracks(): List<TrackEntity>

    @Query("SELECT * FROM tracks WHERE id = :trackId LIMIT 1")
    suspend fun getTrack(trackId: String): TrackEntity?

    @Query("SELECT * FROM tracks WHERE offlineDownload = 1")
    suspend fun getOfflineTracks(): List<TrackEntity>

    @Query("SELECT * FROM tracks WHERE yandexId = :yandexId LIMIT 1")
    suspend fun findTrackByYandexId(yandexId: String): TrackEntity?

    @Query("SELECT * FROM tracks WHERE vkAudioId = :audioId LIMIT 1")
    suspend fun findTrackByVkAudioId(audioId: String): TrackEntity?

    @Query("SELECT * FROM tracks WHERE appleMusicId = :appleMusicId LIMIT 1")
    suspend fun findTrackByAppleMusicId(appleMusicId: String): TrackEntity?

    @Query("SELECT * FROM tracks WHERE spotifyId = :spotifyId AND playlistId = :playlistId LIMIT 1")
    suspend fun findTrackBySpotifyId(spotifyId: String, playlistId: String): TrackEntity?

    @Query("SELECT COUNT(*) FROM tracks WHERE localUri = :uri AND id != :trackId")
    suspend fun countTracksUsingLocalUri(uri: String, trackId: String): Int

    @Query("SELECT COUNT(*) FROM tracks WHERE localFilename = :filename AND id != :trackId")
    suspend fun countTracksUsingLocalFilename(filename: String, trackId: String): Int

    @Query("SELECT COUNT(*) FROM tracks WHERE coverPath = :path AND id != :trackId")
    suspend fun countTracksUsingCoverPath(path: String, trackId: String): Int

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertPlaylist(playlist: PlaylistEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertTracks(tracks: List<TrackEntity>)

    @Query("DELETE FROM tracks WHERE id = :trackId")
    suspend fun deleteTrack(trackId: String)

    @Query("DELETE FROM tracks WHERE playlistId = :playlistId")
    suspend fun deleteTracks(playlistId: String)

    @Query("DELETE FROM playlists WHERE id = :playlistId")
    suspend fun deletePlaylist(playlistId: String)

    @Transaction
    suspend fun replacePlaylist(playlist: PlaylistEntity, tracks: List<TrackEntity>) {
        upsertPlaylist(playlist)
        deleteTracks(playlist.id)
        upsertTracks(tracks)
    }
}
