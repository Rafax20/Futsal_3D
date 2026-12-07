class_name Balon3D
extends RigidBody3D

## Controlador de física para balón reglamentario de fútbol sala (talla 4, bajo rebote) en Godot 4.
## Incluye:
## 1. Trayectoria balística con curva exponencial decaída (F_magnus * e^(-lambda * t)) para Tiro Colocado,
##    garantizando avance continuo hacia portería sin giros en círculos.
## 2. Pase al hueco con impulso limpio (apply_central_impulse) y fricción de rodadura constante y orgánica.
## 3. Registro de cesión intencional con el pie al portero (Regla FIFA Futsal: prohibición de manos).

signal balon_liberado
signal atajada_realizada(zona: String, nombre_arquero: String)
signal bloqueo_barrera_realizado(defensor: Jugador3D, zona: String)
signal mano_cometida(defensor: Jugador3D, posicion: Vector3, es_penal: bool)
signal linea_fondo_cruzada_fuera(posicion_cruce: Vector3, salio_derecha: bool)
signal gol_detectado(es_arco_derecho: bool)
signal infraccion_doble_toque_saque(infractor: Jugador3D, posicion: Vector3)

enum EstadoBalon {
	LIBRE,
	CONDUCIDO
}

var _t_cooldown_impacto_arquero: float = 0.0
var _t_cooldown_impacto_barrera: float = 0.0

@export_group("Física de Futsal 3D")
## Coeficiente de restitución / rebote amortiguado (FIFA Tamaño 4: bajo rebote, máx. 55-65 cm en caída libre).
@export_range(0.0, 1.0, 0.01) var rebote_amortiguado: float = 0.28:
	set(valor):
		rebote_amortiguado = valor
		if is_node_ready() and physics_material_override:
			physics_material_override.bounce = valor

## Coeficiente de fricción en contacto con suelo, paredes y porterías.
@export_range(0.0, 1.0, 0.01) var friccion_suelo: float = 0.08:
	set(valor):
		friccion_suelo = valor
		if is_node_ready() and physics_material_override != null:
			physics_material_override.friction = valor

## Amortiguación lineal del cuerpo rígido. Valor bajo para simular parqué de futsal.
@export_range(0.0, 10.0, 0.005) var amortiguacion_lineal: float = 0.035:
	set(valor):
		amortiguacion_lineal = valor
		linear_damp = valor

## Desaceleración adicional de rodadura sobre el parqué (m/s²).
@export var desaceleracion_rodadura: float = 0.18

## Amortiguación angular del balón sobre su propio eje.
@export_range(0.0, 10.0, 0.05) var amortiguacion_giro: float = 0.8:
	set(valor):
		amortiguacion_giro = valor
		angular_damp = valor

## Masa del balón en kg (balón reglamentario FIFA Futsal Tamaño 4: 430 gramos).
@export_range(0.1, 2.0, 0.01) var masa_balon: float = 0.43:
	set(valor):
		masa_balon = valor
		mass = valor

## Radio reglamentario del balón de fútsal ajustado a proporción anatómica (FIFA Tamaño 4 escalado: 0.143 m / 14.3 cm de radio, 28.6 cm de diámetro).
@export_range(0.05, 0.30, 0.005) var radio_balon: float = 0.143

@export_group("Límites de Velocidad, Curva Magnus y Cucharita")
## Velocidad máxima en m/s para prevenir túneles de colisión a altas velocidades (~120 km/h).
@export var velocidad_maxima: float = 42.0

## Umbral de velocidad (m/s) por debajo del cual el balón frena por completo.
@export var umbral_detencion: float = 0.15

## Fuerza lateral inicial moderada para el Tiro Colocado (N) y factor de decaimiento exponencial lambda (1/s).
@export var fuerza_magnus_base: float = 2.65
@export var lambda_decaimiento_magnus: float = 2.85

## Factor de spin Magnus proporcional a la densidad y masa del balón de fútsal (0.43 kg).
@export var factor_spin: float = 3.85

## Factor de torque negativo sobre el eje X de la cámara para generar backspin regresivo en "Cucharita" (N·m·s).
@export var backspin_factor: float = 0.32

## Aceleración vertical descendente adicional por efecto Topspin ("Folha Seca") en tiros libres (m/s²).
@export var aceleracion_folha_seca: float = 9.2

# Referencias a nodos hijos
@onready var collision_shape_3d: CollisionShape3D = $CollisionShape3D
@onready var mesh_instance_3d: MeshInstance3D = $MeshInstance3D

# Estado de Posesión y Conducción
var estado: EstadoBalon = EstadoBalon.LIBRE
var portador_actual: Node3D = null
var ultimo_toque_equipo: int = 0 # 0: Local, 1: Visitante
var esta_fuera_de_juego: bool = false
var _t_sin_captura: float = 0.0
var sacador_autorizado: Jugador3D = null
var receptor_destino: Node3D = null
var pos_previa: Vector3 = Vector3.ZERO
var vel_previa: Vector3 = Vector3.ZERO
var _pos_anterior_step: Vector3 = Vector3.ZERO
var _vel_anterior_step: Vector3 = Vector3.ZERO
var _gol_ya_notificado: bool = false

# Regla Oficial de Futsal: Cesión al Portero con el pie de un compañero
var es_cesion_pie_companero: bool = false
var equipo_cesion_pie: int = -1

# Regla FIFA/IFAB Futsal: Tiro Directo vs. Indirecto y Control de Doble Toque
var es_tiro_indirecto: bool = false
var toques_en_jugada: int = 0
var ultimo_ejecutor_saque: Node3D = null
var equipo_ejecutor_saque: int = -1
var en_saque_reglamentario: bool = false
var tiempo_desde_saque: float = 0.0
var portero_ya_jugo_sin_rival: Array[bool] = [false, false]
var porteros_soltaron_manos_sin_toque: Array[bool] = [false, false]
var proviene_de_saque_banda_equipo: int = -1

# Control estricto de auto-recepción del pasador (cooldown de doble toque en pases rasos y saques)
var ultimo_pasador: Node3D = null
var _t_bloqueo_pasador: float = 0.0

# Indicador y perfil cinemático de pase al hueco (salida tensa + asentamiento progresivo en el espacio)
var _en_pase_hueco: bool = false
var _pos_origen_hueco: Vector3 = Vector3.ZERO
var _punto_objetivo_hueco: Vector3 = Vector3.ZERO
var _vel_asentamiento_hueco: float = 3.6
var _tiempo_pase_hueco: float = 0.0

# Estado de Curva Balística Decaída para Tiro Colocado y Tiro Libre Swipe (F_magnus * e^(-lambda * t))
var _efecto_magnus_activo: bool = false
var _dir_avance_tiro: Vector3 = Vector3.ZERO
var _dir_lateral_curva: Vector3 = Vector3.ZERO
var _fuerza_magnus_inicial: float = 0.0
var _vector_fuerza_magnus: Vector3 = Vector3.ZERO
var _vel_avance_minima: float = 0.0
var _tiempo_magnus: float = 0.0
var _folha_seca_activa: bool = false
var _intensidad_folha_seca: float = 0.0
var _tiempo_vuelo_estimado_tl: float = 0.60


## Retorna el radio exacto de la colisión o malla del balón para contacto perfecto con el suelo
func obtener_radio_efectivo() -> float:
	if collision_shape_3d and collision_shape_3d.shape is SphereShape3D:
		return (collision_shape_3d.shape as SphereShape3D).radius
	return radio_balon


func _ready() -> void:
	_configurar_fisicas()
	if not body_entered.is_connected(_on_cuerpo_contactado):
		body_entered.connect(_on_cuerpo_contactado)


