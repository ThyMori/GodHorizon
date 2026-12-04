# Fabrique tous les sons du jeu par calcul, sans aucun fichier : vent, vagues, pluie, rivière,
# tonnerre, oiseaux, chouette et bruits de pas. Chaque son est une suite de nombres (l'onde sonore)
# rangée dans un AudioStreamWAV, comme un petit fichier .wav créé en mémoire.
# Les bruits de fond (vent, mer…) sont des « bruits colorés » filtrés ; les oiseaux, des sifflements
# dont la note glisse. Tout est calculé une fois au démarrage, dans un fil à part (environ 1 à 3 s).
extends RefCounted

const FREQUENCE := 22050                  # échantillons par seconde (qualité suffisante pour l'ambiance)

var _hasard := RandomNumberGenerator.new()   # tirages au hasard, toujours les mêmes (graine fixe)


func _init() -> void:
	_hasard.seed = 1234                       # mêmes sons à chaque lancement


## Fabrique tous les sons. Renvoie un dictionnaire nom → AudioStreamWAV (ou tableau de variantes).
func tout() -> Dictionary:
	return {
		"vent": _boucle(_vent(8.0)),
		"ressac": _boucle(_ressac(10.0)),
		"pluie": _boucle(_pluie(6.0)),
		"riviere": _boucle(_riviere(6.0)),
		"tonnerre": [_unique(_tonnerre(7.0, true)), _unique(_tonnerre(8.0, false)), _unique(_tonnerre(6.0, true))],
		"oiseaux": [_unique(_oiseau(0)), _unique(_oiseau(1)), _unique(_oiseau(2)), _unique(_oiseau(3)), _unique(_oiseau(4)), _unique(_oiseau(5))],
		"chouette": [_unique(_chouette())],
		"pas_herbe": _variantes(func(): return _pas(0.13, 900.0, 0.0, 0.5)),
		"pas_dur": _variantes(func(): return _pas(0.07, 3500.0, 0.6, 0.6)),
		"pas_sable": _variantes(func(): return _pas(0.16, 2500.0, 0.0, 0.45, 0.6)),
		"pas_gravier": _variantes(func(): return _pas(0.16, 2500.0, 0.0, 0.45, 0.6)),
		"pas_eau": _variantes(func(): return _eclaboussure(0.35)),
		"nage": _variantes(func(): return _eclaboussure(0.7)),
	}


# ---------- Outils de base ----------

# Nombre au hasard entre -1 et 1 : un « bruit blanc » (toutes les notes à la fois, comme un « chhh »).
func _blanc() -> float:
	return _hasard.randf_range(-1.0, 1.0)


# Coefficient d'un filtre passe-bas simple pour une fréquence de coupure donnée (Hz).
# Plus la coupure est basse, plus le son est sourd.
func _coef(coupure: float) -> float:
	return 1.0 - exp(-TAU * coupure / FREQUENCE)


# Ramène le volume au plus fort à 0,9 (sans saturer).
func _normaliser(s: PackedFloat32Array, maxi: float = 0.9) -> PackedFloat32Array:
	var plus_fort := 0.0001
	for v in s:
		plus_fort = maxf(plus_fort, absf(v))              # cherche l'échantillon le plus fort
	for i in s.size():
		s[i] *= maxi / plus_fort
	return s


# Transforme une suite de nombres (de -1 à 1) en son lisible par Godot (16 bits, mono).
func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var octets := PackedByteArray()
	octets.resize(s.size() * 2)                           # 2 octets par échantillon
	for i in s.size():
		octets.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var son := AudioStreamWAV.new()
	son.format = AudioStreamWAV.FORMAT_16_BITS
	son.mix_rate = FREQUENCE
	son.stereo = false
	son.data = octets
	return son


# Son joué une seule fois (tonnerre, oiseau, pas).
func _unique(s: PackedFloat32Array) -> AudioStreamWAV:
	return _wav(s)


# Son en boucle sans « clic » au raccord : la fin (0,5 s) est fondue dans le début.
func _boucle(s: PackedFloat32Array) -> AudioStreamWAV:
	var fondu := FREQUENCE / 2                            # 0,5 s de fondu
	var n := s.size() - fondu                             # longueur finale de la boucle
	var sortie := s.slice(0, n)
	for i in fondu:
		var t := float(i) / fondu                         # 0 au début du fondu, 1 à la fin
		sortie[i] = s[i] * t + s[n + i] * (1.0 - t)       # la fin rejoint le début en douceur
	var son := _wav(sortie)
	son.loop_mode = AudioStreamWAV.LOOP_FORWARD
	son.loop_begin = 0
	son.loop_end = n
	return son


