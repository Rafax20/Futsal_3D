class_name EntrenamientoPenales
extends Node3D

## Modo de Entrenamiento de Penales (Pateador y Arquero) estilo eFootball adaptado a FIFA Futsal 5v5.
## - Rol PATEADOR: encuadre simétrico centrado detrás del balón (6m o Doble Penalti 10m),
##   haz 3D cian #20E8C8 directo al arco mediante Swipe sin barra de potencia, pausa breve y carrera curva.
## - Rol PORTERO: exactamente la misma perspectiva detrás del lanzador con el arquero local de frente
##   marcado con cursor cian ▽ y mapeo 1:1 de swipe en pantalla en ventana previa al pie de apoyo.

enum EstadoDuelo {
	PENAL_SETUP,
	CARRERA_LANZADOR,
	POST_IMPACTO,
	TRANSICION_FADE
}

enum RolPenal {
	PATEADOR = 0,
	PORTERO = 1
}

enum PuntoPenal {
	SEIS_METROS = 0,
	DIEZ_METROS = 1
}

@export var duracion_fade: float = 0.30
@export var radio_balon: float = 0.143

@onready var camara: CamaraTransmision = $Camera3D as CamaraTransmision
@onready var balon: Balon3D = $Balon3D as Balon3D
@onready var area_gol_izq: Area3D = $PorteriaIzquierda/GoalTrigger as Area3D
@onready var area_gol_der: Area3D = $PorteriaDerecha/GoalTrigger as Area3D

@onready var local_0: Jugador3D = $Jugadores/Local_Pivot as Jugador3D
@onready var local_1: Jugador3D = $Jugadores/Local_AlaDer as Jugador3D
@onready var local_2: Jugador3D = $Jugadores/Local_AlaIzq as Jugador3D
@onready var local_3: Jugador3D = $Jugadores/Local_Cierre as Jugador3D
@onready var local_portero: Jugador3D = $Jugadores/Local_Portero as Jugador3D

@onready var vis_portero: Jugador3D = $Jugadores/Vis_Portero as Jugador3D
@onready var vis_0: Jugador3D = $Jugadores/Vis_Pivot as Jugador3D
@onready var vis_1: Jugador3D = $Jugadores/Vis_AlaIzq as Jugador3D
@onready var vis_2: Jugador3D = $Jugadores/Vis_AlaDer as Jugador3D

@onready var capa_trazo_swipe: Control = $UIEntrenamiento/CapaTrazoSwipe as Control
@onready var panel_ejecucion: Control = $UIEntrenamiento/PanelEjecucionPenal as Control
@onready var contenedor_botones_aux: Control = $UIEntrenamiento/PanelEjecucionPenal/ContenedorBotonesAux as Control
@onready var btn_elegir_lanzador: Button = $UIEntrenamiento/PanelEjecucionPenal/ContenedorBotonesAux/BotonElegirLanzador as Button
@onready var btn_estado_fisico: Button = $UIEntrenamiento/PanelEjecucionPenal/ContenedorBotonesAux/BotonEstadoFisico as Button
@onready var btn_toggle_guia: Button = $UIEntrenamiento/PanelEjecucionPenal/ContenedorBotonesAux/BotonToggleGuia as Button
@onready var label_guia_swipe: Label = $UIEntrenamiento/PanelEjecucionPenal/LabelGuiaSwipe as Label

@onready var btn_salir_menu: Button = $UIEntrenamiento/BarraSuperior/BotonSalir as Button
@onready var label_serie: Label = $UIEntrenamiento/BarraSuperior/PanelSerie/LabelSerie as Label
@onready var btn_cambiar_rol: Button = $UIEntrenamiento/BarraSuperior/BotonCambiarRol as Button
@onready var btn_distancia: Button = $UIEntrenamiento/BarraSuperior/BotonDistancia as Button
@onready var banner_resultado: PanelContainer = $UIEntrenamiento/BannerResultado as PanelContainer
@onready var label_resultado: Label = $UIEntrenamiento/BannerResultado/LabelResultado as Label
@onready var rect_fade: ColorRect = $UIEntrenamiento/FadeNegro as ColorRect

var estado_actual: int = EstadoDuelo.PENAL_SETUP
var _rol_actual: int = RolPenal.PATEADOR
var _punto_actual: int = PuntoPenal.SEIS_METROS
var _mostrar_guia_cian: bool = true

var _locales: Array[Jugador3D] = []
var _visitantes: Array[Jugador3D] = []
var _indice_lanzador_local: int = 0
var _indice_lanzador_vis: int = 0

var _lanzador_activo: Jugador3D = null
var _portero_activo: Jugador3D = null
var _pos_balon_penal: Vector3 = Vector3(14.0, 0.143, 0.0)
var _pos_centro_arco: Vector3 = Vector3(20.0, 0.0, 0.0)
var _lanzador_es_zurdo: bool = false

var _en_pausa_post_swipe: bool = false
var _t_pausa: float = 0.0
var _duracion_pausa: float = 0.36
var _t_carrera: float = 0.0
var _duracion_carrera: float = 0.68
var _pos_inicio_carrera: Vector3 = Vector3.ZERO
var _pos_impacto_carrera: Vector3 = Vector3.ZERO
var _impulso_pendiente: Vector3 = Vector3.ZERO
var _dir_tiro_pendiente: Vector3 = Vector3(1.0, 0.0, 0.0)
var _comba_pendiente: float = 0.0
var _t_vuelo_pendiente: float = 0.40