func _physics_process(delta: float) -> void:
	if _pos_anterior_step == Vector3.ZERO:
		_pos_anterior_step = global_position
		_vel_anterior_step = linear_velocity
	if pos_previa == Vector3.ZERO:
		pos_previa = global_position
		vel_previa = linear_velocity
	
	var pos_inicio_step: Vector3 = _pos_anterior_step
	var vel_inicio_step: Vector3 = _vel_anterior_step

	if _t_cooldown_impacto_arquero > 0.0:
		_t_cooldown_impacto_arquero -= delta
	if _t_cooldown_impacto_barrera > 0.0:
		_t_cooldown_impacto_barrera -= delta
	if _t_sin_captura > 0.0:
		_t_sin_captura -= delta
	if _t_bloqueo_pasador > 0.0:
		_t_bloqueo_pasador -= delta
		if _t_bloqueo_pasador <= 0.0:
			ultimo_pasador = null
	if estado == EstadoBalon.LIBRE:
		if en_saque_reglamentario and toques_en_jugada == 1:
			tiempo_desde_saque += delta
		_verificar_colision_alta_velocidad_raycast(delta)
		_aplicar_curva_tiro_colocado(delta)
		_controlar_rodadura_y_velocidad(delta)
		
		# Detección geométrica de cruce de plano de gol en balones rápidos (>20 m/s) o rebotes intra-frame en la red
		if not esta_fuera_de_juego and not _gol_ya_notificado:
			var res_gol: int = _evaluar_cruce_plano_meta(pos_inicio_step, vel_inicio_step, global_position, linear_velocity)
			if res_gol != -1:
				_gol_ya_notificado = true
				var vel_imp_gol: Vector3 = vel_inicio_step if vel_inicio_step.length_squared() > linear_velocity.length_squared() else linear_velocity
				var pos_imp_red: Vector3 = Vector3(20.78 if res_gol == 0 else -20.78, clampf(global_position.y, 0.24, 1.92), clampf(global_position.z, -1.42, 1.42))
				_notificar_impacto_visual_red(pos_imp_red, vel_imp_gol)
				_amortiguar_en_red()
				gol_detectado.emit(res_gol == 0)
				return

		if not esta_fuera_de_juego and not _gol_ya_notificado and absf(pos_inicio_step.x) < 20.05 and absf(global_position.x) >= 20.05:
			var dentro_marco: bool = Porteria3D.esta_dentro_marco_gol(global_position.y, global_position.z)
			if not dentro_marco:
				linea_fondo_cruzada_fuera.emit(global_position, global_position.x > 0.0)
	
	_pos_anterior_step = global_position
	_vel_anterior_step = linear_velocity
	pos_previa = global_position
	vel_previa = linear_velocity


## Aplica la curva balística del Tiro Colocado / Swipe mediante la fuerza Magnus proporcional a la masa
## y densidad del balón de fútsal (`fuerza_magnus = vector_lateral * curvatura_swipe * factor_spin`)
## con decaimiento exponencial (F_magnus * e^(-lambda * t)), garantizando avance continuo hacia portería.
func _aplicar_curva_tiro_colocado(delta: float) -> void:
	if not _efecto_magnus_activo and not _folha_seca_activa:
		return
	
	_tiempo_magnus += delta
	var vel_plana: Vector3 = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var vel_avance_actual: float = vel_plana.dot(_dir_avance_tiro)
	
	# Si el tiempo de vuelo concluyó, o el balón chocó/perdió su avance hacia el arco, desactivar curva y dip
	if _tiempo_magnus > 1.85 or vel_avance_actual < maxf(1.8, _vel_avance_minima * 0.25):
		_efecto_magnus_activo = false
		_folha_seca_activa = false
		_intensidad_folha_seca = 0.0
		return
	
	if _efecto_magnus_activo:
		# Fuerza Magnus con decaimiento exponencial: F(t) = fuerza_magnus * e^(-lambda * t)
		var factor_exponencial: float = exp(-lambda_decaimiento_magnus * _tiempo_magnus)
		var fuerza_lateral: Vector3 = _vector_fuerza_magnus * factor_exponencial
		if fuerza_lateral.length_squared() < 0.0001:
			fuerza_lateral = _dir_lateral_curva * (_fuerza_magnus_inicial * factor_exponencial)
		fuerza_lateral.y = 0.0
		apply_central_force(fuerza_lateral)
		
		# Garantizar que el componente de avance hacia la portería nunca se invierta ni sea anulado por la curva
		if _dir_lateral_curva.length_squared() > 0.01:
			var vel_despues: Vector3 = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
			var avance_actual: float = vel_despues.dot(_dir_avance_tiro)
			var comp_lateral: float = vel_despues.dot(_dir_lateral_curva)
			var max_lateral_permitido: float = maxf(1.5, avance_actual * 0.42)
			if abs(comp_lateral) > max_lateral_permitido:
				var lateral_corregido: float = clampf(comp_lateral, -max_lateral_permitido, max_lateral_permitido)
				var nueva_vel_plana: Vector3 = _dir_avance_tiro * avance_actual + _dir_lateral_curva * lateral_corregido
				linear_velocity.x = nueva_vel_plana.x
				linear_velocity.z = nueva_vel_plana.z

	if _folha_seca_activa:
		if global_position.y <= 0.24:
			_folha_seca_activa = false
			_intensidad_folha_seca = 0.0
		else:
			var prog_vuelo: float = clampf(_tiempo_magnus / maxf(0.25, _tiempo_vuelo_estimado_tl), 0.0, 1.35)
			var peso_dip: float = smoothstep(0.20, 0.68, prog_vuelo)
			var fuerza_dip_y: float = -aceleracion_folha_seca * _intensidad_folha_seca * peso_dip * mass
			apply_central_force(Vector3(0.0, fuerza_dip_y, 0.0))


func _configurar_fisicas() -> void:
	mass = masa_balon
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = amortiguacion_lineal
	angular_damp = amortiguacion_giro
	
	if physics_material_override == null:
		physics_material_override = PhysicsMaterial.new()
	
	physics_material_override.bounce = rebote_amortiguado
	physics_material_override.friction = friccion_suelo


func _es_portero_jugador(jugador: Node3D) -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	if "tiene_balon_en_manos" in jugador and bool(jugador.tiene_balon_en_manos):
		return true
	if "posicion_tactica" in jugador and str(jugador.posicion_tactica) == "PORTERO":
		return true
	return false


## Registra si el portero acaba de soltar el balón desde sus manos para evitar doble contacto manual antes de otro toque
func registrar_liberacion_manos_portero(equipo_portero: int) -> void:
	if equipo_portero == 0 or equipo_portero == 1:
		porteros_soltaron_manos_sin_toque[equipo_portero] = true