# Quatre variantes d'un même bruit (pas), pour éviter la répétition.
func _variantes(fabrique: Callable) -> Array:
	var liste := []
	for i in 4:
		liste.append(_unique(fabrique.call()))
	return liste


# ---------- Bruits de fond ----------

# Vent : bruit « brun » (grave, comme un souffle), avec des bouffées lentes.
func _vent(duree: float) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var brun := 0.0
	var aigu := 0.0
	for i in n:
		brun = brun * 0.995 + _blanc() * 0.06              # bruit qui dérive lentement : souffle grave
		aigu += _coef(700.0) * (_blanc() - aigu)           # sifflement léger, plus aigu
		var t := float(i) / FREQUENCE
		var bouffee := 0.75 + 0.25 * sin(t * 1.3) * sin(t * 0.47 + 1.0)  # le souffle enfle et retombe
		s[i] = (brun + aigu * 0.25) * bouffee
	return _normaliser(s, 0.8)


# Mer qui se retire sur le sable : bruit « rose » (plus doux que le blanc), un peu étouffé.
# La montée et la chute de chaque vague sont faites en direct par son.gd, au rythme de la vraie houle.
func _ressac(duree: float) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var sourd := 0.0
	for i in n:
		var w := _blanc()
		b0 = 0.99765 * b0 + w * 0.0990460                 # filtre de Paul Kellet : bruit rose
		b1 = 0.96300 * b1 + w * 0.2965164
		b2 = 0.57000 * b2 + w * 1.0526913
		var rose := b0 + b1 + b2 + w * 0.1848
		sourd += _coef(2200.0) * (rose - sourd)            # coupe le plus aigu : écume lointaine
		var t := float(i) / FREQUENCE
		s[i] = sourd * (0.8 + 0.2 * sin(t * 2.1) * sin(t * 0.9))   # légers remous
	return _normaliser(s, 0.8)


# Pluie : bruit aigu (crépitement continu) et gouttes isolées qui claquent.
func _pluie(duree: float) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var grave := 0.0
	var goutte := 0.0                                      # éclat de la goutte en cours
	var sonnerie := 0.0
	for i in n:
		var w := _blanc()
		grave += _coef(400.0) * (w - grave)
		var crepite := (w - grave) * 0.35                  # garde l'aigu : « chhh » de la pluie
		if _hasard.randf() < 0.004:                        # environ 90 gouttes par seconde
			goutte = _hasard.randf_range(0.3, 1.0)
		goutte *= 0.995                                    # chaque goutte s'éteint vite
		sonnerie += _coef(3000.0) * (w * goutte - sonnerie)
		s[i] = crepite + sonnerie * 1.5
	return _normaliser(s, 0.7)


# Rivière : glouglous (petites bulles dont la note monte) sur un bruit d'eau sourd.
func _riviere(duree: float) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fond := 0.0
	for i in n:
		fond += _coef(900.0) * (_blanc() - fond)           # ruissellement sourd
		s[i] = fond * 0.5
	var bulles := int(duree * 35.0)                        # 35 bulles par seconde
	for b in bulles:
		var debut := _hasard.randi_range(0, n - 1)
		var note := _hasard.randf_range(350.0, 1100.0)     # note de départ de la bulle (Hz)
		var longueur := int(_hasard.randf_range(0.02, 0.06) * FREQUENCE)
		var force := _hasard.randf_range(0.1, 0.35)
		var phase := 0.0
		for j in longueur:
			var t := float(j) / longueur                   # 0 à 1 le long de la bulle
			phase += TAU * note * (1.0 + 1.5 * t) / FREQUENCE   # la note monte : « bloup »
			s[(debut + j) % n] += sin(phase) * force * exp(-t * 4.0)
	return _normaliser(s, 0.7)


# ---------- Sons uniques ----------

# Tonnerre : un craquement (si l'éclair est proche) puis un grondement qui roule et s'éteint.
func _tonnerre(duree: float, craquement: bool) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var brun := 0.0
	var sourd := 0.0
	var roule := [_hasard.randf_range(0.5, 1.5), _hasard.randf_range(2.0, 3.5), _hasard.randf_range(4.0, 5.5)]  # moments où ça regronde
	for i in n:
		var t := float(i) / FREQUENCE
		brun = brun * 0.998 + _blanc() * 0.05              # grondement très grave
		sourd += _coef(180.0) * (brun - sourd)
		var env := exp(-t * 0.7)                           # le tonnerre s'éteint peu à peu
		for r in roule:
			env += 0.6 * exp(-pow((t - r) * 2.0, 2.0)) * exp(-t * 0.3)   # nouveaux roulements
		env *= minf(1.0, t * 8.0)                          # attaque en un huitième de seconde
		var v: float = sourd * env
		if craquement and t < 0.4:
			v += _blanc() * 0.35 * exp(-t * 10.0)          # craquement sec de l'éclair proche
		s[i] = v
	return _normaliser(s, 0.95)