var _pausa_ia_previa: bool = false
var _t_pausa_ia: float = 0.0
var _pie_apoyo_plantado: bool = false
var _dive_ejecutado_en_duelo: bool = false
var _accion_gk_pendiente: Dictionary = {}

var _touch_id: int = -1
var _swipe_inicio_2d: Vector2 = Vector2.ZERO
var _swipe_actual_2d: Vector2 = Vector2.ZERO
var _swipe_tiempo_inicio: float = 0.0
var _capturando_swipe: bool = false
var _puntos_haz_3d: PackedVector3Array = PackedVector3Array()

var _resultado_resuelto: bool = false
var _atajada_detectada: bool = false
var _t_gracia_post_atajada: float = 0.0
var _ultimo_mensaje_atajada: String = ""
var _tiempo_post_impacto: float = 0.0
var _esperando_reset: bool = false

var _goles_pateador: int = 0
var _intentos_pateador: int = 0
var _atajadas_portero: int = 0
var _intentos_portero: int = 0
var _indice_fatiga_prueba: int = 0
var _y_tiro_pendiente: float = 0.85
var _signo_pantalla_gk: float = 0.0


func _ready() -> void:
	if GameManager:
		GameManager.partido_en_curso = false
		GameManager.reloj_neto_activo = false

	_inicializar_participantes()
	_conectar_senales()
	_preparar_duelo_penal(true)


func _inicializar_participantes() -> void:
	_locales.clear()
	for j_loc: Jugador3D in [local_0, local_1, local_2, local_3]:
		if j_loc != null:
			_locales.append(j_loc)
			j_loc.aplicar_uniforme_equipo(0)
			j_loc.finalizar_entrada_cancha()
			j_loc.es_controlado = false

	_visitantes.clear()
	for j_vis: Jugador3D in [vis_0, vis_1, vis_2]:
		if j_vis != null:
			_visitantes.append(j_vis)
			j_vis.aplicar_uniforme_equipo(1)
			j_vis.finalizar_entrada_cancha()
			j_vis.es_controlado = false

	if local_portero != null:
		local_portero.aplicar_uniforme_equipo(0)
		local_portero.posicion_tactica = "PORTERO"
		local_portero.es_arquero = true
		local_portero.es_controlado = false
		local_portero.finalizar_entrada_cancha()
		local_portero._configurar_hitboxes_anatomicas_portero()
		if not local_portero.atajada_realizada.is_connected(_on_atajada_realizada):
			local_portero.atajada_realizada.connect(_on_atajada_realizada)

	if vis_portero != null:
		vis_portero.aplicar_uniforme_equipo(1)
		vis_portero.posicion_tactica = "PORTERO"
		vis_portero.es_arquero = true
		vis_portero.es_controlado = false
		vis_portero.finalizar_entrada_cancha()
		vis_portero._configurar_hitboxes_anatomicas_portero()
		if not vis_portero.atajada_realizada.is_connected(_on_atajada_realizada):
			vis_portero.atajada_realizada.connect(_on_atajada_realizada)


func _conectar_senales() -> void:
	if btn_salir_menu:
		btn_salir_menu.pressed.connect(_on_salir_menu_pressed)
	if btn_cambiar_rol:
		btn_cambiar_rol.pressed.connect(_on_cambiar_rol_pressed)
	if btn_distancia:
		btn_distancia.pressed.connect(_on_distancia_pressed)
	if btn_elegir_lanzador:
		btn_elegir_lanzador.pressed.connect(_on_elegir_lanzador_pressed)
	if btn_estado_fisico:
		btn_estado_fisico.pressed.connect(_on_estado_fisico_pressed)
	if btn_toggle_guia:
		btn_toggle_guia.pressed.connect(_on_toggle_guia_pressed)

	if balon:
		if not balon.atajada_realizada.is_connected(_on_atajada_realizada):
			balon.atajada_realizada.connect(_on_atajada_realizada)
		if not balon.gol_detectado.is_connected(_on_balon_gol_detectado):
			balon.gol_detectado.connect(_on_balon_gol_detectado)
	if area_gol_der and not area_gol_der.body_entered.is_connected(_on_area_gol_body_entered.bind(true)):
		area_gol_der.body_entered.connect(_on_area_gol_body_entered.bind(true))
	if area_gol_izq and not area_gol_izq.body_entered.is_connected(_on_area_gol_body_entered.bind(false)):
		area_gol_izq.body_entered.connect(_on_area_gol_body_entered.bind(false))
	if capa_trazo_swipe and not capa_trazo_swipe.draw.is_connected(_on_capa_trazo_swipe_draw):
		capa_trazo_swipe.draw.connect(_on_capa_trazo_swipe_draw)
	if banner_resultado:
		banner_resultado.visible = false
	if rect_fade:
		rect_fade.color = Color(0.0, 0.0, 0.0, 0.0)
		rect_fade.visible = false


func _ocultar_todos_los_jugadores() -> void:
	var todos: Array[Jugador3D] = []
	for j_l: Jugador3D in _locales:
		todos.append(j_l)
	for j_v: Jugador3D in _visitantes:
		todos.append(j_v)
	if local_portero != null:
		todos.append(local_portero)
	if vis_portero != null:
		todos.append(vis_portero)

	for idx: int in range(todos.size()):
		var j: Jugador3D = todos[idx]
		if j == null:
			continue
		j.soltar_posesion()
		j.fijar_en_saque(false)
		j.configurar_guardia_penal_arquero(false)
		j._en_carrera_tiro_libre = false
		j.es_controlado = false
		j.set_congelado(true)
		j.velocity = Vector3.ZERO
		j.global_position = Vector3(-2.5 + float(idx) * 0.7, 0.0, -12.6)
		j.visible = false


