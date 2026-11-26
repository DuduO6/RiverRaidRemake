# River Raid Remake

Uma recriação moderna do clássico jogo de combate aéreo, desenvolvida em Godot 4 com visual pixel art, rio procedural e suporte a tela cheia adaptativa.

![Tela inicial do River Raid Remake](docs/images/main_menu_preview.png)

## Sobre o jogo

Em **River Raid Remake**, o jogador pilota um avião sobre um rio em constante movimento. O objetivo é avançar o máximo possível, destruir alvos, atravessar pontes e administrar o combustível enquanto desvia das margens, ilhas e unidades inimigas.

O formato do rio é gerado proceduralmente, criando curvas, estreitamentos e trechos largos diferentes a cada partida. A velocidade de voo pode ser controlada durante o percurso e influencia tanto a rolagem do cenário quanto o som do motor.

## Recursos implementados

- Rio procedural contínuo com margens, curvas, ilhas e pontes destrutíveis.
- Avião com movimentação horizontal, aceleração, desaceleração e disparos.
- Barcos, helicópteros e aviões inimigos.
- Sistema de combustível e postos de reabastecimento.
- Colisões, explosões, destruição e renascimento seguro.
- Pontuação, recorde persistente, vidas e dificuldade progressiva.
- Checkpoints e retomada do progresso após colisões.
- HUD compacto com pontuação, recorde, vidas, nível e combustível.
- Menu inicial, tela de configurações e Game Over.
- Volumes independentes para disparos, motor e alertas, com persistência e mute.
- Efeitos sonoros, motor com pitch variável e feedback de clique nos botões.
- Interface responsiva em tela cheia, preservando proporções em diferentes resoluções.

## Controles

| Ação | Teclas |
| --- | --- |
| Mover para a esquerda | `A` ou `←` |
| Mover para a direita | `D` ou `→` |
| Acelerar | `W` ou `↑` |
| Desacelerar | `S` ou `↓` |
| Disparar | `Espaço` |
| Alternar tela cheia | `F11` |
| Sair da tela cheia | `Esc` |

Os menus podem ser utilizados com mouse, setas direcionais, `Tab`, `Enter`, `Espaço` e `Esc`.

## Tecnologias

- Godot 4.7.2.
- GDScript tipado.
- Renderizador Compatibility.
- Resolução lógica de referência: 1600 × 900.
- Elementos visuais construídos com recursos nativos 2D e sprites processados localmente.
- Sem plugins ou dependências externas em runtime.

## Como executar

Abra a pasta do projeto na Godot 4.7.2 e execute o projeto com `F5`, ou utilize a instalação Flatpak:

```bash
flatpak run org.godotengine.Godot --path .
```

O jogo inicia em tela cheia. Use `F11` para alternar para o modo janela.

## Estrutura principal

```text
assets/       Imagens, fontes, áudio e recursos processados
scenes/       Cenas reutilizáveis e cenas principais
scripts/      Lógica de gameplay, interface e áudio
shaders/      Animação da água e espuma das margens
tests/        Validadores automatizados e capturas gráficas
themes/       Tema visual da interface
```

## Validação

O projeto possui testes headless para gameplay, geração procedural, colisões, áudio, menus, persistência e responsividade. Um validador pode ser executado com:

```bash
flatpak run org.godotengine.Godot \
  --headless --audio-driver Dummy --path . \
  --script res://tests/menu_validation.gd
```

## Observação

Projeto independente e educacional inspirado em *River Raid*. Não possui vínculo oficial com os criadores ou detentores da obra original.