## Procesa el contacto/captura para doble toque en saque, toque indirecto, cesión/banda y posesión del portero.
## Retorna true únicamente si se sancionó un doble toque reglamentario que anuló la jugada.
func _procesar_interaccion_jugador(jugador: Node3D, es_captura: bool) -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	var es_sacador: bool = (sacador_autorizado != null and jugador == sacador_autorizado)
	if not es_sacador:
		if en_saque_reglamentario and toques_en_jugada == 1 and sacador_autorizado == null and jugador == ultimo_ejecutor_saque:
			if tiempo_desde_saque > 0.36:
				en_saque_reglamentario = false
				if jugador is Jugador3D and infraccion_doble_toque_saque.get_connections().size() > 0:
					infraccion_doble_toque_saque.emit(jugador as Jugador3D, global_position)
					if sacador_autorizado != null or esta_fuera_de_juego:
						return true
			return false
		var eq_j: int = int(jugador.equipo) if "equipo" in jugador else -1
		var es_portero_j: bool = _es_portero_jugador(jugador)
		if eq_j == 0 or eq_j == 1:
			portero_ya_jugo_sin_rival[1 - eq_j] = false
			porteros_soltaron_manos_sin_toque[1 - eq_j] = false
			if not es_portero_j or es_captura:
				porteros_soltaron_manos_sin_toque[eq_j] = false
				if proviene_de_saque_banda_equipo != -1 and (proviene_de_saque_banda_equipo != eq_j or not es_portero_j or es_captura):
					proviene_de_saque_banda_equipo = -1
		if jugador != ultimo_pasador and jugador != ultimo_ejecutor_saque:
			if ultimo_pasador != null and is_instance_valid(ultimo_pasador) and ultimo_pasador.has_method("desbloquear_recaptura"):
				ultimo_pasador.desbloquear_recaptura()
			ultimo_pasador = null
			_t_bloqueo_pasador = 0.0
			if toques_en_jugada >= 1:
				toques_en_jugada += 1
				ultimo_ejecutor_saque = null
				en_saque_reglamentario = false
				tiempo_desde_saque = 0.0
	return false


## Registra el contacto físico de un jugador distinto al pateador inicial (habilita segundo toque y valida goles tras tiro indirecto)
func registrar_contacto_jugador(jugador: Node3D) -> void:
	_procesar_interaccion_jugador(jugador, false)


func _on_cuerpo_contactado(body: Node) -> void:
	if body != null and body != receptor_destino:
		receptor_destino = null
	if body != null and (body.is_in_group("postes_arco") or body.name == "MarcoPostes"):
		# Impacto con poste o travesaño: cancelar efecto Magnus para rebote balístico 100% natural
		_en_pase_hueco = false
		_efecto_magnus_activo = false
		_folha_seca_activa = false
		_intensidad_folha_seca = 0.0
		_fuerza_magnus_inicial = 0.0
		_tiempo_magnus = 99.0
		_dir_lateral_curva = Vector3.ZERO
	elif body != null and (body.is_in_group("red_porteria") or body.name.begins_with("RedColision") or body.name.findn("Red") != -1):
		# Impacto con red interior: deformación visual dinámica y amortiguación para caer en la portería
		var vel_imp_red: Vector3 = vel_previa if vel_previa.length() > linear_velocity.length() else linear_velocity
		_notificar_impacto_visual_red(global_position, vel_imp_red)
		_en_pase_hueco = false
		_folha_seca_activa = false
		_intensidad_folha_seca = 0.0
		_amortiguar_en_red()
	elif estado == EstadoBalon.LIBRE and body is Jugador3D:
		_en_pase_hueco = false
		_folha_seca_activa = false
		_intensidad_folha_seca = 0.0
		registrar_contacto_jugador(body as Node3D)


## Controla la rodadura del balón sobre la pista sin frenazos artificiales.
func _controlar_rodadura_y_velocidad(delta: float = 0.016) -> void:
	var vel_actual: float = linear_velocity.length()

	if vel_actual < 1.2:
		receptor_destino = null

	if _en_pase_hueco:
		_tiempo_pase_hueco += delta
		if vel_actual < 1.0 or _tiempo_pase_hueco > 2.8:
			_en_pase_hueco = false

	# Aplicar resistencia de rodadura solo cuando el balón está cerca del suelo.
	if global_position.y < 0.36 and vel_actual > umbral_detencion:
		var vel_xz: Vector2 = Vector2(linear_velocity.x, linear_velocity.z)
		var rapidez_xz: float = vel_xz.length()

		if rapidez_xz > 0.01:
			var desacel_efectiva: float = desaceleracion_rodadura
			var vel_piso_meta: float = 0.0
			if _en_pase_hueco and rapidez_xz > _vel_asentamiento_hueco:
				var eje_h: Vector2 = Vector2(
					_punto_objetivo_hueco.x - _pos_origen_hueco.x,
					_punto_objetivo_hueco.z - _pos_origen_hueco.z
				)
				var dist_total_h: float = eje_h.length()
				if dist_total_h > 0.5:
					var u_eje_h: Vector2 = eje_h / dist_total_h
					var avance_h: float = Vector2(
						global_position.x - _pos_origen_hueco.x,
						global_position.z - _pos_origen_hueco.z
					).dot(u_eje_h)
					var inicio_asentamiento: float = dist_total_h * 0.46
					if avance_h >= inicio_asentamiento:
						var dist_frenado_rest: float = maxf(0.65, (dist_total_h + 0.55) - avance_h)
						var peso_entrada: float = smoothstep(inicio_asentamiento, dist_total_h * 0.68, avance_h)
						var desacel_necesaria: float = (
							(rapidez_xz * rapidez_xz) - (_vel_asentamiento_hueco * _vel_asentamiento_hueco)
						) / (2.0 * dist_frenado_rest)
						desacel_efectiva = maxf(
							desaceleracion_rodadura,
							clampf(desacel_necesaria, 0.0, 28.0) * lerpf(0.55, 1.0, peso_entrada)
						)
						vel_piso_meta = _vel_asentamiento_hueco
			var nueva_rapidez_xz: float = move_toward(
				rapidez_xz,
				vel_piso_meta,
				desacel_efectiva * delta
			)
			var dir_xz: Vector2 = vel_xz / rapidez_xz
			linear_velocity.x = dir_xz.x * nueva_rapidez_xz
			linear_velocity.z = dir_xz.y * nueva_rapidez_xz

		# Amortiguar únicamente micro-botes verticales.
		if absf(linear_velocity.y) < 0.45:
			linear_velocity.y *= 0.80

	# Limitar a velocidad máxima y limpiar únicamente la velocidad residual.
	vel_actual = linear_velocity.length()
	if vel_actual > velocidad_maxima:
		linear_velocity = linear_velocity.normalized() * velocidad_maxima
	elif vel_actual > 0.0 and vel_actual < umbral_detencion:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_en_pase_hueco = false
		_efecto_magnus_activo = false
		_folha_seca_activa = false
		_intensidad_folha_seca = 0.0