func _preparar_duelo_penal(inmediato: bool = false) -> void:
	estado_actual = EstadoDuelo.PENAL_SETUP
	_en_pausa_post_swipe = false
	_t_pausa = 0.0
	_t_carrera = 0.0
	_pie_apoyo_plantado = false
	_dive_ejecutado_en_duelo = false
	_accion_gk_pendiente.clear()
	_signo_pantalla_gk = 0.0
	_y_tiro_pendiente = 0.85
	_capturando_swipe = false
	_touch_id = -1
	_puntos_haz_3d.clear()
	_resultado_resuelto = false
	_atajada_detectada = false
	_t_gracia_post_atajada = 0.0
	_ultimo_mensaje_atajada = ""
	_tiempo_post_impacto = 0.0
	_esperando_reset = false

	if banner_resultado:
		banner_resultado.visible = false

	_ocultar_todos_los_jugadores()

	var es_pateador: bool = (_rol_actual == RolPenal.PATEADOR)
	var dist_x: float = 14.0 if _punto_actual == PuntoPenal.SEIS_METROS else 10.0
	var r_b: float = balon.obtener_radio_efectivo() if (balon != null and balon.has_method("obtener_radio_efectivo")) else radio_balon

	if es_pateador:
		_pos_balon_penal = Vector3(dist_x, r_b, 0.0)
		_pos_centro_arco = Vector3(20.0, 0.0, 0.0)
		_lanzador_activo = _locales[posmod(_indice_lanzador_local, maxi(1, _locales.size()))] if not _locales.is_empty() else null
		_portero_activo = vis_portero
	else:
		_pos_balon_penal = Vector3(-dist_x, r_b, 0.0)
		_pos_centro_arco = Vector3(-20.0, 0.0, 0.0)
		_lanzador_activo = _visitantes[posmod(_indice_lanzador_vis, maxi(1, _visitantes.size()))] if not _visitantes.is_empty() else null
		_portero_activo = local_portero

	if balon != null:
		balon.detener()
		balon.esta_fuera_de_juego = false
		balon.sacador_autorizado = _lanzador_activo
		balon.global_position = _pos_balon_penal
		balon.pos_previa = _pos_balon_penal

	var pos_balon_plana: Vector3 = Vector3(_pos_balon_penal.x, 0.0, _pos_balon_penal.z)
	var dir_arco: Vector3 = (_pos_centro_arco - pos_balon_plana).normalized()
	var vec_der: Vector3 = Vector3(-dir_arco.z, 0.0, dir_arco.x).normalized()

	if _portero_activo != null:
		_portero_activo.visible = true
		_portero_activo.set_congelado(false)
		var x_gk: float = (19.72 if _punto_actual == PuntoPenal.SEIS_METROS else 16.80) if es_pateador else (-19.72 if _punto_actual == PuntoPenal.SEIS_METROS else -16.80)
		_portero_activo.configurar_guardia_penal_arquero(true, Vector3(x_gk, 0.0, 0.0), pos_balon_plana)
		_portero_activo.es_controlado = not es_pateador

	if _lanzador_activo != null:
		_lanzador_activo.visible = true
		_lanzador_activo.set_congelado(false)
		_lanzador_es_zurdo = (_lanzador_activo.posicion_tactica == "ALA_IZQ" or _lanzador_activo.dorsal == 10)
		var signo_pie: float = 1.0 if _lanzador_es_zurdo else -1.0
		var pos_anclaje: Vector3 = pos_balon_plana - dir_arco * 1.56 + vec_der * (0.72 * signo_pie)
		pos_anclaje.y = 0.0
		_lanzador_activo.fijar_en_saque(true, pos_anclaje)
		_lanzador_activo.rotation.y = atan2(-dir_arco.x, -dir_arco.z)
		_lanzador_activo.es_controlado = es_pateador
		if balon != null:
			_lanzador_activo.tomar_posesion(balon)
			balon.global_position = _pos_balon_penal
		_pos_inicio_carrera = pos_anclaje
		_pos_impacto_carrera = pos_balon_plana - dir_arco * 0.40 + vec_der * (0.18 * signo_pie)
		_aplicar_estamina_lanzador_prueba()

	if camara != null:
		camara.activar_camara_penal(_pos_balon_penal, _pos_centro_arco, inmediato)
		camara.make_current()
		camara.aplicar_lod_bias_personajes(0.0)

	if not es_pateador:
		_preparar_tiro_cpu_arquero(pos_balon_plana, dir_arco)
		_pausa_ia_previa = true
		_t_pausa_ia = 0.68
		_duracion_carrera = 0.94
		estado_actual = EstadoDuelo.CARRERA_LANZADOR
	else:
		_pausa_ia_previa = false
		_duracion_carrera = 0.68

	_actualizar_ui_rol()
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _aplicar_estamina_lanzador_prueba() -> void:
	if _lanzador_activo == null or not is_instance_valid(_lanzador_activo):
		return
	var vals_estamina: Array[float] = [100.0, 52.0, 18.0]
	var est_val: float = vals_estamina[posmod(_indice_fatiga_prueba, vals_estamina.size())]
	_lanzador_activo.establecer_estamina(est_val)


