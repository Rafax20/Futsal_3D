class_name EntrenamientoCorner
extends Node3D

## Modo de Entrenamiento de Tiro de Esquina (Córner Izquierda y Derecha) estilo eFootball adaptado a Futsal 5v5.
## Permite practicar desde ambos cuadrantes de esquina (Norte/Izquierda y Sur/Derecha):
## - Zona Izquierda (< 45%): dirección horizontal hacia primer palo / punto penal / segundo palo y altura de la columna cian.
## - Zona Derecha (>= 45%): Swipe & Hold reversible con curva Magnus (In-Swinger / Out-Swinger) y cinta balística 3D cian.
## - Botones superiores: Cambiar lado, Cambiar vista (Baja / Táctica), Elegir lanzador, Estrategia de pizarra y Córner corto.
## - Tras el golpeo: corte rápido a transmisión con diana amarilla/blanca >< en el punto de caída y remate aéreo de volea/cabeza.

enum EstadoCorner {
	CORNER_SETUP,
	LIVE_PLAY,
	TRANSICION_FADE
}

enum LadoCorner {
	IZQUIERDA_NORTE = 0,
	DERECHA_SUR = 1
}

enum RutinaCorner {
	SEGUNDO_PALO = 0,
	VOLEA_EXTERIOR = 1,
	BLOQUEO_PRIMER_PALO = 2
}

const COOLDOWN_GOLPEO_LANZADOR: float = 0.42
const LIMITE_POSESION_RIVAL_S: float = 2.0
const HISTERESIS_CURSOR_M: float = 1.0

@export var duracion_fade: float = 0.35
@export var radio_balon: float = 0.143

@onready var camara: CamaraTransmision = $Camera3D as CamaraTransmision
@onready var balon: Balon3D = $Balon3D as Balon3D
@onready var contenedor_jugadores: Node3D = $Jugadores as Node3D
@onready var area_gol_der: Area3D = $PorteriaDerecha/GoalTrigger as Area3D

@onready var kicker_0: Jugador3D = $Jugadores/Local_Pivot as Jugador3D
@onready var kicker_1: Jugador3D = $Jugadores/Local_AlaDer as Jugador3D
@onready var kicker_2: Jugador3D = $Jugadores/Local_AlaIzq as Jugador3D
@onready var kicker_3: Jugador3D = $Jugadores/Local_Cierre as Jugador3D

@onready var portero_rival: Jugador3D = $Jugadores/Vis_Portero as Jugador3D
@onready var def_1: Jugador3D = $Jugadores/Vis_Cierre as Jugador3D
@onready var def_2: Jugador3D = $Jugadores/Vis_AlaIzq as Jugador3D
@onready var def_3: Jugador3D = $Jugadores/Vis_AlaDer as Jugador3D

@onready var capa_trazo_swipe: Control = $UIEntrenamiento/CapaTrazoSwipe as Control
@onready var touch_controls: TouchControls = $UIEntrenamiento/TouchControls as TouchControls
@onready var panel_ejecucion: Control = $UIEntrenamiento/PanelEjecucionCorner as Control
@onready var contenedor_botones_aux: Control = $UIEntrenamiento/PanelEjecucionCorner/ContenedorBotonesAux as Control
@onready var btn_cambiar_vista: Button = $UIEntrenamiento/PanelEjecucionCorner/ContenedorBotonesAux/BotonCambiarVista as Button
@onready var btn_elegir_lanzador: Button = $UIEntrenamiento/PanelEjecucionCorner/ContenedorBotonesAux/BotonElegirLanzador as Button
@onready var btn_estrategia: Button = $UIEntrenamiento/PanelEjecucionCorner/ContenedorBotonesAux/BotonEstrategia as Button
@onready var btn_corner_corto: Button = $UIEntrenamiento/PanelEjecucionCorner/ContenedorBotonesAux/BotonCornerCorto as Button
@onready var label_guia_swipe: Label = $UIEntrenamiento/PanelEjecucionCorner/LabelGuiaSwipe as Label
@onready var btn_salir_menu: Button = $UIEntrenamiento/BarraSuperior/BotonSalir as Button
@onready var btn_cambiar_lado: Button = $UIEntrenamiento/BarraSuperior/BotonCambiarLado as Button
@onready var banner_resultado: PanelContainer = $UIEntrenamiento/BannerResultado as PanelContainer
@onready var label_resultado: Label = $UIEntrenamiento/BannerResultado/LabelResultado as Label
@onready var rect_fade: ColorRect = $UIEntrenamiento/FadeNegro as ColorRect

var estado_actual: int = EstadoCorner.CORNER_SETUP
var _lado_actual: int = LadoCorner.IZQUIERDA_NORTE
var _rutina_actual: int = RutinaCorner.SEGUNDO_PALO
var _corner_corto_activo: bool = false
var _vista_tactica_alterna: bool = true
var _indice_lanzador: int = 2 # Local_AlaIzq (#10) por defecto
var _pos_diana_volta: Vector3 = Vector3(14.6, 0.04, 0.0)
var _mostrar_diana_volta: bool = true

var _locales: Array[Jugador3D] = []
var _defensores: Array[Jugador3D] = []
var _jugador_activo_actual: Jugador3D = null
var _base_forward_corner: Vector3 = Vector3(-0.7, 0.0, 0.7)
var _pos_fija_lanzador: Vector3 = Vector3.ZERO
var _direccion_apuntado_tactico: Vector3 = Vector3(-1.0, 0.0, 0.0)

var _disparo_realizado: bool = false
var _en_pausa_post_swipe: bool = false
var _tiempo_pausa_post_swipe: float = 0.0
var _duracion_pausa_post_swipe: float = 0.18
var _en_secuencia_carrera: bool = false
var _tiempo_carrera: float = 0.0
var _duracion_carrera: float = 0.56
var _pos_inicio_carrera: Vector3 = Vector3.ZERO
var _pos_impacto_carrera: Vector3 = Vector3.ZERO
var _dir_tiro_pendiente: Vector3 = Vector3(-1.0, 0.0, 0.0)
var _impulso_pendiente: Vector3 = Vector3.ZERO
var _comba_pendiente: float = 0.0
var _punto_caida_pendiente: Vector3 = Vector3(16.0, 0.143, 0.0)
var _t_vuelo_estimado_pendiente: float = 0.72

var _accion_tactica_pendiente: String = ""
var _potencia_tactica_pendiente: float = 0.55
var _subtipo_tactico_pendiente: int = 0
var _destino_tactico_pendiente: Vector3 = Vector3.ZERO
var _ejecutando_impacto_tactico: bool = false
var _vel_follow_through: Vector3 = Vector3.ZERO

var _kicker_en_cooldown: Jugador3D = null
var _t_cooldown_golpeo: float = 0.0
var _tiempo_post_impacto: float = 0.0
var _tiempo_posesion_defensiva: float = 0.0
var _tiempo_sin_movimiento_balon: float = 0.0
var _buscando_rebote: bool = false
var _t_reevaluar_cursor: float = 0.0
var _ultimo_mensaje_atajada: String = ""
var _goles_convertidos: int = 0
var _intentos_totales: int = 0

var _pan_touch_id: int = -1
var _pan_pos_previa: Vector2 = Vector2.ZERO
var _pan_pos_inicio: Vector2 = Vector2.ZERO
var _pan_tiempo_inicio: float = 0.0
var _capturando_swipe: bool = false
var _swipe_touch_id: int = -1
var _swipe_puntos: PackedVector2Array = PackedVector2Array()
var _swipe_tiempo_inicio: float = 0.0
var _potencia_swipe_actual: float = 0.0
var _comba_swipe_actual: float = 0.0
var _factor_altura_base_corner: float = 0.62
var _swipe_pos_actual: Vector2 = Vector2.ZERO
var _dir_salida_swipe: Vector2 = Vector2.ZERO
var _vel_pico_inicial_swipe: float = 0.0
var _puntos_arco_3d_preview: PackedVector3Array = PackedVector3Array()
var _puntos_arco_3d_bloqueado: PackedVector3Array = PackedVector3Array()


func _ready() -> void:
	add_to_group("entrenamiento_tiro_libre")
	if GameManager:
		GameManager.partido_en_curso = false
		GameManager.reloj_neto_activo = false

	_inicializar_jugadores()
	_conectar_senales()
	_actualizar_textos_botones_ui()
	_iniciar_setup_corner(true)