## Procesa la respuesta física, desvíos y atajadas anatómicas ante impactos con las hitboxes del arquero
func procesar_impacto_arquero(zona: String, arquero: Jugador3D) -> void:
	if _t_cooldown_impacto_arquero > 0.0:
		return
	if esta_fuera_de_juego:
		return
	
	_t_cooldown_impacto_arquero = 0.35
	_en_pase_hueco = false
	_efecto_magnus_activo = false
	_folha_seca_activa = false
	_intensidad_folha_seca = 0.0
	receptor_destino = null
	toques_en_jugada += 1
	sleeping = false
	
	var nombre_arq: String = "ARQUERO"
	if arquero and is_instance_valid(arquero):
		nombre_arq = arquero.nombre_jugador if arquero.nombre_jugador != "" else ("#%d" % arquero.dorsal)
	
	var vel_tiro: float = linear_velocity.length()
	
	match zona:
		"manos":
			var prob_embolsar: float = 0.55
			if arquero and is_instance_valid(arquero) and arquero.has_method("factor_stat"):
				prob_embolsar = arquero.factor_stat(arquero.gk_bloqueo_control) * 0.80
			var puede_manos: bool = (arquero and is_instance_valid(arquero) and Portero.puede_usar_manos(arquero, self))
			if (vel_tiro < 12.0 or randf() < prob_embolsar) and puede_manos:
				# Velocidad baja (< 12 m/s) o alto bloqueo_control: El arquero embolsa (bloquea y asegura posesión)
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				arquero.atrapar_con_manos(self)
				atajada_realizada.emit("atrapada", nombre_arq)
			else:
				# Tiro potente (> 12 m/s): Aplica un desvío angular hacia el lateral/córner con atenuación lineal (linear_velocity *= 0.45)
				var dir_alej_x: float = -1.0 if (arquero and arquero.global_position.x > 0.0) else 1.0
				var dir_lat_z: float = 1.0 if (arquero and global_position.z >= arquero.global_position.z) else -1.0
				var dir_desvio: Vector3 = Vector3(dir_alej_x * 0.45, 0.22, dir_lat_z * 0.88).normalized()
				var rapidez_atenuada: float = vel_tiro * 0.45
				linear_velocity = dir_desvio * rapidez_atenuada
				angular_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
				atajada_realizada.emit("manos", nombre_arq)
		
		"antebrazos":
			# Desvío físico rápido hacia bandas o córner; nunca atrapa
			var dir_alej_x: float = -1.0 if (arquero and arquero.global_position.x > 0.0) else 1.0
			var dir_lat_z: float = 1.0 if (arquero and global_position.z >= arquero.global_position.z) else -1.0
			var dir_desvio: Vector3 = Vector3(dir_alej_x * 0.48, 0.20, dir_lat_z * 0.86).normalized()
			linear_velocity = dir_desvio * (vel_tiro * 0.48)
			angular_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
			atajada_realizada.emit("antebrazos", nombre_arq)
		
		"pecho", "cabeza":
			# Rebote hacia el frente con bajo coeficiente de restitución (bounce = 0.2), suelto en el área
			var dir_frente_x: float = -1.0 if (arquero and arquero.global_position.x > 0.0) else 1.0
			var diff_z: float = global_position.z - (arquero.global_position.z if arquero else 0.0)
			var dir_rebote_pecho: Vector3 = Vector3(dir_frente_x * 0.90, 0.16, clampf(diff_z * 0.65, -0.6, 0.6)).normalized()
			var rapidez_pecho: float = maxf(2.4, vel_tiro * 0.20)
			linear_velocity = dir_rebote_pecho * rapidez_pecho
			angular_velocity = Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
			atajada_realizada.emit("pecho", nombre_arq)
		
		"piernas":
			# Rebote seco hacia afuera de la portería, manteniendo la altura a ras de piso (velocity.y *= 0.2)
			var dir_despeje_x: float = -1.0 if (arquero and arquero.global_position.x > 0.0) else 1.0
			var dir_pie_z: float = 1.0 if (arquero and global_position.z >= arquero.global_position.z) else -1.0
			var dir_piernas: Vector3 = Vector3(dir_despeje_x * 0.75, 0.0, dir_pie_z * 0.70).normalized()
			var rapidez_piernas: float = maxf(3.8, vel_tiro * 0.38)
			linear_velocity = dir_piernas * rapidez_piernas
			linear_velocity.y = linear_velocity.y * 0.20
			angular_velocity = Vector3(0.0, randf_range(-3.0, 3.0), 0.0)
			var zona_p: String = "cruz" if (arquero and (arquero.pose_arquero_actual == arquero.PoseArquero.LA_CRUZ or arquero._en_achique_cruz_k)) else "piernas"
			atajada_realizada.emit(zona_p, nombre_arq)
		
		_:
			linear_velocity *= 0.40
			atajada_realizada.emit(zona, nombre_arq)


## Procesa la respuesta física de rebote o sanción disciplinaria ante impactos con la barrera defensiva
## (Segmentación "Torso_Legs_Head" vs "Arms_Hands")
func procesar_impacto_barrera(zona: String, defensor: Jugador3D, punto_impacto: Vector3 = Vector3.ZERO) -> void:
	if _t_cooldown_impacto_barrera > 0.0 or esta_fuera_de_juego:
		return
	_t_cooldown_impacto_barrera = 0.35
	_en_pase_hueco = false
	_efecto_magnus_activo = false
	receptor_destino = null
	toques_en_jugada += 1
	sleeping = false

	if zona == "Arms_Hands" or zona == "brazos_manos":
		# Infracción por mano en posición antinatural (T-Pose / brazos extendidos)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		var es_penal: bool = false
		var pos_eval: Vector3 = punto_impacto if punto_impacto != Vector3.ZERO else (defensor.global_position if defensor else global_position)
		var pos_arco_rival: Vector3 = Vector3(20.0, 0.0, 0.0)
		# En fútsal: área penal de 6.0 m desde la línea de portería
		if Vector2(pos_eval.x, pos_eval.z).distance_to(Vector2(pos_arco_rival.x, pos_arco_rival.z)) <= 6.2 or (pos_eval.x >= 14.0 and abs(pos_eval.z) <= 5.5):
			es_penal = true

		mano_cometida.emit(defensor, pos_eval, es_penal)
		if defensor and is_instance_valid(defensor) and defensor.has_signal("mano_en_barrera"):
			defensor.mano_en_barrera.emit(pos_eval, es_penal)
	else:
		# Bloqueo reglamentario: "Torso_Legs_Head"
		# Cancela trayectoria directa y calcula rebote elástico hacia la cancha con impulsos físicos
		var vel_tiro: float = linear_velocity.length()
		var dir_def: Vector3 = -defensor.global_transform.basis.z if defensor else Vector3(-1.0, 0.0, 0.0)
		dir_def.y = 0.0
		if dir_def.length_squared() < 0.01:
			dir_def = Vector3(-1.0, 0.0, 0.0)
		dir_def = dir_def.normalized()

		var vec_lat: Vector3 = defensor.global_transform.basis.x if defensor else Vector3(0.0, 0.0, 1.0)
		vec_lat.y = 0.0
		vec_lat = vec_lat.normalized()

		var diff_lateral: float = 0.0
		if defensor:
			var vec_rel: Vector3 = global_position - defensor.global_position
			diff_lateral = clampf(vec_rel.dot(vec_lat), -0.5, 0.5)

		# Rebote elástico hacia la pista con elevación y dispersión natural
		var dir_rebote: Vector3 = (dir_def * 0.88 + vec_lat * (diff_lateral * 0.6) + Vector3(0.0, 0.20, 0.0)).normalized()
		var rapidez_rebote: float = clampf(vel_tiro * 0.44, 4.2, 11.5)
		linear_velocity = dir_rebote * rapidez_rebote
		angular_velocity = Vector3(randf_range(-4.5, 4.5), randf_range(-2.0, 2.0), randf_range(-4.5, 4.5))

		bloqueo_barrera_realizado.emit(defensor, "Torso_Legs_Head")
		if defensor and is_instance_valid(defensor) and defensor.has_signal("bloqueo_barrera"):
			defensor.bloqueo_barrera.emit("Torso_Legs_Head")