func _preparar_tiro_cpu_arquero(pos_balon_plana: Vector3, dir_arco: Vector3) -> void:
	var z_obj: float = randf_range(-1.32, 1.32)
	var y_obj: float = lerpf(0.22, 1.82, randf())
	_y_tiro_pendiente = y_obj
	var rapidez: float = randf_range(19.5, 25.4) if _punto_actual == PuntoPenal.SEIS_METROS else randf_range(21.5, 26.8)
	var punto_obj: Vector3 = Vector3(_pos_centro_arco.x, y_obj, z_obj)
	var dist_h: float = Vector2(punto_obj.x - pos_balon_plana.x, punto_obj.z - pos_balon_plana.z).length()
	var t_v: float = clampf(dist_h / maxf(1.0, rapidez), 0.23, 0.60)
	var vx: float = (punto_obj.x - _pos_balon_penal.x) / t_v
	var vz: float = (punto_obj.z - _pos_balon_penal.z) / t_v
	var vy: float = (punto_obj.y - _pos_balon_penal.y) / t_v + 0.5 * 9.8 * t_v
	var masa_b: float = balon.mass if (balon != null and balon.mass > 0.05) else 0.43
	_impulso_pendiente = Vector3(vx, vy, vz) * masa_b
	_dir_tiro_pendiente = Vector3(vx, vy, vz).normalized() if Vector3(vx, vy, vz).length_squared() > 0.01 else dir_arco
	_comba_pendiente = 0.0
	_t_vuelo_pendiente = t_v


func _actualizar_ui_rol() -> void:
	var es_pateador: bool = (_rol_actual == RolPenal.PATEADOR)
	var txt_punto: String = "6M" if _punto_actual == PuntoPenal.SEIS_METROS else "10M"

	if btn_cambiar_rol:
		btn_cambiar_rol.text = "🧤 ROL: PATEADOR" if es_pateador else "👟 ROL: ARQUERO"
	if btn_distancia:
		btn_distancia.text = "📏 PUNTO: PENAL 6M" if _punto_actual == PuntoPenal.SEIS_METROS else "📏 PUNTO: DOBLE PENAL 10M"

	if label_serie:
		if es_pateador:
			label_serie.text = "PATEADOR (%s)  •  GOLES: %d / %d" % [txt_punto, _goles_pateador, _intentos_pateador]
		else:
			label_serie.text = "ARQUERO (%s)  •  ATAJADAS: %d / %d" % [txt_punto, _atajadas_portero, _intentos_portero]

	if contenedor_botones_aux:
		contenedor_botones_aux.visible = (es_pateador and estado_actual == EstadoDuelo.PENAL_SETUP and not _en_pausa_post_swipe)

	if btn_elegir_lanzador and _lanzador_activo != null:
		var nom: String = _lanzador_activo.nombre_jugador if _lanzador_activo.nombre_jugador != "" else _lanzador_activo.posicion_tactica
		btn_elegir_lanzador.text = "👤 #%d %s (FIN %d • RES %d)" % [_lanzador_activo.dorsal, nom, int(roundf(_lanzador_activo.finalizacion)), int(roundf(_lanzador_activo.resistencia))]
	if btn_estado_fisico:
		var textos_est: Array[String] = ["⚡ FÍSICO: FRESCO 100%", "😓 FÍSICO: CANSADO 52%", "🥵 FÍSICO: AGOTADO 18%"]
		btn_estado_fisico.text = textos_est[posmod(_indice_fatiga_prueba, textos_est.size())]
	if btn_toggle_guia:
		btn_toggle_guia.text = "🎯 GUÍA TIRO: ON" if _mostrar_guia_cian else "🎯 GUÍA TIRO: OFF"

	if label_guia_swipe:
		if es_pateador:
			label_guia_swipe.text = "DESLIZA EN LÍNEA RECTA DESDE EL BALÓN HACIA LAS 6 ZONAS DEL ARCO"
		else:
			label_guia_swipe.text = "ELIGE LADO ANTES DEL PIE DE APOYO PARA ACHICAR ESPACIO (IZQ / CENTRO / DER)"


func _es_posicion_en_ui(pos_pantalla: Vector2) -> bool:
	for b: Button in [btn_salir_menu, btn_cambiar_rol, btn_distancia, btn_elegir_lanzador, btn_estado_fisico, btn_toggle_guia]:
		if b != null and is_instance_valid(b) and b.is_visible_in_tree():
			if b.get_global_rect().has_point(pos_pantalla):
				return true
	return false


func _input(event: InputEvent) -> void:
	if estado_actual == EstadoDuelo.TRANSICION_FADE or _esperando_reset:
		return

	if _rol_actual == RolPenal.PATEADOR:
		if estado_actual != EstadoDuelo.PENAL_SETUP or _en_pausa_post_swipe:
			return
		_manejar_input_pateador(event)
	else:
		if estado_actual == EstadoDuelo.CARRERA_LANZADOR or (estado_actual == EstadoDuelo.POST_IMPACTO and _tiempo_post_impacto <= 0.22 and not _dive_ejecutado_en_duelo):
			_manejar_input_portero(event)