func _inicializar_jugadores() -> void:
	_locales.clear()
	for j_loc: Jugador3D in [kicker_0, kicker_1, kicker_2, kicker_3]:
		if j_loc != null:
			_locales.append(j_loc)
			j_loc.aplicar_uniforme_equipo(0)
			j_loc.finalizar_entrada_cancha()
			j_loc.es_controlado = false

	_defensores.clear()
	for j_def: Jugador3D in [def_1, def_2, def_3]:
		if j_def != null:
			_defensores.append(j_def)
			j_def.aplicar_uniforme_equipo(1)
			j_def.finalizar_entrada_cancha()

	if portero_rival != null:
		portero_rival.aplicar_uniforme_equipo(1)
		portero_rival.posicion_tactica = "PORTERO"
		portero_rival.es_arquero = true
		portero_rival.finalizar_entrada_cancha()
		portero_rival._configurar_hitboxes_anatomicas_portero()
		if not portero_rival.atajada_realizada.is_connected(_on_atajada_realizada):
			portero_rival.atajada_realizada.connect(_on_atajada_realizada)


func _conectar_senales() -> void:
	if btn_cambiar_vista:
		btn_cambiar_vista.pressed.connect(_on_cambiar_vista_pressed)
	if btn_elegir_lanzador:
		btn_elegir_lanzador.pressed.connect(_on_elegir_lanzador_pressed)
	if btn_estrategia:
		btn_estrategia.pressed.connect(_on_estrategia_pressed)
	if btn_corner_corto:
		btn_corner_corto.pressed.connect(_on_corner_corto_pressed)
	if btn_cambiar_lado:
		btn_cambiar_lado.pressed.connect(_on_cambiar_lado_pressed)
	if btn_salir_menu:
		btn_salir_menu.pressed.connect(_on_salir_menu_pressed)

	if balon:
		if not balon.atajada_realizada.is_connected(_on_atajada_realizada):
			balon.atajada_realizada.connect(_on_atajada_realizada)
		if not balon.balon_liberado.is_connected(_on_balon_liberado):
			balon.balon_liberado.connect(_on_balon_liberado)
		if not balon.gol_detectado.is_connected(_on_balon_gol_detectado):
			balon.gol_detectado.connect(_on_balon_gol_detectado)
	if area_gol_der and not area_gol_der.body_entered.is_connected(_on_area_gol_derecha_body_entered):
		area_gol_der.body_entered.connect(_on_area_gol_derecha_body_entered)
	if capa_trazo_swipe and not capa_trazo_swipe.draw.is_connected(_on_capa_trazo_swipe_draw):
		capa_trazo_swipe.draw.connect(_on_capa_trazo_swipe_draw)
	if banner_resultado:
		banner_resultado.visible = false
	if rect_fade:
		rect_fade.color = Color(0.0, 0.0, 0.0, 0.0)
		rect_fade.visible = false


func _pos_corner_actual() -> Vector3:
	var z_c: float = -9.65 if _lado_actual == LadoCorner.IZQUIERDA_NORTE else 9.65
	var r_b: float = balon.obtener_radio_efectivo() if (balon != null and balon.has_method("obtener_radio_efectivo")) else radio_balon
	return Vector3(19.65, r_b, z_c)


func _obtener_ejecutor() -> Jugador3D:
	if _locales.is_empty():
		return null
	return _locales[posmod(_indice_lanzador, _locales.size())]


func _obtener_nombre_rutina() -> String:
	match _rutina_actual:
		RutinaCorner.VOLEA_EXTERIOR:
			return "VOLEA FRONTAL"
		RutinaCorner.BLOQUEO_PRIMER_PALO:
			return "BLOQUEO 1° PALO"
		_:
			return "2° PALO"


func _actualizar_textos_botones_ui() -> void:
	if btn_cambiar_lado:
		btn_cambiar_lado.text = "⇄ LADO: IZQUIERDA" if _lado_actual == LadoCorner.IZQUIERDA_NORTE else "⇄ LADO: DERECHA"
	if btn_estrategia:
		btn_estrategia.text = "📋 JUGADA: %s" % _obtener_nombre_rutina()
	if btn_corner_corto:
		btn_corner_corto.text = "👟 CÓRNER LARGO" if _corner_corto_activo else "👟 CÓRNER CORTO"
	if btn_cambiar_vista:
		btn_cambiar_vista.text = "🎯 DIANA PISO: ON" if _mostrar_diana_volta else "🎯 DIANA PISO: OFF"