## Comprueba mediante raycasting denso si el balón atraviesa o impacta una hitbox anatómica
## (barrera o arquero) en este paso de física a alta velocidad, evitando el efecto túnel.
func _verificar_colision_alta_velocidad_raycast(delta: float) -> void:
	if linear_velocity.length_squared() < 16.0:
		return
	var pos_actual: Vector3 = global_position
	var paso: Vector3 = linear_velocity * delta
	var pos_siguiente: Vector3 = pos_actual + paso + paso.normalized() * (radio_balon * 0.8)

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space_state == null:
		return
	var params: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pos_actual, pos_siguiente)
	params.collide_with_areas = true
	params.collide_with_bodies = false
	params.collision_mask = 1 | 2

	var res: Dictionary = space_state.intersect_ray(params)
	if res.is_empty():
		return

	var collider = res.collider
	var hit_pos: Vector3 = res.position
	if collider is Area3D:
		var area: Area3D = collider as Area3D
		if area.is_in_group("Arms_Hands"):
			var def: Jugador3D = area.get_meta("defensor", null) as Jugador3D
			procesar_impacto_barrera("Arms_Hands", def, hit_pos)
		elif area.is_in_group("Torso_Legs_Head"):
			var def: Jugador3D = area.get_meta("defensor", null) as Jugador3D
			procesar_impacto_barrera("Torso_Legs_Head", def, hit_pos)
		elif area.is_in_group("hitbox_arquero"):
			var arq: Jugador3D = area.get_meta("arquero", null) as Jugador3D
			var zona: String = area.get_meta("zona_cuerpo", "")
			procesar_impacto_arquero(zona, arq)


## Registra si el último toque fue un pase intencional con el pie de un jugador de campo (Regla de Cesión)
func registrar_toque_cesion_pie(activo: bool, equipo_pasador: int = -1) -> void:
	es_cesion_pie_companero = activo
	equipo_cesion_pie = equipo_pasador if activo else -1


## Retorna true si el portero del equipo indicado tiene PROHIBIDO usar las manos por venir de cesión con el pie
func prohibido_manos_portero(equipo_portero: int) -> bool:
	return es_cesion_pie_companero and equipo_cesion_pie == equipo_portero


## Limpia el flag de posesión en cualquier jugador previo para evitar posesiones fantasmas
func _limpiar_portadores_previos(excepto: Node3D = null) -> void:
	if portador_actual != null and is_instance_valid(portador_actual) and portador_actual != excepto:
		if portador_actual.has_method("soltar_posesion"):
			portador_actual.soltar_posesion()
	
	if get_tree() != null:
		var jugadores: Array[Node] = get_tree().get_nodes_in_group("jugadores_futsal")
		for n: Node in jugadores:
			if n != null and is_instance_valid(n) and n != excepto:
				if "tiene_posesion" in n and n.tiene_posesion:
					n.tiene_posesion = false
				if "tiene_balon_en_manos" in n and n.tiene_balon_en_manos:
					n.tiene_balon_en_manos = false


## Libera inmediatamente el balón de cualquier portador activo hacia el estado libre
func soltar_posesion() -> void:
	_limpiar_portadores_previos(null)
	estado = EstadoBalon.LIBRE
	portador_actual = null
	receptor_destino = null
	_en_pase_hueco = false
	_efecto_magnus_activo = false
	_folha_seca_activa = false
	_intensidad_folha_seca = 0.0
	linear_damp = amortiguacion_lineal
	if collision_shape_3d:
		collision_shape_3d.set_deferred("disabled", false)
	freeze = false
	sleeping = false


## Pasa el balón al estado de posesión magnética con el jugador indicado
func capturar_por(jugador: Node3D) -> void:
	var es_sacador: bool = (sacador_autorizado != null and jugador == sacador_autorizado)
	# Prohibición estricta de captura aérea: si el balón está por encima de 1.15m
	# solo el portero con las manos dentro de su área puede tomarlo.
	if not es_sacador and global_position.y > 1.15:
		var es_portero_manos: bool = false
		if jugador != null:
			if ("tiene_balon_en_manos" in jugador and bool(jugador.tiene_balon_en_manos)):
				es_portero_manos = true
			elif ("posicion_tactica" in jugador and str(jugador.posicion_tactica) == "PORTERO" and jugador.has_method("_esta_en_area_propia") and jugador._esta_en_area_propia(global_position)):
				es_portero_manos = true
		if not es_portero_manos:
			return

	if es_sacador:
		esta_fuera_de_juego = false

	if _procesar_interaccion_jugador(jugador, true):
		return
	_limpiar_portadores_previos(jugador)
	estado = EstadoBalon.CONDUCIDO
	_en_pase_hueco = false
	receptor_destino = null
	_efecto_magnus_activo = false
	linear_damp = amortiguacion_lineal
	portador_actual = jugador
	if jugador and "equipo" in jugador:
		var eq_jug: int = int(jugador.equipo)
		# Si lo controla un rival o un jugador de campo, se limpia el estado previo de cesión
		if eq_jug != equipo_cesion_pie or ("posicion_tactica" in jugador and str(jugador.posicion_tactica) != "PORTERO"):
			es_cesion_pie_companero = false
			equipo_cesion_pie = -1
		ultimo_toque_equipo = eq_jug
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	
	# Aislar la CollisionShape3D del balón respecto a las Area3D de gol mientras esté en manos del portero
	var es_portero_con_manos: bool = false
	if jugador != null:
		if ("tiene_balon_en_manos" in jugador and bool(jugador.tiene_balon_en_manos)) or ("posicion_tactica" in jugador and str(jugador.posicion_tactica) == "PORTERO"):
			es_portero_con_manos = true
	if collision_shape_3d:
		collision_shape_3d.set_deferred("disabled", es_portero_con_manos)


## Interpola suavemente la posición del balón hacia el socket de conducción del portador
func conducir_hacia(pos_socket: Vector3, delta: float, firmeza: float, conductor: Node3D = null) -> void:
	if estado != EstadoBalon.CONDUCIDO or portador_actual == null or not is_instance_valid(portador_actual):
		return
	if conductor != null and conductor != portador_actual:
		return
	
	var dist_socket: float = global_position.distance_to(pos_socket)
	if dist_socket > 1.6:
		global_position = pos_socket
	else:
		var factor_suavizado: float = clampf(22.0 * (firmeza / 85.0), 15.0, 30.0)
		var t: float = clampf(factor_suavizado * delta, 0.0, 1.0)
		global_position = global_position.lerp(pos_socket, t)
	
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


## Registra al jugador pasador y bloquea su recaptura hasta que expire el cooldown o intervenga otro jugador
func registrar_pasador(pasador: Node3D, duracion: float = 1.0) -> void:
	ultimo_pasador = pasador
	_t_bloqueo_pasador = duracion