func _manejar_input_pateador(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _es_posicion_en_ui(touch.position):
				return
			_iniciar_swipe_pateador(touch.index, touch.position)
		elif touch.index == _touch_id:
			_finalizar_swipe_pateador(touch.position)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _touch_id:
			_actualizar_swipe_pateador(drag.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _es_posicion_en_ui(mb.position):
					return
				_iniciar_swipe_pateador(-99, mb.position)
			elif _touch_id == -99:
				_finalizar_swipe_pateador(mb.position)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _touch_id == -99 and _capturando_swipe:
			_actualizar_swipe_pateador(mm.position)


func _iniciar_swipe_pateador(touch_id: int, pos: Vector2) -> void:
	_touch_id = touch_id
	_capturando_swipe = true
	_swipe_inicio_2d = pos
	_swipe_actual_2d = pos
	_swipe_tiempo_inicio = Time.get_ticks_msec() / 1000.0
	_puntos_haz_3d.clear()
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _actualizar_swipe_pateador(pos: Vector2) -> void:
	if not _capturando_swipe:
		return
	_swipe_actual_2d = pos
	var delta_v: Vector2 = _swipe_actual_2d - _swipe_inicio_2d
	if delta_v.length() >= 24.0:
		var dur_s: float = maxf(0.06, (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio)
		var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280.0, 720.0)
		var eval_p: Dictionary = TouchControls.evaluar_balistica_swipe_penal(
			_pos_balon_penal,
			_pos_centro_arco,
			camara,
			vp_size,
			_swipe_inicio_2d,
			_swipe_actual_2d,
			dur_s,
			0.0,
			balon,
			_lanzador_activo
		)
		_puntos_haz_3d = eval_p["puntos_3d"] as PackedVector3Array
	else:
		_puntos_haz_3d.clear()
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _finalizar_swipe_pateador(pos_final: Vector2) -> void:
	if not _capturando_swipe:
		return
	_capturando_swipe = false
	_touch_id = -1
	if pos_final != Vector2.ZERO:
		_swipe_actual_2d = pos_final

	var delta_v: Vector2 = _swipe_actual_2d - _swipe_inicio_2d
	if delta_v.length() < 30.0:
		_puntos_haz_3d.clear()
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()
		return

	var dur_s: float = maxf(0.06, (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio)
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280.0, 720.0)
	var eval_preview: Dictionary = TouchControls.evaluar_balistica_swipe_penal(
		_pos_balon_penal,
		_pos_centro_arco,
		camara,
		vp_size,
		_swipe_inicio_2d,
		_swipe_actual_2d,
		dur_s,
		0.0,
		balon,
		_lanzador_activo,
		false
	)
	var eval_p: Dictionary = TouchControls.evaluar_balistica_swipe_penal(
		_pos_balon_penal,
		_pos_centro_arco,
		camara,
		vp_size,
		_swipe_inicio_2d,
		_swipe_actual_2d,
		dur_s,
		0.0,
		balon,
		_lanzador_activo,
		true
	)
	_puntos_haz_3d = eval_preview["puntos_3d"] as PackedVector3Array
	_dir_tiro_pendiente = eval_p["dir_tiro_3d"] as Vector3
	var vel_vec: Vector3 = eval_p["vel_vector"] as Vector3
	var masa_b: float = balon.mass if (balon != null and balon.mass > 0.05) else 0.43
	_impulso_pendiente = vel_vec * masa_b
	_comba_pendiente = float(eval_p["comba_ajustada"])
	_t_vuelo_pendiente = float(eval_p["t_vuelo"])
	_y_tiro_pendiente = float(eval_p["y_objetivo"])

	if contenedor_botones_aux:
		contenedor_botones_aux.visible = false
	_en_pausa_post_swipe = true
	_t_pausa = 0.0
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _manejar_input_portero(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _es_posicion_en_ui(touch.position):
				return
			if _touch_id == -1:
				_touch_id = touch.index
				_swipe_inicio_2d = touch.position
		elif touch.index == _touch_id:
			_confirmar_orden_gk(touch.position - _swipe_inicio_2d, true)
			_touch_id = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _touch_id and drag.position.distance_to(_swipe_inicio_2d) >= 34.0:
			_confirmar_orden_gk(drag.position - _swipe_inicio_2d, false)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _es_posicion_en_ui(mb.position):
					return
				_touch_id = -99
				_swipe_inicio_2d = mb.position
			elif _touch_id == -99:
				_confirmar_orden_gk(mb.position - _swipe_inicio_2d, true)
				_touch_id = -1
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _touch_id == -99 and mm.position.distance_to(_swipe_inicio_2d) >= 34.0:
			_confirmar_orden_gk(mm.position - _swipe_inicio_2d, false)


func _confirmar_orden_gk(delta_2d: Vector2, al_soltar: bool) -> void:
	if delta_2d.length() < 24.0:
		return
	var u_lat: Vector3 = Vector3(0.0, 0.0, -1.0)
	if camara != null:
		var lat_c: Vector3 = camara.global_transform.basis.x
		lat_c.y = 0.0
		if lat_c.length_squared() > 0.001:
			u_lat = lat_c.normalized()
	_signo_pantalla_gk = signf(delta_2d.x) if absf(delta_2d.x) >= 26.0 else 0.0
	_accion_gk_pendiente = TouchControls.evaluar_swipe_arquero_penal(delta_2d, u_lat)
	if _pie_apoyo_plantado and not _dive_ejecutado_en_duelo and al_soltar:
		_disparar_estirada_usuario(0.92)


func _disparar_estirada_usuario(alcance: float = 1.0) -> void:
	if _dive_ejecutado_en_duelo or _portero_activo == null or _accion_gk_pendiente.is_empty():
		return
	_dive_ejecutado_en_duelo = true
	var dir_z: float = float(_accion_gk_pendiente.get("dir_z_mundo", 0.0))
	var nivel_h: int = int(_accion_gk_pendiente.get("nivel_altura", 1))
	_portero_activo.ejecutar_estirada_penal(dir_z, nivel_h, alcance, _y_tiro_pendiente)


func _physics_process(delta: float) -> void:
	if _rol_actual == RolPenal.PORTERO and estado_actual != EstadoDuelo.TRANSICION_FADE and capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()

	if _en_pausa_post_swipe and estado_actual == EstadoDuelo.PENAL_SETUP:
		_t_pausa += delta
		if _t_pausa >= _duracion_pausa:
			_en_pausa_post_swipe = false
			_t_carrera = 0.0
			_pie_apoyo_plantado = false
			estado_actual = EstadoDuelo.CARRERA_LANZADOR
			if _lanzador_activo != null:
				_lanzador_activo._en_carrera_tiro_libre = true
		return

	if estado_actual == EstadoDuelo.CARRERA_LANZADOR:
		_procesar_carrera_penal(delta)
	elif estado_actual == EstadoDuelo.POST_IMPACTO:
		_procesar_post_impacto(delta)


func _procesar_carrera_penal(delta: float) -> void:
	if _pausa_ia_previa:
		_t_pausa_ia -= delta
		if _t_pausa_ia <= 0.0:
			_pausa_ia_previa = false
			_t_carrera = 0.0
			if _lanzador_activo != null:
				_lanzador_activo._en_carrera_tiro_libre = true
		return

	_t_carrera += delta
	var progreso: float = clampf(_t_carrera / _duracion_carrera, 0.0, 1.0)
	if camara != null:
		camara.actualizar_dolly_carrera_tl(progreso)

	if _lanzador_activo != null:
		var d_base: Vector3 = (_pos_impacto_carrera - _pos_inicio_carrera)
		d_base.y = 0.0
		var curva_lat: Vector3 = Vector3.ZERO
		if d_base.length_squared() > 0.01:
			var d_n: Vector3 = d_base.normalized()
			var perp: Vector3 = Vector3(-d_n.z, 0.0, d_n.x)
			var signo_bow: float = -1.0 if _lanzador_es_zurdo else 1.0
			curva_lat = perp * signo_bow * sin(progreso * PI) * 0.26
		var pos_interp: Vector3 = _pos_inicio_carrera.lerp(_pos_impacto_carrera, progreso) + curva_lat
		_lanzador_activo._pos_anclaje_saque = pos_interp
		_lanzador_activo.global_position = pos_interp
		var mira: Vector3 = _pos_impacto_carrera - pos_interp
		mira.y = 0.0
		if mira.length_squared() > 0.002 and progreso < 0.80:
			_lanzador_activo.rotation.y = lerp_angle(_lanzador_activo.rotation.y, atan2(-mira.x, -mira.z), clampf(delta * 10.0, 0.0, 1.0))

		if progreso >= 0.72 and _lanzador_activo._t_anim_patada <= 0.0:
			_lanzador_activo._en_carrera_tiro_libre = false
			_lanzador_activo._t_anim_patada = 0.28

	if not _pie_apoyo_plantado and progreso >= 0.82:
		_pie_apoyo_plantado = true
		if _rol_actual == RolPenal.PATEADOR:
			_ejecutar_dive_ia_portero()
		else:
			if not _accion_gk_pendiente.is_empty():
				_disparar_estirada_usuario(1.0)

	if progreso >= 1.0:
		_ejecutar_impacto_penal()


func _ejecutar_dive_ia_portero() -> void:
	if _dive_ejecutado_en_duelo or _portero_activo == null:
		return
	_dive_ejecutado_en_duelo = true
	var adivina_lado: bool = randf() < 0.56
	var dir_z_gk: float = signf(_dir_tiro_pendiente.z) if (adivina_lado and absf(_dir_tiro_pendiente.z) > 0.04) else (-1.0 if randf() < 0.5 else 1.0)
	if randf() < 0.14:
		dir_z_gk = 0.0
	var nivel_h: int = 2 if _dir_tiro_pendiente.y > 0.12 else (1 if randf() < 0.5 else 0)
	_portero_activo.ejecutar_estirada_penal(dir_z_gk, nivel_h, randf_range(0.76, 1.0), _y_tiro_pendiente)


func _ejecutar_impacto_penal() -> void:
	estado_actual = EstadoDuelo.POST_IMPACTO
	_tiempo_post_impacto = 0.0
	_signo_pantalla_gk = 0.0
	_puntos_haz_3d.clear()
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()

	if _lanzador_activo != null:
		_lanzador_activo._en_carrera_tiro_libre = false
		_lanzador_activo._en_posicion_saque = false
		_lanzador_activo._t_anim_patada = 0.28
		_lanzador_activo.soltar_posesion()
		_lanzador_activo.rotation.y = atan2(-_dir_tiro_pendiente.x, -_dir_tiro_pendiente.z)
		_lanzador_activo.velocity = Vector3.ZERO

	if camara != null:
		camara.notificar_impacto_penal()

	var eq_tiro: int = 0 if _rol_actual == RolPenal.PATEADOR else 1
	if balon != null:
		balon.sacador_autorizado = null
		if absf(_comba_pendiente) > 0.04:
			balon.liberar_tiro_libre_swipe(_impulso_pendiente, _comba_pendiente, eq_tiro, camara, false, 0.0, _t_vuelo_pendiente)
		else:
			balon.liberar(_impulso_pendiente, eq_tiro, false)


func _procesar_post_impacto(delta: float) -> void:
	_tiempo_post_impacto += delta
	if _resultado_resuelto or _esperando_reset:
		return
	if balon == null or not is_instance_valid(balon):
		return

	var pos_b: Vector3 = balon.global_position
	var x_meta: float = _pos_centro_arco.x
	var cruzo_arco_obj: bool = ((x_meta > 0.0 and pos_b.x >= 20.02) or (x_meta < 0.0 and pos_b.x <= -20.02))
	if cruzo_arco_obj:
		if balon.es_gol_valido_posicional(x_meta > 0.0) or Porteria3D.esta_dentro_marco_gol(pos_b.y, pos_b.z):
			_resolver_resultado(true, "¡GOLAZO DE PENAL!" if _rol_actual == RolPenal.PATEADOR else "¡GOL RIVAL!", Color(0.25, 1.0, 0.55) if _rol_actual == RolPenal.PATEADOR else Color(1.0, 0.42, 0.35), 1.32)
			return
		else:
			_resolver_resultado(false, "¡AFUERA / AL PALO!" if _rol_actual == RolPenal.PATEADOR else "¡FUERA! FALLÓ EL RIVAL", Color(1.0, 0.55, 0.25) if _rol_actual == RolPenal.PATEADOR else Color(0.35, 0.96, 0.65), 1.20)
			return

	if _portero_activo != null and _portero_activo.tiene_balon_en_manos:
		_atajada_detectada = true
		_resolver_resultado(false, "¡ATRAPÓ EL ARQUERO!" if _rol_actual == RolPenal.PATEADOR else "¡ATRAPADÓN! BLOCASTE EL PENAL", Color(0.35, 0.85, 1.0) if _rol_actual == RolPenal.PATEADOR else Color(0.25, 1.0, 0.58), 1.25)
		return

	if _atajada_detectada:
		_t_gracia_post_atajada -= delta
		if _t_gracia_post_atajada <= 0.0:
			var txt_save: String = "¡ATAJADÓN! (%s)" % _ultimo_mensaje_atajada if _rol_actual == RolPenal.PORTERO else "¡ATAJÓ EL ARQUERO! (%s)" % _ultimo_mensaje_atajada
			_resolver_resultado(false, txt_save, Color(0.25, 1.0, 0.58) if _rol_actual == RolPenal.PORTERO else Color(0.45, 0.82, 1.0), 1.25)
			return

	if absf(pos_b.z) > 10.2 or absf(pos_b.x) > 20.6 or (_tiempo_post_impacto > 0.75 and balon.linear_velocity.length() < 0.30) or _tiempo_post_impacto > 2.35:
		if _atajada_detectada:
			_resolver_resultado(false, "¡ATAJADA!" if _rol_actual == RolPenal.PORTERO else "¡ATAJÓ EL ARQUERO!", Color(0.25, 1.0, 0.58) if _rol_actual == RolPenal.PORTERO else Color(0.45, 0.82, 1.0), 1.15)
		else:
			_resolver_resultado(false, "¡AL PALO / FUERA!" if _rol_actual == RolPenal.PATEADOR else "¡FALLÓ EL RIVAL!", Color(1.0, 0.55, 0.25) if _rol_actual == RolPenal.PATEADOR else Color(0.35, 0.96, 0.65), 1.15)


func _resolver_resultado(es_gol: bool, texto: String, color_texto: Color, espera_s: float) -> void:
	if _resultado_resuelto:
		return
	_resultado_resuelto = true
	_esperando_reset = true

	if _rol_actual == RolPenal.PATEADOR:
		_intentos_pateador += 1
		if es_gol:
			_goles_pateador += 1
	else:
		_intentos_portero += 1
		if not es_gol:
			_atajadas_portero += 1

	_actualizar_ui_rol()
	_mostrar_banner_resultado(texto, color_texto)
	if _rol_actual == RolPenal.PORTERO and _visitantes.size() > 0:
		_indice_lanzador_vis = (_indice_lanzador_vis + 1) % _visitantes.size()
	_programar_reset_con_fade(espera_s)


func _on_atajada_realizada(zona: String, nombre_arq: String) -> void:
	if estado_actual != EstadoDuelo.POST_IMPACTO or _resultado_resuelto:
		return
	_atajada_detectada = true
	_t_gracia_post_atajada = 0.42
	_ultimo_mensaje_atajada = "%s (%s)" % [nombre_arq, zona] if nombre_arq != "" else zona


func _on_balon_gol_detectado(equipo_que_anoto: int) -> void:
	if estado_actual != EstadoDuelo.POST_IMPACTO or _resultado_resuelto:
		return
	var arco_ok: bool = (_rol_actual == RolPenal.PATEADOR and equipo_que_anoto == 0) or (_rol_actual == RolPenal.PORTERO and equipo_que_anoto == 1)
	if not arco_ok:
		return
	_resolver_resultado(true, "¡GOLAZO DE PENAL!" if _rol_actual == RolPenal.PATEADOR else "¡GOL RIVAL!", Color(0.25, 1.0, 0.55) if _rol_actual == RolPenal.PATEADOR else Color(1.0, 0.42, 0.35), 1.32)


func _on_area_gol_body_entered(body: Node3D, es_porteria_derecha: bool) -> void:
	if estado_actual != EstadoDuelo.POST_IMPACTO or _resultado_resuelto or body != balon:
		return
	var arco_ok: bool = (_rol_actual == RolPenal.PATEADOR and es_porteria_derecha) or (_rol_actual == RolPenal.PORTERO and not es_porteria_derecha)
	if not arco_ok:
		return
	_resolver_resultado(true, "¡GOLAZO DE PENAL!" if _rol_actual == RolPenal.PATEADOR else "¡GOL RIVAL!", Color(0.25, 1.0, 0.55) if _rol_actual == RolPenal.PATEADOR else Color(1.0, 0.42, 0.35), 1.32)


func _mostrar_banner_resultado(texto: String, color_texto: Color) -> void:
	if label_resultado:
		label_resultado.text = texto
		label_resultado.add_theme_color_override("font_color", color_texto)
	if banner_resultado:
		banner_resultado.visible = true


func _programar_reset_con_fade(espera_antes_fade: float) -> void:
	var tw: Tween = create_tween()
	tw.tween_interval(espera_antes_fade)
	tw.tween_callback(Callable(self, "_iniciar_transicion_reset"))


func _iniciar_transicion_reset() -> void:
	estado_actual = EstadoDuelo.TRANSICION_FADE
	if rect_fade == null:
		_preparar_duelo_penal(true)
		return
	rect_fade.visible = true
	rect_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	var tw_fade: Tween = create_tween()
	tw_fade.tween_property(rect_fade, "color:a", 1.0, duracion_fade * 0.5).set_trans(Tween.TRANS_SINE)
	tw_fade.tween_callback(Callable(self, "_preparar_duelo_penal").bind(true))
	tw_fade.tween_property(rect_fade, "color:a", 0.0, duracion_fade * 0.5).set_trans(Tween.TRANS_SINE)
	tw_fade.tween_callback(func() -> void:
		if rect_fade:
			rect_fade.visible = false
	)


func _on_capa_trazo_swipe_draw() -> void:
	if capa_trazo_swipe == null or camara == null or not is_instance_valid(camara):
		return

	if _rol_actual == RolPenal.PATEADOR:
		if _mostrar_guia_cian and _puntos_haz_3d.size() >= 2 and estado_actual != EstadoDuelo.POST_IMPACTO:
			var u_lat: Vector3 = Vector3(camara.global_transform.basis.x.x, 0.0, camara.global_transform.basis.x.z)
			u_lat = u_lat.normalized() if u_lat.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
			TouchControls.dibujar_haz_penal_2d(capa_trazo_swipe, camara, _puntos_haz_3d, u_lat)
	else:
		if _portero_activo != null and is_instance_valid(_portero_activo) and estado_actual != EstadoDuelo.TRANSICION_FADE:
			if estado_actual != EstadoDuelo.POST_IMPACTO and not _portero_activo._arquero_en_compromiso_suelo():
				TouchControls.dibujar_guia_arquero_penal_2d(capa_trazo_swipe, camara, _portero_activo, _signo_pantalla_gk)
			var pos_cab: Vector3 = _portero_activo.global_position + Vector3(0.0, 2.20, 0.0)
			if not camara.is_position_behind(pos_cab):
				var p2d: Vector2 = camara.unproject_position(pos_cab)
				var pts: PackedVector2Array = PackedVector2Array([
					Vector2(p2d.x - 8.5, p2d.y - 12.0),
					Vector2(p2d.x + 8.5, p2d.y - 12.0),
					Vector2(p2d.x, p2d.y),
					Vector2(p2d.x - 8.5, p2d.y - 12.0)
				])
				capa_trazo_swipe.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2]]), Color(0.15, 0.94, 0.92, 0.28))
				capa_trazo_swipe.draw_polyline(pts, Color(0.15, 0.94, 0.92, 0.96), 2.2, true)


