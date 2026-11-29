package ru.pohib.playlistplayer

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import ru.pohib.playlistplayer.data.AppDatabase
import ru.pohib.playlistplayer.data.LibraryRepository
import ru.pohib.playlistplayer.data.PlaylistEntity

private val Night = Color(0xFF101020)
private val Panel = Color(0xFF242541)
private val Pink = Color(0xFFFF4EAA)
private val Violet = Color(0xFF9B5CFF)

class MainActivity : ComponentActivity() {
    private lateinit var repository: LibraryRepository
    private val dao by lazy { AppDatabase.get(this).playlistDao() }
    private var importMessage by mutableStateOf<String?>(null)

    private val audioPicker = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNullOrEmpty()) {
            importMessage = "Файлы не выбраны"
        } else {
            lifecycleScope.launch {
                val result = repository.importAudio(uris)
                importMessage = importSummary(result.playlists, result.tracks, result.failures)
            }
        }
    }

    private val folderPicker = registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri == null) {
            importMessage = "Папка не выбрана"
        } else {
            runCatching {
                contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
            lifecycleScope.launch {
                val result = repository.importFolder(uri)
                importMessage = importSummary(result.playlists, result.tracks, result.failures)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        repository = LibraryRepository(this, dao)
        setContent {
            PlaylistPlayerApp(
                playlists = dao.observePlaylists(),
                importMessage = importMessage,
                onPickAudio = { audioPicker.launch(arrayOf("audio/*")) },
                onPickFolder = { folderPicker.launch(null) }
            )
        }
    }

    private fun importSummary(playlists: Int, tracks: Int, failures: List<String>): String =
        buildString {
            append("Добавлено треков: $tracks")
            if (playlists > 0) append(" · плейлистов: $playlists")
            if (failures.isNotEmpty()) append("\nОшибки: ").append(failures.joinToString("\n"))
            if (tracks == 0 && failures.isEmpty()) append("\nАудиофайлы не найдены.")
        }
}

@Composable
private fun PlaylistPlayerApp(
    playlists: Flow<List<PlaylistEntity>>,
    importMessage: String?,
    onPickAudio: () -> Unit,
    onPickFolder: () -> Unit
) {
    var selected by remember { mutableIntStateOf(0) }
    val library by playlists.collectAsState(initial = emptyList())
    MaterialTheme {
        Scaffold(
            containerColor = Night,
            bottomBar = {
                NavigationBar(containerColor = Panel) {
                    NavigationBarItem(selected == 0, { selected = 0 }, icon = { Icon(Icons.Default.LibraryMusic, null) }, label = { Text("Библиотека") })
                    NavigationBarItem(selected == 1, { selected = 1 }, icon = { Icon(Icons.Default.Settings, null) }, label = { Text("Настройки") })
                }
            }
        ) { padding ->
            Column(Modifier.fillMaxSize().padding(padding).padding(horizontal = 18.dp)) {
                Row(Modifier.fillMaxWidth().padding(top = 22.dp, bottom = 18.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Playlist Player", color = Color.White, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                        Text("VK · Яндекс Музыка · Локальная библиотека", color = Color.LightGray)
                    }
                    IconButton(onClick = {}) { Icon(Icons.Default.MoreHoriz, null, tint = Color.White) }
                }
                if (selected == 0) {
                    LibraryScreen(library, importMessage, onPickAudio, onPickFolder)
                } else {
                    SettingsPlaceholder()
                }
                Spacer(Modifier.weight(1f))
                MiniPlayerPlaceholder()
            }
        }
    }
}

@Composable
private fun LibraryScreen(
    playlists: List<PlaylistEntity>,
    importMessage: String?,
    onPickAudio: () -> Unit,
    onPickFolder: () -> Unit
) {
    if (playlists.isEmpty()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(26.dp)) {
                Column(Modifier.fillMaxWidth().padding(22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.padding(12.dp).clip(RoundedCornerShape(32.dp)).background(Brush.linearGradient(listOf(Pink, Violet))).padding(30.dp)) {
                        Icon(Icons.Default.LibraryMusic, null, tint = Color.White)
                    }
                    Text("Твоя музыка начинается здесь", color = Color.White, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text("Импортируй плейлист VK или Яндекс Музыки либо добавь аудиофайлы с устройства.", color = Color.LightGray)
                    Spacer(Modifier.height(14.dp))
                    Button(onClick = onPickAudio) { Text("Добавить аудиофайлы") }
                    Button(onClick = {}) { Text("Импортировать по ссылке") }
                    Button(onClick = onPickFolder) { Text("Импортировать папку") }
                    importMessage?.let { Text(it, color = if (it.startsWith("Добавлено")) Color(0xFF8BE0B0) else Pink) }
                }
            }
        }
    } else {
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(playlists, key = { it.id }) { playlist ->
                Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(18.dp)) {
                    Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.LibraryMusic, null, tint = Pink)
                        Text(playlist.title, Modifier.weight(1f).padding(horizontal = 12.dp), color = Color.White, fontWeight = FontWeight.SemiBold)
                        IconButton(onClick = {}) { Icon(Icons.Default.MoreHoriz, null, tint = Color.LightGray) }
                    }
                }
            }
        }
        importMessage?.let { Text(it, color = Color.LightGray, modifier = Modifier.padding(vertical = 8.dp)) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = onPickAudio) { Text("Добавить аудио") }
            Button(onClick = onPickFolder) { Text("Импорт папки") }
        }
    }
}

@Composable
private fun SettingsPlaceholder() {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Настройки", color = Color.White, style = MaterialTheme.typography.headlineSmall)
        Text("Эквалайзер, спектр, офлайн, подключение сервисов — перенос в процессе.", color = Color.LightGray)
    }
}

@Composable
private fun MiniPlayerPlaceholder() {
    val transition = rememberInfiniteTransition(label = "mini-spectrum")
    val phase by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(1100, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "phase")
    Surface(color = Panel, shape = RoundedCornerShape(22.dp), modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp)) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.clip(RoundedCornerShape(12.dp)).background(Brush.linearGradient(listOf(Pink, Violet))).padding(14.dp)) {
                Icon(Icons.Default.FavoriteBorder, null, tint = Color.White)
            }
            Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                Text("Playlist Player", color = Color.White, fontWeight = FontWeight.SemiBold)
                Text("Локальная библиотека и фоновый плеер", color = Color.LightGray, style = MaterialTheme.typography.bodySmall)
                Spacer(Modifier.height(4.dp))
                Box(Modifier.fillMaxWidth().height(3.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.12f))) {
                    Box(Modifier.fillMaxWidth(phase).height(3.dp).background(Brush.horizontalGradient(listOf(Pink, Violet))))
                }
            }
            IconButton(onClick = {}) { Icon(Icons.Default.PlayArrow, null, tint = Color.White) }
        }
    }
}