## Libera el balón del portador y aplica un impulso físico limpio, contabilizando `toques_en_jugada`
func liberar(impulso: Vector3, equipo_origen: int = -1, es_pase_pie_companero: bool = false, pasador: Node3D = null) -> void:
	var ejecutante: Node3D = pasador
	if ejecutante == null:
		ejecutante = portador_actual if portador_actual != null else sacador_autorizado
	
	if ejecutante != null:
		registrar_pasador(ejecutante, 1.0)
	
	if equipo_origen != -1:
		ultimo_toque_equipo = equipo_origen
	elif portador_actual and "equipo" in portador_actual:
		ultimo_toque_equipo = int(portador_actual.equipo)
	elif ejecutante and "equipo" in ejecutante:
		ultimo_toque_equipo = int(ejecutante.equipo)
	
	# Contabilizar toques en jugada para la regla de Tiro Indirecto y Doble Toque
	var venia_de_sacador: bool = sacador_autorizado != null or en_saque_reglamentario
	if toques_en_jugada == 0 or sacador_autorizado != null:
		toques_en_jugada = 1
		ultimo_ejecutor_saque = ejecutante
		equipo_ejecutor_saque = ultimo_toque_equipo
		en_saque_reglamentario = venia_de_sacador
		tiempo_desde_saque = 0.0
	else:
		toques_en_jugada += 1
		ultimo_ejecutor_saque = null
		en_saque_reglamentario = false
		tiempo_desde_saque = 0.0
		proviene_de_saque_banda_equipo = -1

	if _es_portero_jugador(ejecutante) and (ultimo_toque_equipo == 0 or ultimo_toque_equipo == 1):
		portero_ya_jugo_sin_rival[ultimo_toque_equipo] = true
		if "tiene_balon_en_manos" in ejecutante and bool(ejecutante.tiene_balon_en_manos):
			porteros_soltaron_manos_sin_toque[ultimo_toque_equipo] = true
	
	sacador_autorizado = null
	esta_fuera_de_juego = false
	_gol_ya_notificado = false
	registrar_toque_cesion_pie(es_pase_pie_companero, ultimo_toque_equipo)
	_limpiar_portadores_previos(null)
	estado = EstadoBalon.LIBRE
	_en_pase_hueco = false
	_efecto_magnus_activo = false
	_folha_seca_activa = false
	_intensidad_folha_seca = 0.0
	_vector_fuerza_magnus = Vector3.ZERO
	linear_damp = amortiguacion_lineal
	portador_actual = null
	if collision_shape_3d:
		collision_shape_3d.set_deferred("disabled", false)
	freeze = false
	sleeping = false
	_t_sin_captura = 0.15
	var vel_inicial: Vector3 = (impulso / mass) if mass > 0.0 else impulso
	linear_velocity = vel_inicial
	angular_velocity = Vector3.ZERO
	if linear_velocity.length() < 1.0 and impulso.length_squared() > 0.01:
		linear_velocity = impulso.normalized() * 9.5
	balon_liberado.emit()


## Mecánica de "Cucharita" (Pase elevado / Vaselina):
## - Mantiene una trayectoria parabólica tensa de futsal con altura máxima calibrada (1.8 a 2.6 m).
## - Aplica un torque negativo sobre el eje local X de la cámara activa para generar backspin regresivo:
##   `apply_torque_impulse(-camera.global_transform.basis.x * backspin_factor)`
func liberar_cucharita(
	impulso_base: Vector3,
	camera: Camera3D = null,
	equipo_origen: int = 0,
	es_pase_pie_companero: bool = false,
	pasador: Node3D = null
) -> void:
	var cam_activa: Camera3D = camera
	if cam_activa == null and get_viewport() != null:
		cam_activa = get_viewport().get_camera_3d()
	
	var imp_horiz: Vector3 = Vector3(impulso_base.x, 0.0, impulso_base.z)
	var m: float = mass if mass > 0.0 else 0.43
	# Impulso vertical estricto para arco tenso de futsal (vy entre 5.75 y 6.85 m/s)
	var imp_vert: float = impulso_base.y
	if imp_vert <= 0.0:
		imp_vert = 5.75 * m
	else:
		imp_vert = clampf(imp_vert, 5.75 * m, 6.85 * m)
	var impulso_cucharita: Vector3 = Vector3(imp_horiz.x, imp_vert, imp_horiz.z)
	
	liberar(impulso_cucharita, equipo_origen, es_pase_pie_companero, pasador)
	
	# Aplicar torque negativo sobre el eje local X de la cámara para generar backspin regresivo
	if cam_activa != null and is_instance_valid(cam_activa):
		apply_torque_impulse(-cam_activa.global_transform.basis.x * backspin_factor)
	elif imp_horiz.length_squared() > 0.001:
		var dir_av: Vector3 = imp_horiz.normalized()
		var eje_x_local: Vector3 = Vector3(-dir_av.z, 0.0, dir_av.x).normalized()
		apply_torque_impulse(-eje_x_local * backspin_factor)


## Libera el balón en Tiro Colocado hacia el poste alejado con fuerza lateral moderada y decaimiento exponencial:
## - impulso: vector inicial dirigido hacia la zona del poste opuesto * velocidad.
## - dir_lateral_curva: vector unitario perpendicular fijo en XZ hacia donde cierra la rosca.
## - intensidad_curva: multiplicador normalizado (0.8 a 1.3) según la calidad/precisión del tirador.
func liberar_con_efecto_magnus(impulso: Vector3, vector_giro_o_lateral: Vector3, equipo_origen: int = -1, pasador: Node3D = null) -> void:
	liberar(impulso, equipo_origen, false, pasador)
	var imp_plano: Vector3 = Vector3(impulso.x, 0.0, impulso.z)
	if imp_plano.length_squared() < 0.1:
		return
	
	_dir_avance_tiro = imp_plano.normalized()
	_vel_avance_minima = imp_plano.length() / maxf(0.1, mass)
	
	# Si se pasó un vector de giro en Y (compatibilidad) o un vector lateral en XZ, obtener la dirección lateral fija
	if abs(vector_giro_o_lateral.y) > 0.01 and abs(vector_giro_o_lateral.x) < 0.01 and abs(vector_giro_o_lateral.z) < 0.01:
		var signo_giro: float = signf(vector_giro_o_lateral.y)
		_dir_lateral_curva = Vector3(0.0, signo_giro, 0.0).cross(_dir_avance_tiro).normalized()
		_fuerza_magnus_inicial = fuerza_magnus_base
	else:
		var lat_plano: Vector3 = Vector3(vector_giro_o_lateral.x, 0.0, vector_giro_o_lateral.z)
		_dir_lateral_curva = lat_plano.normalized() if lat_plano.length_squared() > 0.001 else Vector3(-_dir_avance_tiro.z, 0.0, _dir_avance_tiro.x)
		_fuerza_magnus_inicial = clampf(lat_plano.length(), 1.8, 3.4) if lat_plano.length() > 0.5 else fuerza_magnus_base
	
	_vector_fuerza_magnus = _dir_lateral_curva * _fuerza_magnus_inicial
	_efecto_magnus_activo = true
	_tiempo_magnus = 0.0
	# Rotación visual moderada sin generar torques cíclicos
	angular_velocity = Vector3(0.0, 9.0, 0.0)


