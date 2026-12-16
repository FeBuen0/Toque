class_name Parts
extends RefCounted
## Catalogo de pecas de desempenho da oficina e regras de compatibilidade.
## Pecas de desempenho sao caras (o premio de 1o lugar da corrida e R$ 1.500).
## Cada slot tem a peca "original" (id "") que vem no carro.
##
## Efeitos (multiplicadores somados por slot):
##   power   -> potencia do motor (aceleracao e um pouco de velocidade final)
##   grip    -> aderencia lateral        steer -> resposta do volante
##   brake   -> freio                    shift -> tempo de troca (x)
##   gear    -> forca nas marchas        top   -> velocidade final (x)
##   drift   -> traseira mais solta (+) ou mais presa (-)
##   dirt    -> aderencia em terra/grama/areia (x)
##
## Regras: requires = {slot: id} que precisa estar instalado; se faltar, o carro
## apresenta o defeito "fault" (ver Car.FAULTS).

const SLOTS := [
	{"id": "admissao", "name": "Admissão"},
	{"id": "escape", "name": "Escapamento"},
	{"id": "preparacao", "name": "Preparação do motor"},
	{"id": "turbo", "name": "Turbo"},
	{"id": "internos", "name": "Pistões e bielas"},
	{"id": "arrefecimento", "name": "Arrefecimento"},
	{"id": "cambio", "name": "Câmbio"},
	{"id": "embreagem", "name": "Embreagem"},
	{"id": "suspensao", "name": "Suspensão"},
	{"id": "pneus", "name": "Pneus"},
	{"id": "freios", "name": "Freios"},
]

const STOCK_NAMES := {
	"admissao": "Original", "escape": "Original (abafado)", "preparacao": "Original",
	"turbo": "Aspirado (sem turbo)", "internos": "Originais", "arrefecimento": "Radiador original",
	"cambio": "Original 5 marchas", "embreagem": "Original", "suspensao": "Original (cansada)",
	"pneus": "Pneus de rua comuns", "freios": "Original",
}

const CATALOG := {
	"filtro_esportivo": {"slot": "admissao", "name": "Filtro esportivo", "price": 450,
		"desc": "Respira melhor. Ronco mais aberto.", "fx": {"power": 0.03}},
	"coletor_admissao": {"slot": "admissao", "name": "Coletor de admissão", "price": 1900,
		"desc": "Coletor de alumínio com corpo de borboleta maior.", "fx": {"power": 0.07}},
	"escape_4x1": {"slot": "escape", "name": "Escape 4x1", "price": 1100,
		"desc": "Coletor 4x1 e ponteira. Barulhento.", "fx": {"power": 0.05}},
	"escape_inox": {"slot": "escape", "name": "Escape inox completo", "price": 3600,
		"desc": "Inox do coletor à ponteira, sem abafador.", "fx": {"power": 0.10}},
	"estagio_1": {"slot": "preparacao", "name": "Estágio 1 (remap)", "price": 1600,
		"desc": "Reprogramação da injeção.", "fx": {"power": 0.08}},
	"estagio_2": {"slot": "preparacao", "name": "Estágio 2 (comando)", "price": 5200,
		"desc": "Comando bravo e cabeçote trabalhado.", "fx": {"power": 0.17}},
	"estagio_3": {"slot": "preparacao", "name": "Estágio 3 (motor aberto)", "price": 14000,
		"desc": "Motor todo refeito. Esquenta muito: precisa de radiador reforçado.",
		"fx": {"power": 0.30}, "requires": {"arrefecimento": "radiador_reforcado"}, "fault": "overheat"},
	"turbo_pequeno": {"slot": "turbo", "name": "Turbo pequeno", "price": 9500,
		"desc": "Enche cedo. Precisa de pistões forjados.",
		"fx": {"power": 0.32}, "requires": {"internos": "pistoes_forjados"}, "fault": "knock"},
	"turbo_grande": {"slot": "turbo", "name": "Turbo grande", "price": 24000,
		"desc": "Muita pressão. Precisa de pistões forjados e radiador reforçado.",
		"fx": {"power": 0.58}, "requires": {"internos": "pistoes_forjados", "arrefecimento": "radiador_reforcado"},
		"fault": "knock"},
	"pistoes_forjados": {"slot": "internos", "name": "Pistões forjados", "price": 6500,
		"desc": "Não dá potência sozinho, mas aguenta turbo.", "fx": {}},
	"radiador_reforcado": {"slot": "arrefecimento", "name": "Radiador reforçado", "price": 2800,
		"desc": "Alumínio, colmeia dupla. Segura motor bravo.", "fx": {}},
	"cambio_curto": {"slot": "cambio", "name": "Câmbio de relação curta", "price": 3400,
		"desc": "Arranca mais forte, perde um pouco de final.", "fx": {"gear": 0.12, "top": -0.04}},
	"cambio_sequencial": {"slot": "cambio", "name": "Câmbio sequencial", "price": 16000,
		"desc": "Trocas quase instantâneas.", "fx": {"gear": 0.06, "shift": -0.7}},
	"embreagem_reforcada": {"slot": "embreagem", "name": "Embreagem reforçada", "price": 2300,
		"desc": "Cerâmica. Segura motor com muita força.", "fx": {}},
	"molas_esportivas": {"slot": "suspensao", "name": "Molas esportivas", "price": 1700,
		"desc": "Mais baixo, inclina menos nas curvas.", "fx": {"grip": 0.06, "steer": 0.10}},
	"coilover": {"slot": "suspensao", "name": "Coilover regulável", "price": 6800,
		"desc": "Acerto de pista. Ruim na terra.", "fx": {"grip": 0.12, "steer": 0.22, "dirt": -0.1}},
	"pneu_bom": {"slot": "pneus", "name": "Pneus de rua novos", "price": 1200,
		"desc": "Borracha nova, boa no asfalto e na terra.", "fx": {"grip": 0.08}},
	"pneu_semislick": {"slot": "pneus", "name": "Pneus semi-slick", "price": 4200,
		"desc": "Cola no asfalto. Sofre na terra e na areia.", "fx": {"grip": 0.18, "drift": -0.05, "dirt": -0.2}},
	"pneu_drift": {"slot": "pneus", "name": "Pneus duros (drift)", "price": 900,
		"desc": "Traseira solta, mais fumaça, menos aderência.", "fx": {"grip": -0.06, "drift": 0.08}},
	"pastilha_esportiva": {"slot": "freios", "name": "Pastilhas esportivas", "price": 800,
		"desc": "Freia mais forte e esquenta menos.", "fx": {"brake": 0.15}},
	"freio_grande": {"slot": "freios", "name": "Kit freio grande", "price": 5400,
		"desc": "Discos maiores e pinças de 4 pistões.", "fx": {"brake": 0.38}},
}