func _on_cambiar_rol_pressed() -> void:
	if estado_actual == EstadoDuelo.TRANSICION_FADE:
		return
	_rol_actual = RolPenal.PORTERO if _rol_actual == RolPenal.PATEADOR else RolPenal.PATEADOR
	_preparar_duelo_penal(true)


func _on_distancia_pressed() -> void:
	if estado_actual == EstadoDuelo.TRANSICION_FADE:
		return
	_punto_actual = PuntoPenal.DIEZ_METROS if _punto_actual == PuntoPenal.SEIS_METROS else PuntoPenal.SEIS_METROS
	_preparar_duelo_penal(true)


func _on_elegir_lanzador_pressed() -> void:
	if _rol_actual != RolPenal.PATEADOR or estado_actual != EstadoDuelo.PENAL_SETUP or _en_pausa_post_swipe:
		return
	if _locales.is_empty():
		return
	_indice_lanzador_local = (_indice_lanzador_local + 1) % _locales.size()
	_preparar_duelo_penal(true)


func _on_estado_fisico_pressed() -> void:
	if _rol_actual != RolPenal.PATEADOR or estado_actual != EstadoDuelo.PENAL_SETUP or _en_pausa_post_swipe:
		return
	_indice_fatiga_prueba = (_indice_fatiga_prueba + 1) % 3
	_aplicar_estamina_lanzador_prueba()
	_actualizar_ui_rol()


func _on_toggle_guia_pressed() -> void:
	_mostrar_guia_cian = not _mostrar_guia_cian
	_actualizar_ui_rol()
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()


func _on_salir_menu_pressed() -> void:
	if GameManager:
		GameManager.partido_en_curso = false
		GameManager.reloj_neto_activo = false
	get_tree().change_scene_to_file("res://scenes/ui/MenuEntrenamiento.tscn")
