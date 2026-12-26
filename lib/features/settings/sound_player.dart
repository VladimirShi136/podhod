import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'rest_sound.dart';

/// Проигрывает звуки внутри приложения (когда оно открыто): без уведомлений
/// в шторке. Один плеер на всё приложение: новый звук сразу заменяет
/// предыдущий, поэтому звуки не накладываются и не обрываются друг другом.
/// Если пакет изменит интерфейс, править нужно только этот файл.
class SoundPlayer {
  final AudioPlayer _player = AudioPlayer();
  bool _configured = false;
  int _generation = 0;

  Future<void> play(RestSound sound) =>
      _playAsset('sounds/rest/${sound.resource}.ogg');

  Future<void> playPageTurn() async {
    try {
      await _playAsset('sounds/page/page_turn_classic.wav');
    } catch (e, stackTrace) {
      debugPrint(
        'Не удалось воспроизвести звук перелистывания: $e\n$stackTrace',
      );
    }
  }

  Future<void> _playAsset(String assetPath) async {
    final mine = ++_generation;
    try {
      if (!_configured) {
        _configured = true;
        // Громкость уведомлений, музыка лишь на время приглушается.
        await _player.setAudioContext(
          AudioContext(
            android: AudioContextAndroid(
              usageType: AndroidUsageType.notification,
              contentType: AndroidContentType.sonification,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
          ),
        );
      }
      await _player.stop();
      if (mine != _generation) return; // за это время запустили другой звук
      await _player.play(AssetSource(assetPath));
    } catch (e, stackTrace) {
      debugPrint('Не удалось воспроизвести звук: $e\n$stackTrace');
      rethrow;
    }
  }

  Future<void> dispose() => _player.dispose();
}

final soundPlayerProvider = Provider<SoundPlayer>((ref) {
  final player = SoundPlayer();
  ref.onDispose(player.dispose);
  return player;
});