## Libera el balón en tiro libre por trazo táctil (Swipe) aplicando impulso, proyección 3D de cámara,
## fuerza Magnus (`fuerza_magnus = vector_lateral * curvatura_swipe * factor_spin`) y soporte de "Cucharita":
## - impulso: vector tridimensional proyectado con los ejes de la cámara activa.
## - curvatura_swipe: curvatura normalizada [-1.0, 1.0] (positiva: derecha de cámara; negativa: izquierda de cámara).
## - equipo_origen: identificador del equipo ejecutor (0: Local, 1: Visitante).
## - camera: cámara activa de referencia para `vector_lateral` y eje de torque de backspin.
## - es_cucharita: si es true, aplica la reducción del 40-50% de fuerza frontal a favor de Y + backspin regresivo.
func liberar_tiro_libre_swipe(
	impulso: Vector3,
	curvatura_swipe: float,
	equipo_origen: int = 0,
	camera: Camera3D = null,
	es_cucharita: bool = false,
	intensidad_folha_seca: float = 0.0,
	t_vuelo_estimado: float = 0.60
) -> void:
	var cam_activa: Camera3D = camera
	if cam_activa == null and get_viewport() != null:
		cam_activa = get_viewport().get_camera_3d()
	
	if es_cucharita:
		liberar_cucharita(impulso, cam_activa, equipo_origen, false)
	else:
		liberar(impulso, equipo_origen, false)
	
	var imp_plano: Vector3 = Vector3(linear_velocity.x, 0.0, linear_velocity.z) * mass
	if imp_plano.length_squared() < 0.05:
		imp_plano = Vector3(impulso.x, 0.0, impulso.z)
	if imp_plano.length_squared() < 0.05:
		return
	
	_dir_avance_tiro = imp_plano.normalized()
	_vel_avance_minima = imp_plano.length() / maxf(0.1, mass)
	
	# Vector lateral de la cámara activa proyectado en el plano horizontal (o perpendicular al avance como respaldo)
	var vector_lateral: Vector3 = Vector3(-_dir_avance_tiro.z, 0.0, _dir_avance_tiro.x).normalized()
	if cam_activa != null and is_instance_valid(cam_activa):
		var lat_cam: Vector3 = cam_activa.global_transform.basis.x
		lat_cam.y = 0.0
		if lat_cam.length_squared() > 0.001:
			vector_lateral = lat_cam.normalized()
	
	# Fuerza Magnus proporcional a la densidad y masa del balón de fútsal:
	# fuerza_magnus = vector_lateral * curvatura_swipe * factor_spin
	var fuerza_magnus: Vector3 = vector_lateral * curvatura_swipe * factor_spin
	_vector_fuerza_magnus = fuerza_magnus
	_fuerza_magnus_inicial = fuerza_magnus.length()
	_dir_lateral_curva = fuerza_magnus.normalized() if _fuerza_magnus_inicial > 0.001 else vector_lateral * signf(curvatura_swipe)
	_efecto_magnus_activo = (absf(curvatura_swipe) > 0.04)
	_tiempo_magnus = 0.0
	_folha_seca_activa = (not es_cucharita and intensidad_folha_seca > 0.02)
	_intensidad_folha_seca = clampf(intensidad_folha_seca, 0.0, 1.35)
	_tiempo_vuelo_estimado_tl = maxf(0.25, t_vuelo_estimado)
	
	# Si hay topspin folha seca, añadir rotación frontal (topspin) visual coherente además del giro lateral Magnus
	if not es_cucharita:
		var eje_topspin: Vector3 = vector_lateral
		angular_velocity = eje_topspin * (14.0 * _intensidad_folha_seca) + Vector3(0.0, -curvatura_swipe * 18.0, 0.0)
	elif absf(curvatura_swipe) > 0.04:
		angular_velocity.y = -curvatura_swipe * 12.0


## Calcula el impulso (N·s) necesario para recorrer una distancia y llegar
## con una velocidad objetivo, considerando linear_damp y desaceleración de rodadura.
func calcular_impulso_rodado(distancia: float, vel_llegada: float = 4.5) -> float:
	var distancia_segura: float = maxf(0.0, distancia)
	var velocidad_final: float = maxf(0.5, vel_llegada)
	var amortiguacion: float = maxf(0.0, amortiguacion_lineal)
	var desaceleracion: float = maxf(0.0, desaceleracion_rodadura)

	if distancia_segura <= 0.01:
		return velocidad_final * masa_balon

	# Primera estimación: velocidad media entre salida y llegada.
	var velocidad_inicial: float = velocidad_final + desaceleracion * (
		distancia_segura / velocidad_final
	)

	# Refinar el tiempo de recorrido y resolver la ecuación diferencial
	# hacia atrás: v0 = (vf + a/d) * exp(d*t) - a/d.
	for _iteracion: int in range(4):
		var velocidad_media: float = maxf(
			0.5,
			(velocidad_inicial + velocidad_final) * 0.5
		)
		var tiempo_estimado: float = distancia_segura / velocidad_media

		if amortiguacion > 0.0001:
			var termino: float = desaceleracion / amortiguacion
			velocidad_inicial = (
				velocidad_final + termino
			) * exp(amortiguacion * tiempo_estimado) - termino
		else:
			velocidad_inicial = velocidad_final + desaceleracion * tiempo_estimado

	# Respetar el límite físico configurado para evitar impulsos extremos.
	velocidad_inicial = clampf(velocidad_inicial, velocidad_final, velocidad_maxima)
	return velocidad_inicial * masa_balon


## Libera el balón al hueco mediante un impulso físico limpio con salida tensa y asentamiento orgánico
## en el segundo tramo para que el receptor controle en carrera.
func liberar_al_hueco(
	impulso: Vector3,
	punto_objetivo: Vector3,
	equipo_origen: int = -1,
	es_pase_pie_companero: bool = true,
	pasador: Node3D = null,
	vel_asentamiento: float = 3.6
) -> void:
	var origen_hueco: Vector3 = global_position
	liberar(impulso, equipo_origen, es_pase_pie_companero, pasador)
	_en_pase_hueco = true
	_pos_origen_hueco = origen_hueco
	_punto_objetivo_hueco = punto_objetivo
	_vel_asentamiento_hueco = clampf(vel_asentamiento, 2.4, 5.4)
	_tiempo_pase_hueco = 0.0
	# Fricción de rodadura para pase fluido en parqué de futsal
	linear_damp = 0.08
	angular_damp = 0.8


## Libera el balón en pase raso firme hacia los pies de un compañero con física reglamentaria de fútsal:
## - linear_damp = 0.08 (fricción de parqué veloz) y amortiguación angular (0.8)
## - anulación de componente vertical (Y = 0) para rodadura limpia a ras de suelo
## - registro de cesión intencional (es_cesion_pie_companero = true) y cómputo de toques en jugada
func liberar_pase_raso(impulso: Vector3, equipo_origen: int = 0, es_pase_pie_companero: bool = true, pasador: Node3D = null) -> void:
	var imp_raso: Vector3 = Vector3(impulso.x, 0.0, impulso.z)
	liberar(imp_raso, equipo_origen, es_pase_pie_companero, pasador)
	linear_damp = 0.08
	angular_damp = 0.8
	linear_velocity.y = 0.0


## Retorna true si el balón puede ser capturado por un jugador específico:
## - Mientras el saque no se haya ejecutado (`sacador_autorizado != null`), solo el sacador autorizado puede tomarlo.
## - Regla del Doble Toque (FIFA/IFAB): el pateador (`ultimo_ejecutor_saque`) NO puede volver a contactar
##   el balón hasta que `toques_en_jugada >= 2` (tocado por otro jugador o arquero).
## - Cooldown estricto de auto-recepción del pasador (`_t_bloqueo_pasador > 0.0` y `ultimo_pasador`).
func puede_ser_capturado_por(j: Jugador3D) -> bool:
	if sacador_autorizado != null and j == sacador_autorizado:
		return true
	if not puede_ser_capturado():
		return false
	if sacador_autorizado != null and j != sacador_autorizado:
		return false
	if en_saque_reglamentario and toques_en_jugada == 1 and ultimo_ejecutor_saque != null and j == ultimo_ejecutor_saque:
		return tiempo_desde_saque > 0.36
	if _t_bloqueo_pasador > 0.0 and ultimo_pasador != null and j == ultimo_pasador:
		return false
	return true


## Retorna true si el gol es válido según la regla de Tiro Libre Indirecto:
## Si `es_tiro_indirecto == true` y `toques_en_jugada == 1` (sin haber tocado a ningún otro jugador), el gol NO es válido.
func es_gol_valido_reglamentario() -> bool:
	return not (es_tiro_indirecto and toques_en_jugada <= 1)


## Notifica a la instancia de Porteria3D más cercana para deformar su red al impactar el balón
func _notificar_impacto_visual_red(pos_imp: Vector3, vel_imp: Vector3) -> void:
	if get_tree() == null:
		return
	var porterias: Array[Node] = get_tree().get_nodes_in_group("porteria")
	var mejor_p: Porteria3D = null
	var min_d: float = 5.0
	for n_p: Node in porterias:
		var p: Porteria3D = n_p as Porteria3D
		if p != null and is_instance_valid(p):
			var d: float = p.global_position.distance_to(pos_imp)
			if d < min_d:
				min_d = d
				mejor_p = p
	if mejor_p != null and mejor_p.has_method("registrar_impacto_red"):
		mejor_p.registrar_impacto_red(pos_imp, vel_imp)


