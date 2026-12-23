# Toque

Jogo indie de carros em pixel art, vista 3/4 de cima, com clima de fim de tarde.
Achar carros destruídos, consertar, tunar e correr. Começando pelo Brasil.

Feito em **Godot 4.8** (renderizador Compatibility: roda em PC fraco e, mais tarde, no celular).

## Etapa 7b: carros realistas (esta versão)

- Os 4 carros do jogo viraram modelos 3D realistas (Sketchfab, licença CC-BY, créditos em `assets/car3d/src/CREDITOS_MODELOS.txt`): Brasinha = hatch popular italiano anos 90, Vespa Amarela = hatch japonês 1991, Faísca Azul = cupê japonês 1992, Roxinho GT = cupê de farol escamoteável.
- Mais 9 carros reais de enfeite: parados na rua de casa (tela inicial), no estacionamento do mercado (com colisão) e na frente dos boxes do autódromo.
- Aerofólio e placas tirados; a lataria pega a cor da pintura do jogo.
- `python3 tools/import_real_cars.py` converte os modelos (frente, tamanho, rodas soltas, materiais).

## Etapa 7: agora em 3D

- **Mundo em 3D com filtro de pixel art**: a física continua a mesma, mas a cidade, os carros e as pistas são desenhados em 3D de verdade, com sol de fim de tarde, sombras, neblina e brilho, e depois pixelizados.
- **Câmeras** (tecla **C** ou botão Select/Back do controle): 3ª pessoa (padrão), de cima, 1ª pessoa (painel e volante) e a clássica 2D. A escolha fica salva.
- **Carros em 3D** feitos a partir dos voxels dos carros, com rodas que giram e esterçam, carroceria que inclina, luz de freio e farol.
- **Tela inicial**: a sua casa em 3D, com os seus carros (garagem primeiro, depois a rua) e as casas vizinhas.
- **Imobiliária** (no computador): Casa da Vila (3 carros), Sobrado do Bairro (5 carros, R$ 25.000) e Casa da Praia (6 carros, R$ 90.000). Garagem cheia = precisa de casa maior.
- **Treino**: sua casa aparece no mapa; pare devagar na frente dela pra entrar.
- **Autódromo do Sol**: pista nova de 3 voltas com zebras, brita, muro de pneus, guard-rail, boxes, torre e arquibancadas com público.
- Telhados da cidade com caixa d'água, ar-condicionado, antenas e casinha de escada.

## Etapa 6: visual novo, carreira e chefões