## Acima disso (x potencia original) a embreagem original patina.
const CLUTCH_LIMIT := 1.35

## Defeitos que aparecem quando falta a peca que segura a modificacao.
const FAULT_TEXT := {
	"knock": "Motor batendo pino: falha e se desgasta (falta pistão forjado)",
	"overheat": "Superaquece em giro alto (falta radiador reforçado)",
	"clutch": "Embreagem patina com essa potência (falta embreagem reforçada)",
}

## Preco de conserto de cada parte totalmente destruida (carros normais).
const REPAIR_BASE := {
	"motor": 3000, "cambio": 1800, "suspensao": 1200, "pneus": 800, "freios": 600, "lataria": 1500,
}
const CONDITION_PARTS := ["motor", "cambio", "suspensao", "pneus", "freios", "lataria"]
const CONDITION_NAMES := {
	"motor": "Motor", "cambio": "Câmbio", "suspensao": "Suspensão", "pneus": "Pneus",
	"freios": "Freios", "lataria": "Lataria",
}


static func options_for(slot: String) -> Array:
	var out := [""]
	for id in CATALOG:
		if CATALOG[id]["slot"] == slot:
			out.append(id)
	return out


static func part_name(slot: String, id: String) -> String:
	if id == "":
		return STOCK_NAMES.get(slot, "Original")
	return CATALOG[id]["name"]


static func slot_name(slot: String) -> String:
	for s in SLOTS:
		if s["id"] == slot:
			return s["name"]
	return slot


## Soma os efeitos das pecas instaladas.
static func total_fx(installed: Dictionary) -> Dictionary:
	var fx := {"power": 0.0, "grip": 0.0, "steer": 0.0, "brake": 0.0, "shift": 0.0, "gear": 0.0,
		"top": 0.0, "drift": 0.0, "dirt": 0.0}
	for slot in installed:
		var id: String = installed[slot]
		if id == "" or not CATALOG.has(id):
			continue
		for k in CATALOG[id]["fx"]:
			fx[k] += CATALOG[id]["fx"][k]
	return fx


static func power_mult(installed: Dictionary) -> float:
	return 1.0 + total_fx(installed)["power"]


## Lista de defeitos (ids de FAULT_TEXT) causados por pecas incompativeis.
static func faults(installed: Dictionary) -> Array:
	var out := []
	for slot in installed:
		var id: String = installed[slot]
		if id == "" or not CATALOG.has(id):
			continue
		var p: Dictionary = CATALOG[id]
		if p.has("requires"):
			for rs in p["requires"]:
				if installed.get(rs, "") != p["requires"][rs]:
					var f: String = p["fault"] if rs != "arrefecimento" else "overheat"
					if f not in out:
						out.append(f)
	if power_mult(installed) > CLUTCH_LIMIT and installed.get("embreagem", "") != "embreagem_reforcada":
		out.append("clutch")
	return out


## Avisos de compatibilidade para mostrar na loja antes de instalar.
static func warnings_for(installed: Dictionary, id: String) -> Array:
	if id == "":
		return []
	var p: Dictionary = CATALOG[id]
	var after := installed.duplicate()
	after[p["slot"]] = id
	var out := []
	for f in faults(after):
		if f not in faults(installed):
			out.append(FAULT_TEXT[f])
	return out


## Ficha do carro com as pecas aplicadas (o .tres original nao muda).
static func build_stats(base: CarStats, installed: Dictionary) -> CarStats:
	var s: CarStats = base.duplicate()
	var fx := total_fx(installed)
	var pm: float = 1.0 + fx["power"]
	s.engine_accel = base.engine_accel * pow(pm, 0.9)
	# velocidade final cresce menos que a potencia (arrasto do ar)
	s.top_speed_kmh = base.top_speed_kmh * pow(pm, 0.33) * (1.0 + fx["top"])
	var gf := PackedFloat32Array()
	for g in base.gear_force:
		gf.append(g * (1.0 + fx["gear"]))
	s.gear_force = gf
	s.shift_time = base.shift_time * maxf(0.2, 1.0 + fx["shift"])
	s.lateral_grip = base.lateral_grip * (1.0 + fx["grip"])
	s.steer_response = base.steer_response * (1.0 + fx["steer"])
	s.drift_grip = clampf(base.drift_grip + fx["drift"], 0.15, 0.7)
	s.brake_decel = base.brake_decel * (1.0 + fx["brake"])
	s.set_meta("dirt_grip", 1.0 + fx["dirt"])
	s.set_meta("power_mult", pm)
	return s