func _iniciar_setup_corner(inmediato: bool = false) -> void:
	estado_actual = EstadoCorner.CORNER_SETUP
	_vista_tactica_alterna = true
	_disparo_realizado = false
	_en_pausa_post_swipe = false
	_tiempo_pausa_post_swipe = 0.0
	_en_secuencia_carrera = false
	_tiempo_carrera = 0.0
	_accion_tactica_pendiente = ""
	_ejecutando_impacto_tactico = false
	_vel_follow_through = Vector3.ZERO
	_tiempo_post_impacto = 0.0
	_tiempo_posesion_defensiva = 0.0
	_tiempo_sin_movimiento_balon = 0.0
	_buscando_rebote = false
	_kicker_en_cooldown = null
	_t_cooldown_golpeo = 0.0
	_ultimo_mensaje_atajada = ""
	_factor_altura_base_corner = 0.62
	_pos_diana_volta = Vector3(14.8, 0.04, 0.0)
	_pan_touch_id = -1
	_capturando_swipe = false
	_swipe_puntos.clear()
	_swipe_pos_actual = Vector2.ZERO
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()

	var pos_c: Vector3 = _pos_corner_actual()
	var ejecutor: Jugador3D = _obtener_ejecutor()
	_jugador_activo_actual = ejecutor

	if balon != null:
		if balon.has_method("soltar_posesion"):
			balon.soltar_posesion()
		balon.sacador_autorizado = null
		balon.linear_velocity = Vector3.ZERO
		balon.angular_velocity = Vector3.ZERO
		balon.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		balon.freeze = true
		balon.sleeping = true
		balon.global_position = pos_c
		PhysicsServer3D.body_set_state(balon.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), pos_c))
		PhysicsServer3D.body_set_state(balon.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(balon.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		balon.configurar_saque_reglamentario(pos_c, ejecutor, false)
		balon.freeze = true

	var dir_base: Vector3 = Vector3(15.6 - pos_c.x, 0.0, -pos_c.z).normalized()
	_base_forward_corner = dir_base
	_direccion_apuntado_tactico = dir_base

	if ejecutor != null:
		var vec_der: Vector3 = Vector3(-dir_base.z, 0.0, dir_base.x).normalized()
		var pos_lanzador: Vector3 = Vector3(pos_c.x, 0.0, pos_c.z) - dir_base * 0.92 - vec_der * 0.28
		pos_lanzador.x = clampf(pos_lanzador.x, -21.0, 21.0)
		pos_lanzador.z = clampf(pos_lanzador.z, -11.2, 11.2)
		_pos_fija_lanzador = pos_lanzador
		ejecutor.soltar_posesion()
		ejecutor.set_congelado(false)
		_transferir_control_a(ejecutor)
		if balon != null:
			balon.sacador_autorizado = ejecutor
		ejecutor.fijar_en_saque(true, pos_lanzador)
		ejecutor.global_position = pos_lanzador
		ejecutor.velocity = Vector3.ZERO
		var dir_perfil: Vector3 = (dir_base * 0.88 + vec_der * 0.25).normalized()
		ejecutor.rotation.y = atan2(-dir_perfil.x, -dir_perfil.z)
		ejecutor.rotation.x = 0.0
		ejecutor.rotation.z = 0.0
		ejecutor._direccion_deseada = dir_base
		ejecutor.direccion_virtual = Vector2(dir_base.x, dir_base.z)

	_posicionar_formacion_corner(pos_c, dir_base, ejecutor)

	if panel_ejecucion:
		panel_ejecucion.visible = true
	if contenedor_botones_aux:
		contenedor_botones_aux.visible = true
	if btn_cambiar_lado:
		btn_cambiar_lado.visible = true
	if banner_resultado:
		banner_resultado.visible = false
	_aplicar_modo_vista(true, inmediato)
	_actualizar_textos_botones_ui()


func _posicionar_formacion_corner(pos_corner: Vector3, dir_base: Vector3, ejecutor: Jugador3D) -> void:
	var signo_z: float = -1.0 if _lado_actual == LadoCorner.IZQUIERDA_NORTE else 1.0
	var pos_c_plana: Vector3 = Vector3(pos_corner.x, 0.0, pos_corner.z)
	var pos_arco: Vector3 = Vector3(20.0, 0.0, 0.0)

	var slots_ataque: Array[Vector3] = []
	if _corner_corto_activo:
		slots_ataque.append(Vector3(16.9, 0.0, signo_z * 7.3))
	elif _rutina_actual == RutinaCorner.VOLEA_EXTERIOR:
		slots_ataque.append(Vector3(17.8, 0.0, signo_z * 1.35))
	elif _rutina_actual == RutinaCorner.BLOQUEO_PRIMER_PALO:
		slots_ataque.append(Vector3(17.8, 0.0, signo_z * 0.85))
	else:
		slots_ataque.append(Vector3(17.8, 0.0, signo_z * 1.50))

	if _rutina_actual == RutinaCorner.VOLEA_EXTERIOR:
		slots_ataque.append(Vector3(12.2, 0.0, signo_z * 1.15))
		slots_ataque.append(Vector3(16.6, 0.0, -signo_z * 1.45))
		slots_ataque.append(Vector3(5.5, 0.0, 0.0))
	elif _rutina_actual == RutinaCorner.BLOQUEO_PRIMER_PALO:
		slots_ataque.append(Vector3(14.2, 0.0, -signo_z * 0.45))
		slots_ataque.append(Vector3(17.4, 0.0, -signo_z * 2.15))
		slots_ataque.append(Vector3(5.5, 0.0, 0.0))
	else:
		slots_ataque.append(Vector3(17.6, 0.0, -signo_z * 2.45))
		slots_ataque.append(Vector3(13.4, 0.0, -signo_z * 0.75))
		slots_ataque.append(Vector3(5.5, 0.0, 0.0))

	var idx_at: int = 0
	for comp: Jugador3D in _locales:
		if comp == null or not is_instance_valid(comp) or comp == ejecutor:
			continue
		var p_at: Vector3 = slots_ataque[mini(idx_at, slots_ataque.size() - 1)]
		comp.soltar_posesion()
		comp.es_controlado = false
		comp.set_congelado(false)
		comp.fijar_en_saque(false)
		comp.global_position = p_at
		comp.velocity = Vector3.ZERO
		var mira_at: Vector3 = (pos_arco - p_at)
		mira_at.y = 0.0
		if mira_at.length_squared() > 0.01:
			comp.rotation.y = atan2(-mira_at.x, -mira_at.z)
		comp.es_opcion_de_pase = true
		comp._actualizar_indicador_control_visual()
		idx_at += 1

	var pos_corte_5m: Vector3 = pos_c_plana + dir_base * 5.15
	pos_corte_5m.x = clampf(pos_corte_5m.x, -19.2, 19.2)
	pos_corte_5m.z = clampf(pos_corte_5m.z, -9.4, 9.4)
	var slots_def: Array[Vector3] = [
		pos_corte_5m,
		Vector3(15.8, 0.0, 0.0),
		Vector3(17.6, 0.0, -signo_z * 1.65),
		Vector3(13.5, 0.0, signo_z * 1.45)
	]
	for i: int in range(_defensores.size()):
		var def: Jugador3D = _defensores[i]
		if def == null or not is_instance_valid(def):
			continue
		var p_def: Vector3 = slots_def[mini(i, slots_def.size() - 1)]
		if p_def.distance_to(pos_c_plana) < 5.05:
			p_def = pos_c_plana + dir_base * 5.15
		def.soltar_posesion()
		def.set_congelado(true)
		def.fijar_en_saque(false)
		def.global_position = p_def
		def.velocity = Vector3.ZERO
		var mira_def: Vector3 = (pos_c_plana - p_def)
		mira_def.y = 0.0
		if mira_def.length_squared() > 0.01:
			def.rotation.y = atan2(-mira_def.x, -mira_def.z)

	if portero_rival != null and is_instance_valid(portero_rival):
		var pos_gk: Vector3 = Vector3(19.35, 0.0, signo_z * 0.55)
		portero_rival.soltar_posesion()
		portero_rival.set_congelado(false)
		portero_rival.fijar_en_saque(false)
		portero_rival.global_position = pos_gk
		portero_rival.velocity = Vector3.ZERO
		var mira_gk: Vector3 = (pos_c_plana - pos_gk).normalized()
		portero_rival.rotation.y = atan2(-mira_gk.x, -mira_gk.z)


func _aplicar_modo_vista(_es_tactica: bool, inmediato: bool = false) -> void:
	# Estilo Volta FC 26: mantener siempre cámara elevada de transmisión con diana en piso y pase raso/bombeado
	_vista_tactica_alterna = true
	_capturando_swipe = false
	_swipe_puntos.clear()
	_swipe_pos_actual = Vector2.ZERO
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()

	if camara:
		camara.regresar_a_broadcast(0.0 if inmediato else 0.20)
	if capa_trazo_swipe:
		capa_trazo_swipe.visible = true
		capa_trazo_swipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		capa_trazo_swipe.queue_redraw()
	if touch_controls:
		touch_controls.visible = true
		touch_controls.set_process_input(true)
		touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transferir_control_a(_obtener_ejecutor())
	if label_guia_swipe:
		label_guia_swipe.visible = true
		label_guia_swipe.text = "JOYSTICK: MUEVE DIANA ⌾ Y APUNTA  •  PASE: RASO CORTO  •  PASE ▲ / HUECO ▲: BOMBEADO A LA DIANA"
	_actualizar_textos_botones_ui()


func _transferir_control_a(nuevo_jugador: Jugador3D) -> void:
	if nuevo_jugador == null or not is_instance_valid(nuevo_jugador):
		return
	_jugador_activo_actual = nuevo_jugador
	nuevo_jugador._asignar_control_a_este_jugador()


func _es_clic_sobre_ui_interactiva(pos_pantalla: Vector2) -> bool:
	var botones: Array[Button] = [
		btn_cambiar_vista,
		btn_elegir_lanzador,
		btn_estrategia,
		btn_corner_corto,
		btn_cambiar_lado,
		btn_salir_menu
	]
	for b: Button in botones:
		if b != null and b.is_visible_in_tree() and b.get_global_rect().has_point(pos_pantalla):
			return true
	if touch_controls != null and touch_controls.is_visible_in_tree():
		if touch_controls.joystick_base != null and touch_controls.joystick_base.is_visible_in_tree() and touch_controls.joystick_base.get_global_rect().grow(25.0).has_point(pos_pantalla):
			return true
		if touch_controls.botones_accion != null and touch_controls.botones_accion.is_visible_in_tree() and touch_controls.botones_accion.get_global_rect().grow(15.0).has_point(pos_pantalla):
			return true
		if touch_controls.has_method("_detectar_boton_tocado") and touch_controls._detectar_boton_tocado(pos_pantalla) != null:
			return true
	return false


func _input(event: InputEvent) -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe:
		return
	if _vista_tactica_alterna:
		if event is InputEventScreenTouch:
			var t_tac: InputEventScreenTouch = event
			if t_tac.pressed and not _es_clic_sobre_ui_interactiva(t_tac.position):
				_procesar_toque_tactil_pase(t_tac.position)
		elif event is InputEventMouseButton:
			var mb_tac: InputEventMouseButton = event
			if mb_tac.button_index == MOUSE_BUTTON_LEFT and mb_tac.pressed and not _es_clic_sobre_ui_interactiva(mb_tac.position):
				_procesar_toque_tactil_pase(mb_tac.position)
		return

	var view_w: float = get_viewport().get_visible_rect().size.x
	var limite_x_paneo: float = view_w * 0.45

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _es_clic_sobre_ui_interactiva(touch.position):
				return
			if touch.position.x < limite_x_paneo:
				_iniciar_paneo_camara(touch.index, touch.position)
			else:
				_iniciar_trazo_swipe(touch.index, touch.position)
		else:
			if touch.index == _pan_touch_id:
				_finalizar_paneo_camara(touch.position)
			elif touch.index == _swipe_touch_id:
				_finalizar_trazo_swipe(touch.position)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _pan_touch_id:
			_actualizar_paneo_camara(drag.position)
		elif _capturando_swipe and drag.index == _swipe_touch_id:
			_actualizar_trazo_swipe(drag.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _es_clic_sobre_ui_interactiva(mb.position):
					return
				if mb.position.x < limite_x_paneo:
					_iniciar_paneo_camara(-98, mb.position)
				else:
					_iniciar_trazo_swipe(-99, mb.position)
			else:
				if _pan_touch_id == -98:
					_finalizar_paneo_camara(mb.position)
				if _swipe_touch_id == -99:
					_finalizar_trazo_swipe(mb.position)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _pan_touch_id == -98:
			_actualizar_paneo_camara(mm.position)
		elif _capturando_swipe and _swipe_touch_id == -99:
			_actualizar_trazo_swipe(mm.position)


func _iniciar_paneo_camara(touch_id: int, pos: Vector2) -> void:
	_pan_touch_id = touch_id
	_pan_pos_previa = pos
	_pan_pos_inicio = pos
	_pan_tiempo_inicio = Time.get_ticks_msec() / 1000.0


func _actualizar_paneo_camara(pos: Vector2) -> void:
	var delta_x: float = pos.x - _pan_pos_previa.x
	var delta_y: float = pos.y - _pan_pos_previa.y
	_pan_pos_previa = pos
	var view_h: float = maxf(360.0, get_viewport().get_visible_rect().size.y)
	if camara != null:
		camara.ajustar_paneo_tiro_libre(-delta_x * 0.0022)
		camara.ajustar_altura_tiro_libre(-delta_y / (view_h * 0.34))
		_factor_altura_base_corner = camara.obtener_factor_altura_tl()
		var dir_apuntado: Vector3 = camara.obtener_direccion_apuntado_tl()
		dir_apuntado.y = 0.0
		dir_apuntado = dir_apuntado.normalized() if dir_apuntado.length_squared() > 0.01 else _base_forward_corner
		var pateador: Jugador3D = _obtener_ejecutor()
		if pateador != null and is_instance_valid(pateador) and balon != null:
			var vec_der: Vector3 = Vector3(-dir_apuntado.z, 0.0, dir_apuntado.x).normalized()
			var pos_lanzador: Vector3 = Vector3(balon.global_position.x, 0.0, balon.global_position.z) - dir_apuntado * 0.92 - vec_der * 0.28
			pos_lanzador.x = clampf(pos_lanzador.x, -21.0, 21.0)
			pos_lanzador.z = clampf(pos_lanzador.z, -11.2, 11.2)
			_pos_fija_lanzador = pos_lanzador
			pateador.global_position = pos_lanzador
			var dir_perfil: Vector3 = (dir_apuntado * 0.88 + vec_der * 0.25).normalized()
			pateador.rotation.y = atan2(-dir_perfil.x, -dir_perfil.z)
			pateador._direccion_deseada = dir_apuntado
			pateador.fijar_en_saque(true, pos_lanzador)
		if _capturando_swipe:
			_recalcular_metricas_swipe_en_vivo()
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()


func _finalizar_paneo_camara(pos: Vector2 = Vector2.ZERO) -> void:
	if _pan_touch_id != -1 and pos != Vector2.ZERO:
		var dur: float = (Time.get_ticks_msec() / 1000.0) - _pan_tiempo_inicio
		if pos.distance_to(_pan_pos_inicio) < 25.0 and dur < 0.40:
			_procesar_toque_tactil_pase(pos)
	_pan_touch_id = -1


func _iniciar_trazo_swipe(touch_id: int, pos: Vector2) -> void:
	_swipe_touch_id = touch_id
	_capturando_swipe = true
	_swipe_puntos.clear()
	_swipe_puntos.append(pos)
	_swipe_pos_actual = pos
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()
	_swipe_tiempo_inicio = Time.get_ticks_msec() / 1000.0
	_potencia_swipe_actual = 0.15
	_comba_swipe_actual = 0.0
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _actualizar_trazo_swipe(pos: Vector2) -> void:
	if not _capturando_swipe:
		return
	if _swipe_puntos.is_empty():
		_swipe_puntos.append(pos)
		_swipe_pos_actual = pos
	if pos.distance_to(_swipe_pos_actual) >= 1.5:
		_swipe_pos_actual = pos
		if _swipe_puntos.size() < 24 and pos.distance_to(_swipe_puntos[-1]) >= 4.0:
			_swipe_puntos.append(pos)
		_recalcular_metricas_swipe_en_vivo()
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()


func _recalcular_metricas_swipe_en_vivo() -> void:
	if _swipe_puntos.is_empty():
		return
	var p0: Vector2 = _swipe_puntos[0]
	var p1: Vector2 = _swipe_pos_actual
	var delta_vec: Vector2 = p1 - p0
	var cuerda_len: float = delta_vec.length()
	var t_retenido: float = maxf(0.02, (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio)

	if t_retenido <= 0.18 and cuerda_len > 12.0:
		_vel_pico_inicial_swipe = maxf(_vel_pico_inicial_swipe, cuerda_len / t_retenido)
	if cuerda_len < 18.0:
		_dir_salida_swipe = Vector2.ZERO
	elif _dir_salida_swipe == Vector2.ZERO and cuerda_len >= 26.0:
		var dir_cand: Vector2 = delta_vec.normalized()
		if dir_cand.y > -0.20:
			dir_cand = Vector2(dir_cand.x, -0.25).normalized()
		_dir_salida_swipe = dir_cand

	var view_rect: Rect2 = get_viewport().get_visible_rect()
	var factor_pos: float = clampf(cuerda_len / maxf(180.0, view_rect.size.y * 0.43), 0.12, 1.0)
	var factor_vel_ini: float = clampf((_vel_pico_inicial_swipe - 320.0) / 1850.0, 0.12, 1.0)
	var peso_hold: float = smoothstep(0.16, 0.34, t_retenido)
	_potencia_swipe_actual = clampf(lerpf(factor_pos * 0.65 + factor_vel_ini * 0.35, factor_pos, peso_hold), 0.12, 1.0)

	if cuerda_len >= 26.0 and _dir_salida_swipe.length_squared() > 0.1:
		var perp_der: Vector2 = Vector2(-_dir_salida_swipe.y, _dir_salida_swipe.x).normalized()
		var ratio_curva: float = delta_vec.dot(perp_der) / maxf(78.0, cuerda_len * 0.62)
		_comba_swipe_actual = clampf(ratio_curva * 1.55, -1.0, 1.0) if absf(ratio_curva) > 0.03 else 0.0
	else:
		_comba_swipe_actual = 0.0

	if cuerda_len >= 28.0:
		var dir_cam_c: Vector3 = camara.obtener_direccion_apuntado_tl() if camara != null else _base_forward_corner
		var lat_cam_c: Vector3 = camara.global_transform.basis.x if camara != null else Vector3(-dir_cam_c.z, 0.0, dir_cam_c.x)
		var eval_c: Dictionary = TouchControls.evaluar_balistica_swipe_corner(
			balon.global_position if balon != null else _pos_corner_actual(),
			dir_cam_c,
			lat_cam_c,
			view_rect.size,
			delta_vec,
			_potencia_swipe_actual,
			_comba_swipe_actual,
			_factor_altura_base_corner,
			balon,
			_obtener_ejecutor()
		)
		_puntos_arco_3d_preview = eval_c["puntos_3d"] as PackedVector3Array
		_punto_caida_pendiente = eval_c["punto_caida"] as Vector3
		_t_vuelo_estimado_pendiente = float(eval_c["t_vuelo"])
	else:
		_puntos_arco_3d_preview.clear()


func _finalizar_trazo_swipe(pos_final: Vector2 = Vector2.ZERO) -> void:
	if not _capturando_swipe:
		return
	_capturando_swipe = false
	_swipe_touch_id = -1
	if _swipe_puntos.is_empty():
		return
	if pos_final != Vector2.ZERO:
		_swipe_pos_actual = pos_final
	var p0: Vector2 = _swipe_puntos[0]
	var delta_vec: Vector2 = _swipe_pos_actual - p0
	var t_ret: float = (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio

	if delta_vec.length() < 32.0:
		_swipe_puntos.clear()
		_swipe_pos_actual = Vector2.ZERO
		_dir_salida_swipe = Vector2.ZERO
		_vel_pico_inicial_swipe = 0.0
		_puntos_arco_3d_preview.clear()
		_puntos_arco_3d_bloqueado.clear()
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()
		if t_ret < 0.38:
			_procesar_toque_tactil_pase(p0)
		return

	_recalcular_metricas_swipe_en_vivo()
	_puntos_arco_3d_bloqueado = _puntos_arco_3d_preview.duplicate()
	_puntos_arco_3d_preview.clear()

	var dir_cam_c: Vector3 = camara.obtener_direccion_apuntado_tl() if camara != null else _base_forward_corner
	var lat_cam_c: Vector3 = camara.global_transform.basis.x if camara != null else Vector3(-dir_cam_c.z, 0.0, dir_cam_c.x)
	var eval_c: Dictionary = TouchControls.evaluar_balistica_swipe_corner(
		balon.global_position if balon != null else _pos_corner_actual(),
		dir_cam_c,
		lat_cam_c,
		get_viewport().get_visible_rect().size,
		delta_vec,
		_potencia_swipe_actual,
		_comba_swipe_actual,
		_factor_altura_base_corner,
		balon,
		_obtener_ejecutor()
	)
	_punto_caida_pendiente = eval_c["punto_caida"] as Vector3
	_t_vuelo_estimado_pendiente = float(eval_c["t_vuelo"])
	_accion_tactica_pendiente = ""
	_iniciar_secuencia_carrera_y_golpeo(
		eval_c["dir_tiro_3d"] as Vector3,
		float(eval_c["rapidez_efectiva"]),
		float(eval_c["comba_ajustada"])
	)


func _procesar_toque_tactil_pase(pos_pantalla: Vector2) -> bool:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe or balon == null:
		return false
	var pateador: Jugador3D = _obtener_ejecutor()
	if pateador == null or camara == null:
		return false

	var ray_orig: Vector3 = camara.project_ray_origin(pos_pantalla)
	var ray_dir: Vector3 = camara.project_ray_normal(pos_pantalla)
	var mejor_comp: Jugador3D = null
	var min_d: float = 1.45
	for c: Jugador3D in _locales:
		if c == null or not is_instance_valid(c) or c == pateador:
			continue
		var pt_torso: Vector3 = c.global_position + Vector3(0.0, 0.9, 0.0)
		var proy: float = (pt_torso - ray_orig).dot(ray_dir)
		if proy > 0.5:
			var dist_ray: float = (ray_orig + ray_dir * proy).distance_to(pt_torso)
			if dist_ray < min_d:
				min_d = dist_ray
				mejor_comp = c
	if mejor_comp != null:
		return solicitar_accion_tactica_con_carrera(pateador, "TAP_PIE", 0.52, 0, mejor_comp.global_position)

	var hit_v: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_orig, ray_dir)
	if hit_v != null:
		var pt_suelo: Vector3 = hit_v as Vector3
		if pt_suelo.x >= 2.0 and pt_suelo.x <= 19.6 and absf(pt_suelo.z) <= 9.4:
			return solicitar_accion_tactica_con_carrera(pateador, "TAP_HUECO", 0.58, 0, pt_suelo)
	return false


func solicitar_accion_tactica_con_carrera(
	jugador: Jugador3D,
	tipo_accion: String,
	potencia: float,
	subtipo: int = 0,
	destino_tap: Vector3 = Vector3.ZERO
) -> bool:
	if _ejecutando_impacto_tactico or estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or balon == null:
		return false
	if jugador == null or not is_instance_valid(jugador) or jugador != _obtener_ejecutor():
		return false
	if _en_pausa_post_swipe or _en_secuencia_carrera:
		return true

	_accion_tactica_pendiente = tipo_accion
	_potencia_tactica_pendiente = potencia
	_subtipo_tactico_pendiente = subtipo
	_destino_tactico_pendiente = destino_tap
	var dir_aprox: Vector3 = _direccion_apuntado_tactico
	if (tipo_accion == "TAP_PIE" or tipo_accion == "TAP_HUECO") and destino_tap != Vector3.ZERO:
		var v_tap: Vector3 = destino_tap - balon.global_position
		v_tap.y = 0.0
		if v_tap.length_squared() > 0.01:
			dir_aprox = v_tap.normalized()
	elif dir_aprox.length_squared() < 0.01:
		dir_aprox = _base_forward_corner
	_duracion_pausa_post_swipe = 0.08
	_duracion_carrera = 0.48
	_iniciar_secuencia_carrera_y_golpeo(dir_aprox.normalized(), 12.0, 0.0)
	return true


func _iniciar_secuencia_carrera_y_golpeo(dir_tiro: Vector3, rapidez: float, comba: float) -> void:
	if balon == null:
		return
	if contenedor_botones_aux:
		contenedor_botones_aux.visible = false
	if btn_cambiar_lado:
		btn_cambiar_lado.visible = false
	if label_guia_swipe:
		label_guia_swipe.visible = false
	if _accion_tactica_pendiente == "":
		_duracion_pausa_post_swipe = 0.18
		_duracion_carrera = 0.56

	var pos_b: Vector3 = balon.global_position
	_dir_tiro_pendiente = dir_tiro
	_impulso_pendiente = dir_tiro * (rapidez * balon.mass)
	_comba_pendiente = comba
	_tiempo_pausa_post_swipe = 0.0
	_en_pausa_post_swipe = true
	_tiempo_carrera = 0.0
	_en_secuencia_carrera = false

	var ejecutor: Jugador3D = _obtener_ejecutor()
	if ejecutor != null and is_instance_valid(ejecutor):
		_pos_inicio_carrera = Vector3(ejecutor.global_position.x, 0.0, ejecutor.global_position.z)
		var dir_plana: Vector3 = Vector3(dir_tiro.x, 0.0, dir_tiro.z).normalized()
		if dir_plana.length_squared() < 0.01:
			dir_plana = _base_forward_corner
		var vec_der: Vector3 = Vector3(-dir_plana.z, 0.0, dir_plana.x).normalized()
		_pos_impacto_carrera = Vector3(pos_b.x, 0.0, pos_b.z) - dir_plana * 0.36 - vec_der * 0.22
		ejecutor._en_carrera_tiro_libre = false
		var dir_aprox: Vector3 = (_pos_impacto_carrera - _pos_inicio_carrera).normalized()
		if dir_aprox.length_squared() > 0.01:
			ejecutor.rotation.y = atan2(-dir_aprox.x, -dir_aprox.z)


func _physics_process(delta: float) -> void:
	if estado_actual == EstadoCorner.CORNER_SETUP:
		_procesar_setup_corner(delta)
	elif estado_actual == EstadoCorner.LIVE_PLAY:
		_procesar_live_play(delta)


func _procesar_setup_corner(delta: float) -> void:
	if not _disparo_realizado and not _en_secuencia_carrera and not _en_pausa_post_swipe:
		var ejecutor: Jugador3D = _obtener_ejecutor()
		if ejecutor != null and is_instance_valid(ejecutor):
			ejecutor.global_position = _pos_fija_lanzador
			ejecutor.velocity = Vector3.ZERO
			ejecutor._pos_anclaje_saque = _pos_fija_lanzador
			ejecutor.fijar_en_saque(true, _pos_fija_lanzador)
			if touch_controls != null:
				var joy: Vector2 = touch_controls.obtener_direccion_joystick()
				if joy.length_squared() > 0.04:
					_pos_diana_volta.x = clampf(_pos_diana_volta.x + joy.x * 8.2 * delta, 2.5, 19.3)
					_pos_diana_volta.z = clampf(_pos_diana_volta.z + joy.y * 8.2 * delta, -9.2, 9.2)
					var pos_b_c: Vector3 = balon.global_position if (balon != null and is_instance_valid(balon)) else _pos_corner_actual()
					var v_dir_d: Vector3 = Vector3(_pos_diana_volta.x - pos_b_c.x, 0.0, _pos_diana_volta.z - pos_b_c.z)
					if v_dir_d.length_squared() > 0.01:
						_direccion_apuntado_tactico = v_dir_d.normalized()
					ejecutor.rotation.y = lerp_angle(ejecutor.rotation.y, atan2(-_direccion_apuntado_tactico.x, -_direccion_apuntado_tactico.z), clampf(14.0 * delta, 0.0, 1.0))
					ejecutor._direccion_deseada = _direccion_apuntado_tactico
		if capa_trazo_swipe != null and capa_trazo_swipe.visible:
			capa_trazo_swipe.queue_redraw()
		return

	if _en_pausa_post_swipe:
		_tiempo_pausa_post_swipe += delta
		var ej_p: Jugador3D = _obtener_ejecutor()
		if ej_p != null and is_instance_valid(ej_p) and ej_p.visual != null:
			ej_p.visual.rotation.x = lerpf(ej_p.visual.rotation.x, -0.12, clampf(delta * 12.0, 0.0, 1.0))
		if _tiempo_pausa_post_swipe >= _duracion_pausa_post_swipe:
			_en_pausa_post_swipe = false
			_en_secuencia_carrera = true
			_tiempo_carrera = 0.0
			if ej_p != null and is_instance_valid(ej_p):
				ej_p._en_carrera_tiro_libre = true
				ej_p._fase_carrera = 0.0
		return

	if _en_secuencia_carrera:
		_tiempo_carrera += delta
		var prog: float = clampf(_tiempo_carrera / maxf(0.1, _duracion_carrera), 0.0, 1.0)
		var prog_esp: float = lerpf(prog, prog * prog, 0.45)
		if camara != null and not _vista_tactica_alterna:
			camara.actualizar_dolly_carrera_tl(prog)
		var ej_c: Jugador3D = _obtener_ejecutor()
		if ej_c != null and is_instance_valid(ej_c):
			var pos_i: Vector3 = _pos_inicio_carrera.lerp(_pos_impacto_carrera, prog_esp)
			pos_i.y = 0.0
			ej_c._pos_anclaje_saque = pos_i
			ej_c.global_position = pos_i
			if prog >= 0.74:
				ej_c.inclinacion_golpeo_tl = deg_to_rad(22.0)
				if ej_c._t_anim_patada <= 0.0:
					ej_c._en_carrera_tiro_libre = false
					ej_c._t_anim_patada = 0.28
		if prog >= 1.0:
			_en_secuencia_carrera = false
			_aplicar_impacto_post_carrera()


func _aplicar_impacto_post_carrera() -> void:
	if balon == null:
		return
	_disparo_realizado = true
	_tiempo_post_impacto = 0.0
	var ejecutor: Jugador3D = _obtener_ejecutor()
	var pos_b_exacta: Vector3 = balon.global_position
	var dir_inercia: Vector3 = (_pos_impacto_carrera - _pos_inicio_carrera)
	dir_inercia.y = 0.0
	dir_inercia = dir_inercia.normalized() if dir_inercia.length_squared() > 0.01 else Vector3(_dir_tiro_pendiente.x, 0.0, _dir_tiro_pendiente.z).normalized()
	_vel_follow_through = dir_inercia * 2.8

	if ejecutor != null and is_instance_valid(ejecutor):
		ejecutor._en_carrera_tiro_libre = false
		ejecutor.fijar_en_saque(true, Vector3(ejecutor.global_position.x, 0.0, ejecutor.global_position.z))
		ejecutor._t_anim_patada = 0.28
		ejecutor.rotation.y = atan2(-_dir_tiro_pendiente.x, -_dir_tiro_pendiente.z)
		ejecutor.velocity = Vector3.ZERO

	if _accion_tactica_pendiente != "":
		var acc: String = _accion_tactica_pendiente
		_accion_tactica_pendiente = ""
		_ejecutando_impacto_tactico = true
		if camara != null:
			camara.notificar_impacto_tiro_libre()
		var es_lob_diana: bool = (acc == "PASE" and _subtipo_tactico_pendiente == Jugador3D.TipoPase.ELEVADO) or (acc == "HUECO" and _subtipo_tactico_pendiente == Jugador3D.TipoHueco.FILTRADO_ELEVADO)
		if es_lob_diana:
			var d_horiz: float = Vector2(_pos_diana_volta.x - pos_b_exacta.x, _pos_diana_volta.z - pos_b_exacta.z).length()
			var t_vuelo_d: float = clampf(d_horiz / 15.5, 0.52, 1.05)
			var vx_d: float = (_pos_diana_volta.x - pos_b_exacta.x) / t_vuelo_d
			var vz_d: float = (_pos_diana_volta.z - pos_b_exacta.z) / t_vuelo_d
			var vy_d: float = (0.143 - pos_b_exacta.y) / t_vuelo_d + 0.5 * 9.8 * t_vuelo_d
			var masa_bd: float = balon.mass if (balon != null and balon.mass > 0.05) else 0.43
			var impulso_d: Vector3 = Vector3(vx_d, vy_d, vz_d) * masa_bd
			var dir_flat_d: Vector3 = Vector3(vx_d, 0.0, vz_d).normalized()
			if ejecutor != null and is_instance_valid(ejecutor):
				ejecutor._en_posicion_saque = false
				ejecutor.fijar_en_saque(false)
				ejecutor.soltar_posesion()
				if dir_flat_d.length_squared() > 0.01:
					ejecutor.rotation.y = atan2(-dir_flat_d.x, -dir_flat_d.z)
			balon.sacador_autorizado = null
			balon.liberar(impulso_d, 0, false)
			_iniciar_live_play("¡CENTRO BOMBEADO A LA DIANA!")
			if touch_controls != null:
				touch_controls.activar_marcador_caida_corner(_pos_diana_volta, t_vuelo_d + 0.30)
			_desmarcar_atacantes_al_centro(_pos_diana_volta, t_vuelo_d)
			_ejecutando_impacto_tactico = false
			return

		if ejecutor != null and is_instance_valid(ejecutor):
			balon.sacador_autorizado = ejecutor
			if acc == "TAP_PIE" or acc == "TAP_HUECO":
				var d_tap: Vector3 = (_destino_tactico_pendiente - balon.global_position)
				d_tap.y = 0.0
				d_tap = d_tap.normalized() if d_tap.length_squared() > 0.01 else _base_forward_corner
				ejecutor.rotation.y = atan2(-d_tap.x, -d_tap.z)
				ejecutor._direccion_deseada = d_tap
				ejecutor.direccion_virtual = Vector2(d_tap.x, d_tap.z)
				ejecutor.tomar_posesion(balon)
				if acc == "TAP_HUECO":
					ejecutor.ejecutar_pase_hueco(0.58)
				else:
					ejecutor.ejecutar_pase(0.52, Jugador3D.TipoPase.RASO)
			else:
				var d_tac: Vector3 = _direccion_apuntado_tactico if _direccion_apuntado_tactico.length_squared() > 0.01 else _base_forward_corner
				ejecutor.rotation.y = atan2(-d_tac.x, -d_tac.z)
				ejecutor._direccion_deseada = d_tac
				ejecutor.direccion_virtual = Vector2(d_tac.x, d_tac.z)
				ejecutor.tomar_posesion(balon)
				balon.global_position = pos_b_exacta
				if acc == "PASE":
					ejecutor.ejecutar_pase(_potencia_tactica_pendiente, _subtipo_tactico_pendiente)
				elif acc == "HUECO":
					ejecutor.ejecutar_pase_hueco(_potencia_tactica_pendiente, _subtipo_tactico_pendiente)
				elif acc == "TIRO":
					ejecutor.ejecutar_tiro(_potencia_tactica_pendiente, _subtipo_tactico_pendiente)
		_ejecutando_impacto_tactico = false
		return

	if ejecutor != null and is_instance_valid(ejecutor):
		ejecutor.soltar_posesion()
	if camara != null:
		camara.notificar_impacto_tiro_libre()

	balon.sacador_autorizado = null
	var cam_activa: Camera3D = camara if camara != null else get_viewport().get_camera_3d()
	if absf(_comba_pendiente) > 0.04:
		balon.liberar_tiro_libre_swipe(_impulso_pendiente, _comba_pendiente, 0, cam_activa, false, 0.0, _t_vuelo_estimado_pendiente)
	else:
		balon.liberar(_impulso_pendiente, 0, false)

	_iniciar_live_play("¡CENTRO AL ÁREA!")
	if touch_controls != null:
		touch_controls.activar_marcador_caida_corner(_punto_caida_pendiente, clampf(_t_vuelo_estimado_pendiente + 0.35, 0.70, 1.65))
	_desmarcar_atacantes_al_centro(_punto_caida_pendiente, _t_vuelo_estimado_pendiente)

	var tw_trazo: Tween = create_tween()
	tw_trazo.tween_interval(0.15)
	tw_trazo.tween_callback(func() -> void:
		_swipe_puntos.clear()
		_swipe_pos_actual = Vector2.ZERO
		_dir_salida_swipe = Vector2.ZERO
		_vel_pico_inicial_swipe = 0.0
		_puntos_arco_3d_preview.clear()
		_puntos_arco_3d_bloqueado.clear()
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()
			if estado_actual == EstadoCorner.LIVE_PLAY:
				capa_trazo_swipe.visible = false
	)


func _desmarcar_atacantes_al_centro(p_caida: Vector3, t_vuelo: float) -> void:
	var ejecutor: Jugador3D = _obtener_ejecutor()
	var rematador: Jugador3D = null
	var min_d: float = 999.0
	for comp: Jugador3D in _locales:
		if comp == null or not is_instance_valid(comp) or comp == ejecutor:
			continue
		var d: float = comp.global_position.distance_to(p_caida)
		if d < min_d:
			min_d = d
			rematador = comp
	for comp: Jugador3D in _locales:
		if comp == null or not is_instance_valid(comp) or comp == ejecutor:
			continue
		if comp == rematador:
			comp.correr_al_espacio(p_caida, t_vuelo + 0.65)
		else:
			var destino_apoyo: Vector3 = p_caida.lerp(Vector3(17.5, 0.0, 0.0), 0.45)
			comp.correr_al_espacio(destino_apoyo, t_vuelo + 0.50)
	if rematador != null:
		_transferir_control_a(rematador)


func _on_balon_liberado() -> void:
	if estado_actual == EstadoCorner.CORNER_SETUP:
		_iniciar_live_play("¡BALÓN EN JUEGO!")


func _iniciar_live_play(motivo: String) -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP:
		return
	estado_actual = EstadoCorner.LIVE_PLAY
	_disparo_realizado = true
	_intentos_totales += 1
	_tiempo_post_impacto = 0.0
	_tiempo_posesion_defensiva = 0.0
	_tiempo_sin_movimiento_balon = 0.0
	_buscando_rebote = false
	_capturando_swipe = false
	_pan_touch_id = -1

	if contenedor_botones_aux:
		contenedor_botones_aux.visible = false
	if btn_cambiar_lado:
		btn_cambiar_lado.visible = false

	var ejecutor: Jugador3D = _obtener_ejecutor()
	if ejecutor != null and is_instance_valid(ejecutor):
		_kicker_en_cooldown = ejecutor
		_t_cooldown_golpeo = COOLDOWN_GOLPEO_LANZADOR

	for comp: Jugador3D in _locales:
		if comp != null and is_instance_valid(comp) and comp != ejecutor:
			comp.fijar_en_saque(false)
			comp.set_congelado(false)
			comp.set_physics_process(true)

	for def: Jugador3D in _defensores:
		if def != null and is_instance_valid(def):
			def.fijar_en_saque(false)
			def.set_congelado(false)
			def.set_physics_process(true)

	if capa_trazo_swipe:
		capa_trazo_swipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _puntos_arco_3d_bloqueado.size() < 2:
			capa_trazo_swipe.visible = false
		capa_trazo_swipe.queue_redraw()
	if touch_controls:
		touch_controls.visible = true
		touch_controls.set_process_input(true)
		touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if label_guia_swipe:
		label_guia_swipe.visible = true
		label_guia_swipe.text = "¡DISPUTA EL CENTRO! CARGA TIRO EN EL AIRE PARA VOLEA / CABEZAZO"
	_mostrar_banner_resultado(motivo)


func _procesar_live_play(delta: float) -> void:
	if balon == null or not is_instance_valid(balon):
		return
	_tiempo_post_impacto += delta
	_actualizar_cooldown_golpeo(delta)
	var pos_b: Vector3 = balon.global_position
	var vel_lineal: float = balon.linear_velocity.length()

	if absf(pos_b.x) >= 20.05:
		var dentro_marco: bool = Porteria3D.esta_dentro_marco_gol(pos_b.y, pos_b.z)
		if not dentro_marco:
			balon.esta_fuera_de_juego = true
			_iniciar_ciclo_fin_jugada("¡FUERA! NUEVO CÓRNER")
			return
	if absf(pos_b.z) > 10.08:
		_iniciar_ciclo_fin_jugada("¡FUERA DE BANDA!")
		return

	var portador: Jugador3D = null
	if balon.esta_siendo_conducido() and balon.portador_actual != null and is_instance_valid(balon.portador_actual):
		portador = balon.portador_actual as Jugador3D
	if portador != null and portador.equipo != Jugador3D.Equipo.LOCAL:
		if portador.tiene_balon_en_manos:
			_iniciar_ciclo_fin_jugada(_ultimo_mensaje_atajada if _ultimo_mensaje_atajada != "" else "¡ATAJADA DEL ARQUERO!")
			return
		_tiempo_posesion_defensiva += delta
		if _tiempo_posesion_defensiva >= LIMITE_POSESION_RIVAL_S:
			_iniciar_ciclo_fin_jugada("DESPEJE DEFENSIVO")
			return
	else:
		_tiempo_posesion_defensiva = 0.0

	if not _buscando_rebote and portador == null and _tiempo_post_impacto > 0.45 and vel_lineal < 8.0:
		_buscando_rebote = true
		_t_reevaluar_cursor = 0.0

	_actualizar_control_en_vivo(delta, portador)

	if vel_lineal < 0.15 and portador == null:
		_tiempo_sin_movimiento_balon += delta
		if _tiempo_sin_movimiento_balon >= 3.8:
			_iniciar_ciclo_fin_jugada("FIN DE LA JUGADA")
			return
	else:
		_tiempo_sin_movimiento_balon = 0.0


func _actualizar_cooldown_golpeo(delta: float) -> void:
	if _kicker_en_cooldown == null:
		return
	_t_cooldown_golpeo -= delta
	if _t_cooldown_golpeo > 0.0:
		if is_instance_valid(_kicker_en_cooldown):
			var factor_f: float = clampf(_t_cooldown_golpeo / COOLDOWN_GOLPEO_LANZADOR, 0.0, 1.0)
			var pos_ft: Vector3 = _kicker_en_cooldown.global_position + _vel_follow_through * factor_f * delta
			pos_ft.y = 0.0
			_kicker_en_cooldown._en_carrera_tiro_libre = (factor_f > 0.35)
			_kicker_en_cooldown._pos_anclaje_saque = pos_ft
			_kicker_en_cooldown.global_position = pos_ft
		return
	var kicker: Jugador3D = _kicker_en_cooldown
	_kicker_en_cooldown = null
	_vel_follow_through = Vector3.ZERO
	if is_instance_valid(kicker):
		kicker._en_carrera_tiro_libre = false
		kicker.fijar_en_saque(false)
		kicker.set_congelado(false)


func _actualizar_control_en_vivo(delta: float, portador: Jugador3D) -> void:
	var activo: Jugador3D = null
	for n_a: Node in get_tree().get_nodes_in_group("jugador_activo"):
		var j_a: Jugador3D = n_a as Jugador3D
		if j_a != null and j_a.equipo == Jugador3D.Equipo.LOCAL:
			activo = j_a
			break
	if activo != null:
		_jugador_activo_actual = activo

	if portador != null and portador.equipo == Jugador3D.Equipo.LOCAL:
		_buscando_rebote = false
		if portador != activo and portador.posicion_tactica != "PORTERO":
			_transferir_control_a(portador)
		return
	if not _buscando_rebote or portador != null:
		return
	_t_reevaluar_cursor -= delta
	if _t_reevaluar_cursor > 0.0:
		return
	_t_reevaluar_cursor = 0.20
	var ref: Jugador3D = activo if activo != null else _obtener_ejecutor()
	if ref == null:
		return
	var cercano: Jugador3D = ref.obtener_local_mas_cercano(balon.global_position)
	if cercano == null or cercano == activo:
		return
	var d_act: float = activo.global_position.distance_to(balon.global_position) if activo != null else INF
	if d_act - cercano.global_position.distance_to(balon.global_position) > HISTERESIS_CURSOR_M:
		_transferir_control_a(cercano)


func _on_capa_trazo_swipe_draw() -> void:
	if capa_trazo_swipe == null:
		return
	if _vista_tactica_alterna:
		if estado_actual == EstadoCorner.CORNER_SETUP and not _disparo_realizado and _mostrar_diana_volta and camara != null:
			TouchControls.dibujar_diana_volta_piso_2d(capa_trazo_swipe, camara, _pos_diana_volta)
		return
	var arco_3d: PackedVector3Array = _puntos_arco_3d_preview if _capturando_swipe else _puntos_arco_3d_bloqueado
	var mostrar_live: bool = (estado_actual == EstadoCorner.LIVE_PLAY and arco_3d.size() >= 2)
	if estado_actual != EstadoCorner.CORNER_SETUP and not mostrar_live:
		return

	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var x_divisoria: float = view_size.x * 0.45
	if estado_actual == EstadoCorner.CORNER_SETUP and not _disparo_realizado:
		var y_top: float = 75.0
		var y_bot: float = view_size.y - 54.0
		var y_cur: float = y_top
		while y_cur < y_bot:
			capa_trazo_swipe.draw_line(Vector2(x_divisoria, y_cur), Vector2(x_divisoria, minf(y_cur + 8.0, y_bot)), Color(0.45, 0.78, 1.0, 0.22), 1.5, true)
			y_cur += 18.0

	if camara != null and balon != null and is_instance_valid(balon):
		var pos_b: Vector3 = balon.global_position
		if not camara.is_position_behind(pos_b):
			var pos_b_2d: Vector2 = camara.unproject_position(pos_b)
			if estado_actual == EstadoCorner.CORNER_SETUP and arco_3d.size() < 2 and not _disparo_realizado:
				var dir_mira: Vector3 = camara.obtener_direccion_apuntado_tl()
				var alt_tope: float = lerpf(0.75, 3.15, clampf(_factor_altura_base_corner, 0.0, 1.0))
				var pos_tope: Vector3 = pos_b + dir_mira * 5.2 + Vector3(0.0, alt_tope, 0.0)
				if not camara.is_position_behind(pos_tope):
					var p_tope_2d: Vector2 = camara.unproject_position(pos_tope)
					var d_col: Vector2 = p_tope_2d - pos_b_2d
					var perp_col: Vector2 = Vector2(-d_col.y, d_col.x).normalized() if d_col.length_squared() > 0.01 else Vector2.RIGHT
					capa_trazo_swipe.draw_colored_polygon(PackedVector2Array([
						pos_b_2d - perp_col * 9.0,
						pos_b_2d + perp_col * 9.0,
						p_tope_2d + perp_col * 6.5,
						p_tope_2d - perp_col * 6.5
					]), Color(0.14, 0.90, 0.88, 0.34))
					capa_trazo_swipe.draw_line(pos_b_2d, p_tope_2d, Color(0.52, 0.98, 0.96, 0.58), 2.2, true)

			var ancho_bh: float = 92.0
			var alto_bh: float = 7.0
			var rect_bh: Rect2 = Rect2(pos_b_2d.x - ancho_bh * 0.5, pos_b_2d.y + 20.0, ancho_bh, alto_bh)
			capa_trazo_swipe.draw_rect(rect_bh, Color(0.05, 0.08, 0.12, 0.82), true)
			if arco_3d.size() >= 2:
				var pn: float = clampf(_potencia_swipe_actual, 0.0, 1.0)
				var col_g: Color = (
					Color(0.22, 0.90, 0.35, 0.95).lerp(Color(0.98, 0.85, 0.18, 0.96), pn * 2.0)
					if pn < 0.5
					else Color(0.98, 0.85, 0.18, 0.96).lerp(Color(0.98, 0.24, 0.18, 0.98), (pn - 0.5) * 2.0)
				)
				capa_trazo_swipe.draw_rect(Rect2(rect_bh.position.x, rect_bh.position.y, ancho_bh * pn, alto_bh), col_g, true)
			capa_trazo_swipe.draw_rect(rect_bh, Color(0.75, 0.92, 1.0, 0.72), false, 1.2)

	if arco_3d.size() < 2 or camara == null:
		return
	var pts_2d: PackedVector2Array = PackedVector2Array()
	for pt_3d: Vector3 in arco_3d:
		if not camara.is_position_behind(pt_3d):
			pts_2d.append(camara.unproject_position(pt_3d))
	if pts_2d.size() < 2:
		return
	var total_seg: int = pts_2d.size() - 1
	for i: int in range(total_seg):
		var pa: Vector2 = pts_2d[i]
		var pb: Vector2 = pts_2d[i + 1]
		var dab: Vector2 = pb - pa
		if dab.length_squared() < 0.01:
			continue
		var pab: Vector2 = Vector2(-dab.y, dab.x).normalized()
		var wa: float = lerpf(9.0, 2.75, float(i) / float(total_seg))
		var wb: float = lerpf(9.0, 2.75, float(i + 1) / float(total_seg))
		capa_trazo_swipe.draw_colored_polygon(PackedVector2Array([pa - pab * wa, pa + pab * wa, pb + pab * wb, pb - pab * wb]), Color(0.10, 0.88, 0.86, 0.48))
	capa_trazo_swipe.draw_polyline(pts_2d, Color(0.65, 0.99, 0.96, 0.88), 2.8, true)


func _on_cambiar_vista_pressed() -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe:
		return
	_mostrar_diana_volta = not _mostrar_diana_volta
	_actualizar_textos_botones_ui()
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _on_elegir_lanzador_pressed() -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe or _locales.is_empty():
		return
	_indice_lanzador = (_indice_lanzador + 1) % _locales.size()
	_iniciar_setup_corner(true)
	var ej: Jugador3D = _obtener_ejecutor()
	if ej != null:
		_mostrar_banner_resultado("LANZADOR: #%d %s" % [ej.dorsal, ej.nombre_jugador])


func _on_estrategia_pressed() -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe:
		return
	_rutina_actual = (_rutina_actual + 1) % 3
	_iniciar_setup_corner(true)
	_mostrar_banner_resultado("JUGADA DE CÓRNER: %s" % _obtener_nombre_rutina())


func _on_corner_corto_pressed() -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe:
		return
	_corner_corto_activo = not _corner_corto_activo
	_iniciar_setup_corner(true)
	_mostrar_banner_resultado("OPCIÓN DE CÓRNER CORTO ACTIVADA" if _corner_corto_activo else "RECEPTORES AL ÁREA")


func _on_cambiar_lado_pressed() -> void:
	if estado_actual != EstadoCorner.CORNER_SETUP or _disparo_realizado or _en_secuencia_carrera or _en_pausa_post_swipe:
		return
	_lado_actual = LadoCorner.DERECHA_SUR if _lado_actual == LadoCorner.IZQUIERDA_NORTE else LadoCorner.IZQUIERDA_NORTE
	_iniciar_setup_corner(false)


func _on_salir_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/MenuEntrenamiento.tscn")


func _on_atajada_realizada(zona: String, nombre_arquero: String) -> void:
	_ultimo_mensaje_atajada = "¡ATAJADA (%s) DE %s!" % [zona.to_upper(), nombre_arquero]
	_mostrar_banner_resultado(_ultimo_mensaje_atajada)
	if estado_actual == EstadoCorner.LIVE_PLAY:
		_buscando_rebote = true


func _on_balon_gol_detectado(es_arco_derecho: bool) -> void:
	if es_arco_derecho:
		_on_area_gol_derecha_body_entered(balon)


func _on_area_gol_derecha_body_entered(body: Node3D) -> void:
	if estado_actual != EstadoCorner.LIVE_PLAY or body != balon:
		return
	if not balon.es_gol_valido_posicional(true):
		return
	_goles_convertidos += 1
	_iniciar_ciclo_fin_jugada("¡¡GOOOOL DE CÓRNER!! (%d/%d)" % [_goles_convertidos, _intentos_totales])


func _mostrar_banner_resultado(texto: String) -> void:
	if banner_resultado and label_resultado:
		label_resultado.text = texto
		banner_resultado.visible = true


func _iniciar_ciclo_fin_jugada(motivo: String) -> void:
	if estado_actual == EstadoCorner.TRANSICION_FADE:
		return
	estado_actual = EstadoCorner.TRANSICION_FADE
	_disparo_realizado = false
	if touch_controls:
		touch_controls.visible = false
		touch_controls.set_process_input(false)
		touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if touch_controls.has_method("_soltar_joystick"):
			touch_controls._soltar_joystick()
	for comp: Jugador3D in _locales:
		if comp != null and is_instance_valid(comp):
			comp.detener_carrera_espacio()
	_mostrar_banner_resultado(motivo)

	if rect_fade == null:
		_iniciar_setup_corner(true)
		return
	rect_fade.visible = true
	rect_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	var tween: Tween = create_tween()
	tween.tween_interval(0.35)
	tween.tween_property(rect_fade, "color:a", 1.0, duracion_fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		if balon:
			balon.linear_velocity = Vector3.ZERO
			balon.angular_velocity = Vector3.ZERO
		_iniciar_setup_corner(true)
	)
	tween.tween_interval(0.12)
	tween.tween_property(rect_fade, "color:a", 0.0, duracion_fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		rect_fade.visible = false
	)