- **Visual todo refeito** no estilo da garagem isométrica de referência: tudo agora é modelado em voxel e iluminado (sol de fim de tarde, sombras, luzes quentes), virando pixel art.
- **Carros muito mais fiéis**: o dobro de resolução, com faróis, grade, maçanetas, retrovisores, frisos, rodas de verdade. Brasinha (hatch popular quadradinho), Vespa Amarela (hatch alemão GTI), Faísca Azul (sedã japonês anos 90) e Roxinho GT (cupê de farol escamoteável). Sem marcas.
- **Tela inicial nova**: a casa com a Oficina Toque na rua, fim de tarde, seu carro parado na porta.
- **Sala (lobby) nova**: computador, porta da garagem, porta da rua e a **estante de troféus** (ganha troféu a cada chefão).
- **Garagem nova**: parede de ferramentas, armários vermelhos, elevador azul, plantas, letreiro neon.
- **Cidade**: os 211 prédios e casas foram refeitos em 3D (janelas, varandas, toldos, caixas d'água, oficina com portão aberto).
- **Carreira** (clique na estante de troféus): nível de 1 a 7 com reputação (REP) ganha em cada corrida, dificuldade Fácil/Normal/Difícil, e 3 **chefões** do Brasil: Tonhão (nível 2), Marquinhos Nitro (nível 4) e Bia, Rainha da Vila (nível 6). 1 contra 1, prêmio alto.
- Rivais ficam mais fortes conforme seu nível; prêmios crescem junto. Racha só a partir do nível 2.

## Etapa 5: ferro-velho, racha e som de verdade

- **Vários carros**: a garagem guarda até 4 carros. Na garagem, as setas do lado do carro trocam o carro que você usa. Cada carro tem suas peças, estado, pintura e desenho.
- **Ferro-velho** (no computador): carros detonados e baratos. Cada um mostra o estado de cada parte. As ofertas mudam depois de cada corrida. Consertar custa dinheiro (só o Brasinha é de graça).
- **Racha** (no mural de corridas): 1 contra 1, 2 voltas, valendo o carro. Ganhou, o carro do rival é seu. Perdeu, o seu vai embora. Precisa ter pelo menos 2 carros (e vaga na garagem).
- **Som novo**: gravações de verdade com licença livre (lista em assets/sfx/CREDITOS.txt). Escape e admissão mudam o volume e o brilho do ronco. Capô abre e fecha na oficina, motor dá partida ao sair.
- **Configurações** (ícone de engrenagem no computador ou "SOM E TELA" na pausa): volume geral, motor, efeitos, mudo e tela cheia.

## Etapa 4: ajustes depois do teste do Fê

- **Casa nova**: a sala é o menu. O **computador** tem as corridas e a viagem, a **porta azul** leva pra garagem (oficina, visual e o carro) e a **porta de madeira** sai dirigindo pra rua.
- **Oficina com texto curto**: nome de cada parte e de cada peça, e uma linha explicando o que é e o que muda. O carro fica de **capô aberto** mostrando o motor, e um círculo pisca onde a peça vai. Filtro, coletor, turbo e radiador aparecem dentro do cofre.
- **Som muda com as peças**: escape aberto ronca mais e estala ao aliviar, filtro chia, comando bravo deixa a marcha lenta "galopando", turbo assobia e faz tututu (flutter) ao tirar o pé, câmbio sequencial assobia. Motor mais alto e menos estranho.
- **Ré**: só entra com o carro realmente parado. No meio do drift o freio só freia.
- **Direita sempre vira pra direita**, até de ré.
- **Carro sem faixas**: as camadas do carro não aparecem mais cortadas/piscando.
- **Corridas mais difíceis**: os rivais andam no limite e erram pouco. Não tem ajuda escondida: ganha quem pilota melhor e tem o carro mais bem montado.

## Etapa 4, parte 2: visual do carro

Na casa, a lata de spray abre a tela de visual. Tudo é cosmético: não muda nada no desempenho.

- **Pintura**: 24 cores (R$ 150 cada repintura). Repintar tira a ferrugem e a porta de outra cor do Brasinha velho.
- **Rodas**: 4 desenhos (raios, estrela, sólida, colmeia) em 6 cores (R$ 300, compra uma vez e troca à vontade).
- **Kits**: aerofólio pequeno ou asa grande, saia lateral, lábio dianteiro, rack de teto ou barra de faróis (R$ 150 a 450).
- **Desenho livre**: telas de cima e de lado do carro. Lápis, spray (grafite), adesivos (estrela, raio, chama, coração, caveira, número, listra, xadrez), borracha e lixeira. 16 cores, 3 tamanhos. Botão esquerdo pinta, direito apaga. Só pinta onde existe lataria.
- Peças da oficina também aparecem no carro: turbo/coletor mostram a tomada de ar, escape grande, pinças de freio, e o carro fica mais baixo com molas ou coilover.
- O desenho é salvo junto com o jogo.

## Etapa 4, parte 1: casa, oficina visual e correções

- **Casa** é o menu principal: a garagem de casa, com o carro no meio. Cada objeto é um botão: o quadro de **corridas** (mural), a **oficina**, o **visual** (parte 2), o **globo** para viajar para outro país (os outros países ainda estão trancados) e a **chave** para sair dirigindo livre.
- **Oficina visual**: cada peça é um desenho. Embaixo aparecem as opções da peça escolhida (original, melhor, melhor ainda), com setas verdes e vermelhas do que muda, o preço e o desenho da peça que falta quando há incompatibilidade. As barras mostram o antes e o depois. Escape esportivo, tomada de ar do turbo, pinças de freio vermelhas e suspensão rebaixada aparecem no carro.
- **Dano que pesa**: motor gasto perde força e velocidade final de verdade e começa a falhar; perto do zero o carro mal anda. Pneu gasto escorrega, freio gasto freia pouco, suspensão torta puxa, câmbio quebrado só vai até a 3ª. Por outro lado, cada batida conta uma vez só (antes uma batida contava várias), então quebra menos fácil.
- **Ré só depois de parar**: frear no meio do drift não dá mais ré.
- **Correções visuais**: o vidro e a cabine do carro não têm mais buracos/quadrados pretos, a fumaça é redonda e os remendos quadrados do asfalto sumiram.

## Etapa 3: oficina, batidas e gráficos em dobro

- **Gráficos em 2x**: o jogo agora roda em 960x540 (antes 480x270). Carros, prédios, chão e objetos foram redesenhados com o dobro de pixels.
- **Carros novos em voxel** (24 camadas de sprite stacking): lataria pintada separada dos detalhes (vidro, rodas, faróis, frisos), pronta para pintura e peças visíveis na Etapa 4.
- **Oficina Toque**, na orla, ao lado de onde você começa. Pare no anel **OFICINA** e aperte ENTER:
  - 11 tipos de peça (admissão, escape, preparação, turbo, pistões, radiador, câmbio, embreagem, suspensão, pneus, freios), de R$ 450 a R$ 24.000.
  - Mostra antes de comprar quanto muda: potência, velocidade máxima, 0-100, aderência, freio e troca de marcha.
  - **Peça incompatível dá defeito**: turbo sem pistão forjado bate pino (falha e gasta o motor); estágio 3 ou turbo grande sem radiador reforçado superaquece e entra em modo de segurança; muita potência sem embreagem reforçada faz a embreagem patinar.
  - Peças compradas ficam suas: trocar de volta é grátis.
  - **Conserto**: o Brasinha conserta de graça.
- **Dano por peça**: motor, câmbio, suspensão, pneus, freios e lataria. Depende de onde bate (de frente estraga motor, de lado a suspensão...). Pneu gasta no drift, freio gasta freando. Motor ruim solta fumaça e falha; suspensão torta puxa para um lado; câmbio ruim troca devagar e escapa marcha.
- **Batidas**: postes, orelhões, bancos, pneus e bombas de gasolina caem quando você passa (o carro só perde um pouco de velocidade). Só parede e prédio param o carro.
- **Drift bem feito dá boost** (chama no escapamento). Ré engata na hora.
- **Save automático** (dinheiro, peças, estado do carro), ao sair da oficina, ao terminar corrida e ao fechar o jogo.

## Etapa 2: corrida de rua

- **Circuito da Vila**: 3 voltas pelo bairro e pela orla, largada com semáforo, checkpoints, posição, tempo e minimapa.
- **3 rivais CPU**, cada um com carro e estilo próprios (sem IA externa):
  - Zé Turbina, *Faísca Azul*: carro mais forte, pilotagem limpa, não usa atalho.
  - Lia Atalho, *Vespa Amarela*: carro modesto, mas conhece o atalho do posto e o do mercado.
  - Kiko Drift, *Roxinho GT*: entra de lado nas curvas, corta pela trilha da praça, erra mais.
- **Atalhos**: pelo posto, pelo estacionamento do mercado (cuidado com os cones) e pela trilha de terra da praça.
- **Prêmio**: 1º R$ 1.500, 2º R$ 800, 3º R$ 400. O dinheiro fica guardado.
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
| Escolher nos menus | Enter / mouse | A |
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
  autoload/    Game: controles, fontes, dinheiro, garagem e save
  car/         física (car.gd), ficha (car_stats.gd), desenho em sprite stacking
  garage/      catálogo de peças e regras (parts.gd), tela da oficina, pintura livre (livery.gd)
  home/        casa (menu principal: mural, viagem)
  race/        corrida (race.gd) e pilotos CPU (cpu_driver.gd)
  audio/       som procedural do carro
  world/       montagem do bairro, prédios, câmera, marcas de pneu, objetos empurráveis
  ui/          HUD, tela de título, pausa
shaders/       mar animado e pós-processamento "pôr do sol"
tools/         gerador da arte, bancada de testes do carro, screenshots automáticas
```

### Ferramentas

```bash
# Regerar toda a pixel art e o mapa (Python 3 + Pillow + numpy); os carros vêm de tools/gen_cars.py
python3 tools/gen_assets.py
python3 tools/gen_ui.py      # ícones das peças, casa e bandeiras
python3 tools/gen_scenes.py  # tela inicial, sala e garagem (voxel, ~1 min)

# Bancada: mede 0-100, velocidade final e frenagem
godot --headless res://tools/bench_car.tscn

# Modelos 3D (Python 3 + numpy + scikit-image)
python3 tools/car_mesh.py    # carros: voxels -> malha (assets/car3d/*.glb)
python3 tools/gen_houses.py  # casas compráveis (assets/scenes3d/casa*.glb + casas.json)
python3 tools/gen_track.py   # Autódromo do Sol (assets/maps/autodromo/)

# Screenshots automáticas (dirige sozinho)
godot -- --autoshot=/pasta/de/saida
godot -- --trackshot=/pasta/de/saida        # volta no autódromo, várias câmeras
godot -- --trackshot=/pasta/de/saida,vila   # passeio pela cidade

# Exportar para Windows
godot --headless --export-release "Windows Desktop" build/windows/Toque.exe
```

## Roteiro

1. **Sentir o carro** ✅
2. **Corrida contra 3 CPUs, atalhos e prêmio em dinheiro** ✅
3. **Garagem/oficina: peças, compatibilidade, dano por batida** ✅
4. **Visual: pintura, adesivos, grafite, desenho livre, rodas, kits** ✅
5. **Ferro-velho e corridas valendo o carro** ✅
6. **Progressão, dificuldade e chefões** ✅
7. **3D com filtro de pixel art, casas e autódromo** ✅ (esta etapa)

Modos de corrida planejados: pista, rua, arrancada, drift e descida de montanha (touge).

## Créditos

Fontes (SIL Open Font License): Silkscreen (Jason Kottke), Press Start 2P (CodeMan38), Pixelify Sans (Stefie Justprince).
