class_name CarStats
extends Resource
## Ficha tecnica de um carro. Cada carro do jogo (seu ou de rival) e um .tres
## com estes valores. Na Etapa 3 as pecas instaladas vao modificar estes numeros.

@export var display_name := "Carro"
@export_multiline var description := ""
## Arte do carro: assets/car/<art_id>_paint.png (lataria em cinza, pintada com
## body_color) e <art_id>_detail.png (vidros, rodas, luzes, frisos). Camadas de
## sprite stacking lado a lado, frente para a direita (geradas por tools/gen_cars.py).
@export var art_id := "brasinha"
@export var layers := 24

@export_group("Motor e cambio")
@export var top_speed_kmh := 140.0
## Aceleracao base em px/s^2 na 1a marcha.
@export var engine_accel := 95.0
@export var idle_rpm := 900.0
@export var redline_rpm := 6200.0
## Velocidade maxima de cada marcha (fracao da final).
@export var gear_tops: PackedFloat32Array = [0.26, 0.45, 0.64, 0.83, 1.0]
## Forca relativa de cada marcha.
@export var gear_force: PackedFloat32Array = [1.0, 0.8, 0.62, 0.48, 0.38]
@export var shift_time := 0.22

@export_group("Freios")
@export var brake_decel := 190.0
@export var reverse_accel := 170.0
@export var reverse_kmh := 38.0
@export var handbrake_decel := 45.0

@export_group("Aderencia e direcao")
## Aceleracao lateral maxima que os pneus seguram (px/s^2).
@export var lateral_grip := 420.0
## Multiplicador de aderencia quando ja esta deslizando (atrito dinamico).
@export var drift_grip := 0.42
## Multiplicador de aderencia com freio de mao puxado.
@export var handbrake_grip := 0.18
## Velocidade de giro maxima (rad/s).
@export var steer_rate := 2.6
@export var steer_response := 10.0
## Giro extra disponivel durante o drift (rad/s).
@export var drift_steer_bonus := 0.9
@export var rolling_drag := 0.12
@export var air_drag := 0.0009

@export_group("Carroceria")
@export var mass := 900.0
@export var body_color := Color("e4572e")
