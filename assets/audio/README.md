# Áudio do River Raid

Seleção de 15 efeitos da coleção **The Essential Retro Video Game Sound Effects Collection [512 sounds]**, de Juhani Junkala (SubspaceAudio), publicada sob CC0 1.0.

Os arquivos definitivos são cópias WAV sem conversão, normalização ou compressão. Todos permanecem PCM mono, 16-bit, 44,1 kHz. A repetição do motor é configurada em tempo de execução pelo `AudioManager`; os demais arquivos são one-shots, com repetição cadenciada por lógica quando aplicável.

| Evento | Nome original | Arquivo definitivo | Volume do efeito | Repetição | Tratamento |
|---|---|---|---:|---|---|
| Disparo criado | `sfx_wpn_laser2.wav` | `sfx/shoot.wav` | 35% | Não | Pitch aleatório discreto, 0,97–1,03 |
| Motor do jogador | `sfx_vehicle_plainloop.wav` | `ambience/engine.wav` | 100% no bus Engine | Loop contínuo | Loop nativo; pitch 0,75–1,35 e fade-in |
| Explosão de inimigo | `sfx_exp_short_hard10.wav` | `sfx/enemy_explosion.wav` | 55% | Não | Pitch 0,96/1,00/1,04 conforme tipo |
| Explosão do jogador | `sfx_exp_short_hard5.wav` | `sfx/player_explosion.wav` | 80% | Não | Sem alteração do arquivo |
| Explosão da ponte | `sfx_exp_medium3.wav` | `sfx/bridge_explosion.wav` | 85% | Não | Sem alteração do arquivo |
| Explosão do posto | `sfx_exp_short_hard13.wav` | `sfx/fuel_explosion.wav` | 65% | Não | Sem alteração do arquivo |
| Reabastecimento efetivo | `sfx_sounds_Blip5.wav` | `sfx/refuel.wav` | 28% | A cada 0,22 s | Pitch 0,98–1,08 conforme o tanque |
| Combustível baixo | `sfx_lowhealth_alarmloop5.wav` | `sfx/low_fuel.wav` | 55% | A cada 2,0 s | Reproduzido como one-shot |
| Combustível crítico | `sfx_alarm_loop5.wav` | `sfx/critical_fuel.wav` | 78% | A cada 0,8 s | Reproduzido como one-shot exclusivo |
| Checkpoint | `sfx_sounds_powerup1.wav` | `sfx/checkpoint.wav` | 65% | Não | Sincronizado ao banner |
| Vida extra | `sfx_sounds_powerup2.wav` | `sfx/extra_life.wav` | 70% | Não | Sincronizado ao banner |
| Novo recorde | `sfx_sounds_fanfare1.wav` | `sfx/high_score.wav` | 70% | Uma vez por partida | Sincronizado ao banner |
| Game Over | `sfx_sounds_negative1.wav` | `sfx/game_over.wav` | 85% | Uma vez | Atraso lógico de 0,25 s após a explosão |
| Navegação de menu | `sfx_menu_move3.wav` | `ui/menu_move.wav` | 55% | Por mudança efetiva | Deduplicação hover/foco em 120 ms |
| Confirmação de menu | `sfx_menu_select1.wav` | `ui/menu_confirm.wav` | 70% | Por ativação | Player exclusivo de UI |

## Barramentos

Volumes iniciais lineares, convertidos para decibéis pela Godot:

- Master: 80% (`-1,9382 dB`), com limiter de segurança.
- SFX: 70% (`-3,0980 dB`).
- Engine: 15% (`-16,4782 dB`).
- Alerts: 60% (`-4,4370 dB`).
- UI: 50% (`-6,0206 dB`).
- Music: 40% (`-7,9588 dB`), reservado; nenhuma música de gameplay foi adicionada.

As preferências de volume e mute são persistidas em `user://river_raid_audio.cfg`.

## Licença e origem

- Autor: Juhani Junkala (SubspaceAudio).
- Coleção: The Essential Retro Video Game Sound Effects Collection [512 sounds].
- Fonte: https://opengameart.org/content/512-sound-effects-8-bit-style
- Licença declarada na fonte: CC0 1.0 Universal.
- Texto legal: https://creativecommons.org/publicdomain/zero/1.0/legalcode

O pacote copiado para o projeto continha os 512 WAV e seus metadados de importação, mas não continha o `INFO.txt` original mencionado na distribuição. A constatação e os dados verificáveis de origem/licença foram preservados em `licenses/INFO.txt`; esse arquivo não se apresenta como uma cópia literal do documento ausente.

## Redução do pacote

- Estado recebido: 512 WAV, 27.439.804 bytes incluindo `.import`.
- Estado final de áudio: 15 WAV selecionados e 15 `.import`.
- Arquivos WAV retirados do projeto: 497.
- Nenhum arquivo adicional foi necessário e nenhum som selecionado foi substituído.