# Chant d'oiseau : quelques notes sifflées qui glissent, avec un léger trémolo.
# Chaque modèle (0 à 5) a sa propre mélodie, tirée au hasard une fois pour toutes.
func _oiseau(modele: int) -> PackedFloat32Array:
	var notes := _hasard.randi_range(3, 9)                 # nombre de notes
	var grave := _hasard.randf_range(1800.0, 3200.0)       # tessiture de l'oiseau (Hz)
	var s := PackedFloat32Array()
	var phase := 0.0
	for k in notes:
		var duree := _hasard.randf_range(0.05, 0.16) * (1.5 if modele % 3 == 0 else 1.0)   # merle : notes plus longues
		var depart := grave * _hasard.randf_range(0.8, 1.6)
		var arrivee := depart * _hasard.randf_range(0.6, 1.5)   # la note glisse vers le haut ou le bas
		var m := int(duree * FREQUENCE)
		for j in m:
			var t := float(j) / m
			var f := lerpf(depart, arrivee, t) * (1.0 + 0.03 * sin(j * 0.02 * (modele + 2)))   # trémolo
			phase += TAU * f / FREQUENCE
			var env := sin(PI * t)                         # chaque note naît et meurt en douceur
			s.append(sin(phase) * env * 0.6)
		var silence := int(_hasard.randf_range(0.03, 0.12) * FREQUENCE)
		for j in silence:
			s.append(0.0)                                  # petite pause entre deux notes
	return _normaliser(s, 0.6)


# Chouette hulotte, la nuit : « hou… hou-hou » grave et tremblé.
func _chouette() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	var phase := 0.0
	for k in [[0.55, 0.0], [0.9, 0.35], [0.4, 0.0]]:       # [durée de la note, durée du silence avant]
		for j in int(k[1] * FREQUENCE):
			s.append(0.0)
		var m := int(k[0] * FREQUENCE)
		for j in m:
			var t := float(j) / m
			var f := 420.0 * (1.0 - 0.12 * t) * (1.0 + 0.02 * sin(j * 0.006))   # note qui descend, tremblée
			phase += TAU * f / FREQUENCE
			s.append(sin(phase) * sin(PI * minf(1.0, t * 1.3)) * 0.7)
	return _normaliser(s, 0.5)


# Bruit de pas : un éclat de bruit filtré. Coupure basse = sourd (herbe), haute = sec (bitume).
# claquement = part d'un petit choc net au début ; grains = crissement (sable, gravier).
func _pas(duree: float, coupure: float, claquement: float, force: float, grains: float = 0.0) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var filtre := 0.0
	var c := _coef(coupure * _hasard.randf_range(0.8, 1.2))   # chaque pas sonne un peu différemment
	for i in n:
		var t := float(i) / n
		var w := _blanc()
		if grains > 0.0 and _hasard.randf() < 0.02:
			w *= 1.0 + grains * 6.0                        # grain qui crisse
		filtre += c * (w - filtre)
		var env := minf(1.0, t * 12.0) * pow(1.0 - t, 2.0)    # attaque rapide, fin douce
		var v := filtre * env
		if t < 0.08:
			v += _blanc() * claquement * (1.0 - t / 0.08)  # talon qui claque sur le dur
		s[i] = v
	return _normaliser(s, force)


# Éclaboussure (pas dans l'eau, brasse) : bruit qui gicle, puis quelques bulles.
func _eclaboussure(duree: float) -> PackedFloat32Array:
	var n := int(duree * FREQUENCE)
	var s := PackedFloat32Array()
	s.resize(n)
	var filtre := 0.0
	for i in n:
		var t := float(i) / n
		filtre += _coef(1800.0) * (_blanc() - filtre)
		s[i] = filtre * minf(1.0, t * 20.0) * exp(-t * 5.0)    # « splash » qui retombe
	for b in 6:                                            # quelques bulles
		var debut := _hasard.randi_range(n / 5, n - 1)
		var note := _hasard.randf_range(500.0, 1300.0)
		var m := mini(int(0.04 * FREQUENCE), n - debut)
		var phase := 0.0
		for j in m:
			var t := float(j) / maxi(m, 1)
			phase += TAU * note * (1.0 + t) / FREQUENCE
			s[debut + j] += sin(phase) * 0.15 * exp(-t * 4.0)
	return _normaliser(s, 0.5)