## Amortigua drásticamente la velocidad del balón en la red interior para que caiga muerto
func _amortiguar_en_red() -> void:
	linear_velocity *= 0.15
	angular_velocity *= 0.15


## Evalúa geométricamente si el balón cruzó el plano de meta de cualquiera de las porterías
## Detección continua estricta mediante segmento pos_ant -> pos_act cruzando la línea de cal (|X| >= 20.02).
## Retorna 0 para arco derecho (gol de LOCAL), 1 para arco izquierdo (gol de VISITANTE), o -1 si no hubo gol.
func _evaluar_cruce_plano_meta(pos_ant: Vector3, _vel_ant: Vector3, pos_act: Vector3, _vel_act: Vector3) -> int:
	if esta_fuera_de_juego:
		return -1

	# ARCO DERECHO (X = 20.0, gol de LOCAL)
	if pos_ant.x < 20.00 and pos_act.x >= 20.00:
		var dx: float = pos_act.x - pos_ant.x
		var t: float = clampf((20.00 - pos_ant.x) / dx, 0.0, 1.0) if absf(dx) > 0.0001 else 0.5
		var y_cruce: float = lerpf(pos_ant.y, pos_act.y, t)
		var z_cruce: float = lerpf(pos_ant.z, pos_act.z, t)
		if Porteria3D.esta_dentro_marco_gol(y_cruce, z_cruce):
			return 0

	# ARCO IZQUIERDO (X = -20.0, gol de VISITANTE)
	if pos_ant.x > -20.00 and pos_act.x <= -20.00:
		var dx_izq: float = pos_act.x - pos_ant.x
		var t_izq: float = clampf((-20.00 - pos_ant.x) / dx_izq, 0.0, 1.0) if absf(dx_izq) > 0.0001 else 0.5
		var y_cruce_izq: float = lerpf(pos_ant.y, pos_act.y, t_izq)
		var z_cruce_izq: float = lerpf(pos_ant.z, pos_act.z, t_izq)
		if Porteria3D.esta_dentro_marco_gol(y_cruce_izq, z_cruce_izq):
			return 1

	return -1


## Valida si el balón ingresó legítimamente a la portería desde el terreno de juego
## Detección Geométrica de Cruce de Plano estricta en |X| >= 20.02 (sin detección de rebote antes de línea)
func es_gol_valido_posicional(es_arco_derecho: bool) -> bool:
	if esta_fuera_de_juego:
		return false
	
	var pos: Vector3 = global_position
	var pos_ant: Vector3 = _pos_anterior_step if _pos_anterior_step != Vector3.ZERO else pos_previa
	
	if es_arco_derecho:
		if pos_ant.x < 20.00 and pos.x >= 20.00:
			var dx: float = pos.x - pos_ant.x
			var t: float = clampf((20.00 - pos_ant.x) / dx, 0.0, 1.0) if absf(dx) > 0.0001 else 0.5
			var y_cruce: float = lerpf(pos_ant.y, pos.y, t)
			var z_cruce: float = lerpf(pos_ant.z, pos.z, t)
			if Porteria3D.esta_dentro_marco_gol(y_cruce, z_cruce):
				_amortiguar_en_red()
				return true
		if pos.x >= 20.00 and Porteria3D.esta_dentro_marco_gol(pos.y, pos.z):
			_amortiguar_en_red()
			return true
	else:
		if pos_ant.x > -20.00 and pos.x <= -20.00:
			var dx: float = pos.x - pos_ant.x
			var t: float = clampf((-20.00 - pos_ant.x) / dx, 0.0, 1.0) if absf(dx) > 0.0001 else 0.5
			var y_cruce: float = lerpf(pos_ant.y, pos.y, t)
			var z_cruce: float = lerpf(pos_ant.z, pos.z, t)
			if Porteria3D.esta_dentro_marco_gol(y_cruce, z_cruce):
				_amortiguar_en_red()
				return true
		if pos.x <= -20.00 and Porteria3D.esta_dentro_marco_gol(pos.y, pos.z):
			_amortiguar_en_red()
			return true
			
	return false


## Retorna true si el balón puede ser capturado por un jugador
func puede_ser_capturado() -> bool:
	return _t_sin_captura <= 0.0 and not esta_fuera_de_juego


## Retorna true si el balón está actualmente bajo control de algún jugador
func esta_siendo_conducido() -> bool:
	return estado == EstadoBalon.CONDUCIDO and portador_actual != null and is_instance_valid(portador_actual)


## Aplica un impulso tridimensional al balón (despejes, rebotes de atajada).
func patear(fuerza: Vector3, equipo_origen: int = -1) -> void:
	liberar(fuerza, equipo_origen, false)


## Detiene por completo el movimiento lineal y rotacional del balón.
func detener() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_en_pase_hueco = false
	_efecto_magnus_activo = false
	_gol_ya_notificado = false


## Configura el balón en un punto específico para una reanudación reglamentaria indicando si es tiro indirecto
func configurar_saque_reglamentario(nueva_posicion: Vector3, autor_saque: Jugador3D = null, indirecto: bool = false) -> void:
	colocar_en_reanudacion(nueva_posicion)
	sacador_autorizado = autor_saque
	ultimo_ejecutor_saque = autor_saque
	equipo_ejecutor_saque = int(autor_saque.equipo) if autor_saque != null and "equipo" in autor_saque else -1
	es_tiro_indirecto = indirecto
	en_saque_reglamentario = (autor_saque != null)
	toques_en_jugada = 0
	tiempo_desde_saque = 0.0


## Coloca el balón en un punto específico para reanudación reglamentaria
func colocar_en_reanudacion(nueva_posicion: Vector3) -> void:
	_limpiar_portadores_previos(null)
	estado = EstadoBalon.LIBRE
	_en_pase_hueco = false
	_efecto_magnus_activo = false
	_gol_ya_notificado = false
	es_cesion_pie_companero = false
	equipo_cesion_pie = -1
	es_tiro_indirecto = false
	en_saque_reglamentario = false
	tiempo_desde_saque = 0.0
	toques_en_jugada = 0
	ultimo_ejecutor_saque = null
	equipo_ejecutor_saque = -1
	proviene_de_saque_banda_equipo = -1
	portero_ya_jugo_sin_rival = [false, false]
	porteros_soltaron_manos_sin_toque = [false, false]
	ultimo_pasador = null
	_t_bloqueo_pasador = 0.0
	sacador_autorizado = null
	linear_damp = amortiguacion_lineal
	portador_actual = null
	if collision_shape_3d:
		collision_shape_3d.set_deferred("disabled", false)
	freeze = false
	sleeping = false
	detener()
	var pos_ajustada: Vector3 = nueva_posicion
	pos_ajustada.y = maxf(pos_ajustada.y, obtener_radio_efectivo())
	global_position = pos_ajustada
	global_transform.origin = pos_ajustada
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), pos_ajustada))
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_t_cooldown_impacto_arquero = 0.65
	pos_previa = pos_ajustada
	_pos_anterior_step = pos_ajustada
	vel_previa = Vector3.ZERO
	_vel_anterior_step = Vector3.ZERO
	esta_fuera_de_juego = false


## Restablece la posición del balón y cancela toda fuerza acumulada.
func reiniciar_posicion(nueva_posicion: Vector3 = Vector3(0.0, 0.25, 0.0)) -> void:
	colocar_en_reanudacion(nueva_posicion)
