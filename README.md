# Toque

Jogo indie de carros em pixel art, vista 3/4 de cima, com clima de fim de tarde.
Achar carros destruídos, consertar, tunar e correr. Começando pelo Brasil.

Feito em **Godot 4.8** (renderizador Compatibility: roda em PC fraco e, mais tarde, no celular).

## Etapa 2: corrida de rua (esta versão)

- **Circuito da Vila**: 3 voltas pelo bairro e pela orla, largada com semáforo, checkpoints, posição, tempo e minimapa.
- **3 rivais CPU**, cada um com carro e estilo próprios (sem IA externa):
  - Zé Turbina, *Faísca Azul*: carro mais forte, pilotagem limpa, não usa atalho.
  - Lia Atalho, *Vespa Amarela*: carro modesto, mas conhece o atalho do posto e o do mercado.
  - Kiko Drift, *Roxinho GT*: entra de lado nas curvas, corta pela trilha da praça, erra mais.
- **Atalhos**: pelo posto, pelo estacionamento do mercado (cuidado com os cones) e pela trilha de terra da praça.
- **Prêmio**: 1º R$ 1.500, 2º R$ 800, 3º R$ 400. O dinheiro fica guardado (ainda sem save em disco).
- Para correr: pare no anel **CORRIDA** da orla e aperte ENTER. R volta pro último checkpoint. ESC tem "abandonar corrida".
- Ajustes pedidos depois da Etapa 1: câmera mais na diagonal, carro mais leve e ágil, troca de marcha mais suave, drift que mantém o embalo (dá pra contornar a rotatória de lado).

## Etapa 1: sentir o carro

- Bairro brasileiro (**Vila Toque**) com ruas, rotatória, praça, campinho, posto, mercado com estacionamento enorme e a **orla** com calçadão de ondas, areia e mar animado.
- Carro inicial: **Brasinha 1.0**, hatch velho com uma porta de outra cor. Fraco mas valente (0 a 100 em ~5,7 s, máxima ~130 km/h).
- Física arcade com câmbio automático, drift (freio de mão ou saindo de traseira), marcas de pneu, fumaça, terreno que muda a aderência (asfalto, grama, terra, areia).
- Cones e lixeiras que voam quando você passa por cima.
- Pontuação de drift com combo (x1 a x5). Bateu durante o drift, perdeu os pontos.
- Som do motor, chiado de pneu, batida e buzina, tudo gerado na hora (sem arquivos de áudio).

### Controles

| Ação | Teclado | Controle |
|---|---|---|
| Acelerar | W / ↑ | RT |
| Frear / ré | S / ↓ | LT |
| Virar | A D / ← → | analógico esquerdo |
| Freio de mão | Espaço | A / RB |
| Buzina | H | X |
| Voltar pro início | R | Y |
| Pausa | Esc / P | Start |
| Tela cheia | F11 | |

## Como rodar

- **Jogar:** baixe o `Toque.exe` (Windows) e abra. Não precisa instalar nada.
- **Editar:** abra a pasta no Godot 4.8 e aperte F5.

## Estrutura

```
assets/        arte gerada (chão, prédios, props, carros, efeitos) e fontes
data/cars/     ficha técnica de cada carro (CarStats .tres)
scenes/        main.tscn (mundo) e car.tscn (carro reutilizável, também para CPUs)
scripts/
  autoload/    Game: controles, fontes, dinheiro/recordes (cresce nas próximas etapas)
  car/         física (car.gd), ficha (car_stats.gd), desenho em sprite stacking
  race/        corrida (race.gd) e pilotos CPU (cpu_driver.gd)
  audio/       som procedural do carro
  world/       montagem do bairro, prédios, câmera, marcas de pneu, objetos empurráveis
  ui/          HUD, tela de título, pausa
shaders/       mar animado e pós-processamento "pôr do sol"
tools/         gerador da arte, bancada de testes do carro, screenshots automáticas
```

### Ferramentas

```bash
# Regerar toda a pixel art e o mapa (Python 3 + Pillow + numpy)
python3 tools/gen_assets.py

# Bancada: mede 0-100, velocidade final e frenagem
godot --headless res://tools/bench_car.tscn

# Screenshots automáticas (dirige sozinho)
godot -- --autoshot=/pasta/de/saida

# Exportar para Windows
godot --headless --export-release "Windows Desktop" build/windows/Toque.exe
```

## Roteiro

1. **Sentir o carro** ✅
2. **Corrida contra 3 CPUs, atalhos e prêmio em dinheiro** ✅ (esta etapa)
3. Garagem/oficina: peças, compatibilidade, dano por batida
4. Visual: pintura, adesivos, grafite, desenho livre, rodas, kits
5. Ferro-velho e corridas valendo o carro
6. Progressão, dificuldade e chefões

Modos de corrida planejados: pista, rua, arrancada, drift e descida de montanha (touge).

## Créditos

Fontes (SIL Open Font License): Silkscreen (Jason Kottke), Press Start 2P (CodeMan38), Pixelify Sans (Stefie Justprince).
