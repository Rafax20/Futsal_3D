class_name EntrenamientoTiroLibre
extends Node3D

## Modo de Entrenamiento de Tiro Libre estilo eFootball Mobile.
## Orquesta el flujo continuo e iterativo:
## 1. SELECCION_POSICION: Vista cenital sobre el medio campo ofensivo; arrastre táctil del balón
##    (`InputEventScreenDrag` / ratón) restringido a los límites reglamentarios y botón "Confirmar".
## 2. FREE_KICK_SETUP (balón parado): Transición suave de cámara a perspectiva trasera baja (`CamaraTransmision`),
##    posicionamiento del lanzador, barrera rival a 5.0m y arquero bajo palos; disparo por trazo
##    táctil (Swipe) con potencia, elevación y efecto Magnus (`Balon3D.liberar_tiro_libre_swipe`),
##    y botones auxiliares ("Cambiar vista", "Elegir lanzador", "Cambio de posición").
## 3. TRANSICION_FADE: Detección automática de fin de jugada (gol, línea de fondo, banda, desvío/freno
##    < 0.5 m/s o 2.5s post-impacto) con fundido a negro (`ColorRect` + `Tween`) para reiniciar el ciclo.

enum EstadoEntrenamiento {
	SELECCION_POSICION,
	FREE_KICK_SETUP,
	LIVE_PLAY,
	TRANSICION_FADE
}

const ESCENA_JUGADOR_3D: PackedScene = preload("res://scenes/Jugador3D.tscn")

signal cuenta_regresiva_4s_actualizada(segundos_restantes: float, activa: bool)

@export_group("Límites Reglamentarios de Selección (Medio Campo Ofensivo)")
## Límite mínimo en X (línea central hacia campo rival).
@export var min_x_seleccion: float = 1.5
## Límite máximo en X (fuera del área penal de 6m que empieza en X = 14.0).
@export var max_x_seleccion: float = 13.8
## Límite lateral en Z (dentro de las bandas de ±10.0m).
@export var max_z_seleccion: float = 8.8
## Distancia reglamentaria de la barrera de futsal (5.0 metros).
@export var distancia_barrera: float = 5.0
## Radio del balón de fútsal ajustado anatómicamente al calzado (0.143 m para contacto perfecto con el parqué a Y = 0).
@export var radio_balon: float = 0.143
## Distancia fija de aproximación del pateador detrás del balón (1.5 metros).
@export var distancia_aproximacion_pateador: float = 1.5

@export_group("Reglas Oficiales FIFA/IFAB de Tiro Libre")
## Tiempo máximo reglamentario (segundos) para ejecutar el saque una vez autorizado.
@export var tiempo_saque: float = 4.0
## Indica si el tiro libre actual es indirecto (requiere al menos 2 toques antes de entrar al arco).
@export var es_tiro_indirecto: bool = false
## Cantidad de faltas acumuladas del rival (>= 6 activa Tiro Libre sin Barrera / Doble Penalti a 10m).
@export var faltas_acumuladas: int = 1

@export_group("Modo de Juego")
## En modo entrenamiento libre se desactiva el temporizador de 4s y se respeta la posición elegida de forma indefinida.
@export var es_modo_entrenamiento: bool = true

@export_group("Tiempos y Umbrales de Fin de Jugada")
## Velocidad lineal mínima (m/s) tras desvío/impacto para dar por concluida la jugada.
@export var umbral_velocidad_detencion: float = 0.5
## Tiempo máximo (segundos) desde que se patea el balón hasta reiniciar la jugada.
@export var tiempo_maximo_jugada: float = 2.5
## Duración (segundos) del fundido a negro (fade in / fade out).
@export var duracion_fade: float = 0.38

# Referencias a nodos 3D de la escena
@onready var camara: CamaraTransmision = $Camera3D as CamaraTransmision
@onready var balon: Balon3D = $Balon3D as Balon3D
@onready var contenedor_jugadores: Node3D = $Jugadores as Node3D
@onready var indicador_circulo_verde: Node3D = $IndicadorPosicionBalon as Node3D
@onready var area_gol_der: Area3D = ($PorteriaDerecha/GoalTrigger if has_node("PorteriaDerecha/GoalTrigger") else get_node_or_null("AreaGolDerecha")) as Area3D
@onready var area_gol_izq: Area3D = ($PorteriaIzquierda/GoalTrigger if has_node("PorteriaIzquierda/GoalTrigger") else get_node_or_null("AreaGolIzquierda")) as Area3D
@onready var timer_saque_4s: Timer = get_node_or_null("TimerSaque4s") as Timer

# Referencias a jugadores en escena
@onready var lanzador: Jugador3D = $Jugadores/Local_Pivot as Jugador3D
@onready var portero_rival: Jugador3D = $Jugadores/Vis_Portero as Jugador3D
@onready var def_barrera_1: Jugador3D = $Jugadores/Vis_Cierre as Jugador3D
@onready var def_barrera_2: Jugador3D = $Jugadores/Vis_AlaIzq as Jugador3D
@onready var def_barrera_3: Jugador3D = $Jugadores/Vis_AlaDer as Jugador3D
@onready var companero_banda: Jugador3D = get_node_or_null("Jugadores/Companero_Banda") as Jugador3D
@onready var companero_frontal: Jugador3D = get_node_or_null("Jugadores/Companero_Frontal") as Jugador3D

## Umbral de distancia a portería (m):
## Si la falta ocurre a > 15.0m, la vista por defecto es la táctica/cenital (orientada a la creación de juego).
## Si la falta está a <= 15.0m, la vista por defecto es la trasera OTS (con interfaz táctil de trazo de tiro curvo).
@export var umbral_distancia_remate: float = 15.0

# Referencias a la interfaz de usuario (CanvasLayer)
@onready var capa_trazo_swipe: Control = $UIEntrenamiento/CapaTrazoSwipe as Control
@onready var panel_seleccion: Control = $UIEntrenamiento/PanelSeleccionPosicion as Control
@onready var btn_confirmar: Button = $UIEntrenamiento/PanelSeleccionPosicion/BotonConfirmar as Button
@onready var label_coord_seleccion: Label = $UIEntrenamiento/PanelSeleccionPosicion/PanelInstruccion/LabelInstruccion as Label

@onready var panel_ejecucion: Control = $UIEntrenamiento/PanelEjecucionTiroLibre as Control
@onready var touch_controls: TouchControls = get_node_or_null("UIEntrenamiento/TouchControls") as TouchControls
@onready var contenedor_botones_aux: Control = get_node_or_null("UIEntrenamiento/PanelEjecucionTiroLibre/ContenedorBotonesAux") as Control

@onready var btn_cambiar_vista: Button = $UIEntrenamiento/PanelEjecucionTiroLibre/ContenedorBotonesAux/BotonCambiarVista as Button
@onready var btn_elegir_lanzador: Button = $UIEntrenamiento/PanelEjecucionTiroLibre/ContenedorBotonesAux/BotonElegirLanzador as Button
@onready var btn_cambio_posicion: Button = $UIEntrenamiento/PanelEjecucionTiroLibre/ContenedorBotonesAux/BotonCambioPosicion as Button
@onready var label_guia_swipe: Label = $UIEntrenamiento/PanelEjecucionTiroLibre/LabelGuiaSwipe as Label
@onready var barra_potencia_swipe: ProgressBar = get_node_or_null("UIEntrenamiento/PanelEjecucionTiroLibre/BarraPotenciaSwipe") as ProgressBar
@onready var panel_cuenta_4s: Control = get_node_or_null("UIEntrenamiento/PanelEjecucionTiroLibre/PanelCuenta4s") as Control
@onready var label_cuenta_4s: Label = get_node_or_null("UIEntrenamiento/PanelEjecucionTiroLibre/PanelCuenta4s/VBoxCuenta4s/LabelCuenta4s") as Label
@onready var barra_cuenta_4s: ProgressBar = get_node_or_null("UIEntrenamiento/PanelEjecucionTiroLibre/PanelCuenta4s/VBoxCuenta4s/BarraCuenta4s") as ProgressBar

@onready var btn_salir_menu: Button = $UIEntrenamiento/BarraSuperior/BotonSalir as Button
@onready var btn_modo_regla: Button = get_node_or_null("UIEntrenamiento/BarraSuperior/BotonModoRegla") as Button
@onready var label_resultado: Label = $UIEntrenamiento/BannerResultado/LabelResultado as Label
@onready var banner_resultado: PanelContainer = $UIEntrenamiento/BannerResultado as PanelContainer
@onready var rect_fade: ColorRect = $UIEntrenamiento/FadeNegro as ColorRect

# Estado de Continuidad de Juego en Vivo (Live Play) y Posesión
var _tiempo_posesion_defensiva: float = 0.0
var _limite_tiempo_posesion_defensiva: float = 1.5
var _tiempo_sin_movimiento_balon: float = 0.0
var _tiempo_banner_vivo: float = 0.0
const TIEMPO_MAX_LIVE_PLAY_S: float = 9.0

# Estado interno del entrenamiento y reglas FIFA/IFAB
var estado_actual: EstadoEntrenamiento = EstadoEntrenamiento.SELECCION_POSICION
var toques_en_jugada: int = 0
var _indice_modo_regla: int = 0
var _reproductor_silbato: AudioStreamPlayer = null
var _pos_falta_seleccionada: Vector3 = Vector3(9.5, 0.0, 0.0)
var _pos_ejecucion_efectiva: Vector3 = Vector3(9.5, 0.0, 0.0)
var _arrastrando_balon: bool = false
var _drag_touch_id: int = -1
var _vista_cenital_alterna: bool = false
var _base_forward_tl: Vector3 = Vector3(1.0, 0.0, 0.0)
var _pos_fija_lanzador: Vector3 = Vector3.ZERO
var _direccion_apuntado_tactico: Vector3 = Vector3(1.0, 0.0, 0.0)
var _indicador_cono_pase: Node3D = null
var _mesh_flecha_pase: MeshInstance3D = null
var _mat_cono_pase: StandardMaterial3D = null

# Estado de ejecución del disparo, pausa pre-carrera, carrera diagonal (~0.72s) y seguimiento post-impacto
var _disparo_realizado: bool = false
var _en_pausa_post_swipe_tl: bool = false
var _tiempo_pausa_post_swipe_tl: float = 0.0
var _duracion_pausa_post_swipe_tl: float = 0.22
var _en_secuencia_carrera_tl: bool = false
var _tiempo_carrera_tl: float = 0.0
var _duracion_carrera_tl: float = 0.72
var _pos_inicio_carrera_tl: Vector3 = Vector3.ZERO
var _pos_impacto_carrera_tl: Vector3 = Vector3.ZERO
var _dir_tiro_pendiente: Vector3 = Vector3(1.0, 0.0, 0.0)
var _impulso_pendiente: Vector3 = Vector3.ZERO
var _comba_pendiente: float = 0.0
var _es_cucharita_pendiente: bool = false
var _intensidad_folha_pendiente: float = 0.0
var _t_vuelo_estimado_pendiente: float = 0.60
var _accion_tactica_pendiente: String = ""
var _potencia_tactica_pendiente: float = 0.55
var _subtipo_tactico_pendiente: int = 0
var _destino_tactico_pendiente: Vector3 = Vector3.ZERO
var _ejecutando_impacto_tactico: bool = false
var _vel_follow_through_tl: Vector3 = Vector3.ZERO
var _tiempo_post_impacto: float = 0.0
var _goles_convertidos: int = 0
var _intentos_totales: int = 0

# Estado de Pantalla Dividida: Zona Izquierda (< 45%) Paneo de Cámara | Zona Derecha (>= 45%) Swipe Disparo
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
var _factor_altura_base_tl: float = 0.58
var _swipe_pos_actual: Vector2 = Vector2.ZERO
var _dir_salida_swipe: Vector2 = Vector2.ZERO
var _vel_pico_inicial_swipe: float = 0.0
var _puntos_arco_3d_preview: PackedVector3Array = PackedVector3Array()
var _puntos_arco_3d_bloqueado: PackedVector3Array = PackedVector3Array()

# Posiciones ancladas de la barrera actual
var _defensores_barrera: Array[Jugador3D] = []
var _posiciones_barrera: Array[Vector3] = []

# Control del usuario (espejo del cursor del motor: grupo "jugador_activo") y transición a LIVE_PLAY
const COOLDOWN_GOLPEO_LANZADOR: float = 0.45
const VENTANA_BARRERA_VIVA: float = 1.25
const LIMITE_POSESION_RIVAL_S: float = 2.0
const REGRESO_CAMARA_TRAS_TIRO_S: float = 1.20
const HISTERESIS_CURSOR_M: float = 1.0

var _jugador_activo_actual: Jugador3D = null
var _ultimo_mensaje_atajada: String = ""
var _kicker_en_cooldown: Jugador3D = null
var _t_cooldown_golpeo: float = 0.0
var _barrera_en_ventana: bool = false
var _t_ventana_barrera: float = 0.0
var _pos_origen_golpeo: Vector3 = Vector3.ZERO
var _buscando_rebote: bool = false
var _t_reevaluar_cursor: float = 0.0
var _regresar_camara_pendiente: bool = false
var _t_regreso_camara: float = 0.0


## Retorna true si la sesión actual se encuentra en Modo Entrenamiento
func es_entrenamiento_activo() -> bool:
	if es_modo_entrenamiento:
		return true
	if GameManager != null and not GameManager.partido_en_curso:
		return true
	return false


func _ready() -> void:
	add_to_group("entrenamiento_tiro_libre")
	if GameManager:
		GameManager.partido_en_curso = false
		GameManager.reloj_neto_activo = false
	
	_inicializar_silbato_arbitral()
	_inicializar_timer_saque_4s()
	_inicializar_jugadores_entrenamiento()
	_crear_indicador_cono_pase()
	_conectar_senales_ui()
	_actualizar_boton_modo_regla()
	
	if balon:
		if not balon.atajada_realizada.is_connected(_on_atajada_realizada):
			balon.atajada_realizada.connect(_on_atajada_realizada)
		if not balon.bloqueo_barrera_realizado.is_connected(_on_bloqueo_barrera_realizado):
			balon.bloqueo_barrera_realizado.connect(_on_bloqueo_barrera_realizado)
		if not balon.mano_cometida.is_connected(_on_mano_en_barrera):
			balon.mano_cometida.connect(_on_mano_en_barrera)
		# Instante exacto del impulso (trazo, Pase, Hueco o Tiro del motor real): FREE_KICK_SETUP -> LIVE_PLAY
		if not balon.balon_liberado.is_connected(_on_balon_liberado):
			balon.balon_liberado.connect(_on_balon_liberado)
		if not balon.gol_detectado.is_connected(_on_balon_gol_detectado):
			balon.gol_detectado.connect(_on_balon_gol_detectado)
	
	if area_gol_der and not area_gol_der.body_entered.is_connected(_on_area_gol_derecha_body_entered):
		area_gol_der.body_entered.connect(_on_area_gol_derecha_body_entered)
	if area_gol_izq and not area_gol_izq.body_entered.is_connected(_on_area_gol_izquierda_body_entered):
		area_gol_izq.body_entered.connect(_on_area_gol_izquierda_body_entered)
	
	if capa_trazo_swipe and not capa_trazo_swipe.draw.is_connected(_on_capa_trazo_swipe_draw):
		capa_trazo_swipe.draw.connect(_on_capa_trazo_swipe_draw)
	
	if banner_resultado:
		banner_resultado.visible = false
	if rect_fade:
		rect_fade.color = Color(0.0, 0.0, 0.0, 0.0)
		rect_fade.visible = false
	
	_entrar_estado_seleccion_posicion(true)


func _inicializar_silbato_arbitral() -> void:
	_reproductor_silbato = AudioStreamPlayer.new()
	_reproductor_silbato.name = "SilbatoArbitral"
	_reproductor_silbato.volume_db = -5.0
	add_child(_reproductor_silbato)
	var sample_rate: int = 22050
	var duracion: float = 0.42
	var total_muestras: int = int(sample_rate * duracion)
	var datos_pcm: PackedByteArray = PackedByteArray()
	datos_pcm.resize(total_muestras * 2)
	for i: int in range(total_muestras):
		var t: float = float(i) / float(sample_rate)
		var env: float = clampf(t / 0.02, 0.0, 1.0) * clampf((duracion - t) / 0.06, 0.0, 1.0)
		var mod_trino: float = 1.0 + 0.04 * sin(TAU * 28.0 * t)
		var onda: float = (sin(TAU * 2850.0 * mod_trino * t) * 0.65 + sin(TAU * 5700.0 * mod_trino * t) * 0.25) * env
		var muestra_i16: int = clampi(int(onda * 24000.0), -32767, 32767)
		datos_pcm.encode_s16(i * 2, muestra_i16)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = datos_pcm
	_reproductor_silbato.stream = wav


func _reproducir_pitido_arbitral() -> void:
	if _reproductor_silbato and is_instance_valid(_reproductor_silbato):
		_reproductor_silbato.play()


func _inicializar_timer_saque_4s() -> void:
	if timer_saque_4s == null:
		timer_saque_4s = Timer.new()
		timer_saque_4s.name = "TimerSaque4s"
		add_child(timer_saque_4s)
	timer_saque_4s.wait_time = tiempo_saque
	timer_saque_4s.one_shot = true
	if not timer_saque_4s.timeout.is_connected(_on_timer_saque_4s_timeout):
		timer_saque_4s.timeout.connect(_on_timer_saque_4s_timeout)


## Crea el indicador visual procedural de puntería (flecha de pase en el suelo)
func _crear_indicador_cono_pase() -> void:
	if _indicador_cono_pase != null and is_instance_valid(_indicador_cono_pase):
		return

	_indicador_cono_pase = Node3D.new()
	_indicador_cono_pase.name = "IndicadorConoPase"

	_mat_cono_pase = StandardMaterial3D.new()
	_mat_cono_pase.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_cono_pase.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cono_pase.albedo_color = Color(0.2, 0.85, 1.0, 0.85)
	_mat_cono_pase.cull_mode = BaseMaterial3D.CULL_DISABLED

	var imm: ImmediateMesh = ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat_cono_pase)

	var w_s: float = 0.16
	var z_start: float = 0.35
	var z_mid: float = 2.2
	var w_h: float = 0.48
	var z_tip: float = 3.2

	# Vertices del fuste (shaft) de la flecha
	var p1: Vector3 = Vector3(-w_s, 0.02, -z_start)
	var p2: Vector3 = Vector3(w_s, 0.02, -z_start)
	var p3: Vector3 = Vector3(w_s, 0.02, -z_mid)
	var p4: Vector3 = Vector3(-w_s, 0.02, -z_mid)

	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(p1)
	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(p2)
	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(p3)

	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(p1)
	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(p3)
	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(p4)

	# Vertices de la punta (arrow head)
	var h1: Vector3 = Vector3(-w_h, 0.02, -z_mid)
	var h2: Vector3 = Vector3(w_h, 0.02, -z_mid)
	var h3: Vector3 = Vector3(0.0, 0.02, -z_tip)

	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(h1)
	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(h2)
	imm.surface_set_normal(Vector3.UP)
	imm.surface_add_vertex(h3)

	imm.surface_end()

	_mesh_flecha_pase = MeshInstance3D.new()
	_mesh_flecha_pase.name = "MeshFlecha"
	_mesh_flecha_pase.mesh = imm
	_mesh_flecha_pase.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_indicador_cono_pase.add_child(_mesh_flecha_pase)

	add_child(_indicador_cono_pase)
	_indicador_cono_pase.visible = false


func _inicializar_jugadores_entrenamiento() -> void:
	if contenedor_jugadores == null:
		return

	_asegurar_companeros_equipo()

	for n: Node in contenedor_jugadores.get_children():
		var j: Jugador3D = n as Jugador3D
		if j == null:
			continue
		var eq_id: int = 1 if j.name.begins_with("Vis_") else 0
		j.aplicar_uniforme_equipo(eq_id)
		j.finalizar_entrada_cancha()
		j.es_controlado = (j == lanzador)
	
	_defensores_barrera.clear()
	_defensores_barrera.append(def_barrera_1)
	_defensores_barrera.append(def_barrera_2)
	_defensores_barrera.append(def_barrera_3)
	
	if portero_rival:
		portero_rival.posicion_tactica = "PORTERO"
		portero_rival.es_arquero = true
		portero_rival._configurar_hitboxes_anatomicas_portero()
		if not portero_rival.atajada_realizada.is_connected(_on_atajada_realizada):
			portero_rival.atajada_realizada.connect(_on_atajada_realizada)


## Instancia y configura dinámicamente a los dos compañeros de equipo (Companero_Banda y Companero_Frontal)
## con uniforme rojo (Local) para ofrecer líneas de pase viables durante el tiro libre.
func _asegurar_companeros_equipo() -> void:
	if contenedor_jugadores == null:
		return

	companero_banda = contenedor_jugadores.get_node_or_null("Companero_Banda") as Jugador3D
	if companero_banda == null:
		companero_banda = ESCENA_JUGADOR_3D.instantiate() as Jugador3D
		companero_banda.name = "Companero_Banda"
		companero_banda.posicion_tactica = "ALA_DER"
		companero_banda.dorsal = 7
		companero_banda.nombre_jugador = "C. Banda"
		contenedor_jugadores.add_child(companero_banda)

	companero_frontal = contenedor_jugadores.get_node_or_null("Companero_Frontal") as Jugador3D
	if companero_frontal == null:
		companero_frontal = ESCENA_JUGADOR_3D.instantiate() as Jugador3D
		companero_frontal.name = "Companero_Frontal"
		companero_frontal.posicion_tactica = "ALA_IZQ"
		companero_frontal.dorsal = 8
		companero_frontal.nombre_jugador = "F. Frontal"
		contenedor_jugadores.add_child(companero_frontal)

	for comp: Jugador3D in [companero_banda, companero_frontal]:
		if comp != null:
			comp.aplicar_uniforme_equipo(0)
			comp.finalizar_entrada_cancha()
			comp.es_controlado = false
			comp.set_congelado(true)


func _conectar_senales_ui() -> void:
	if btn_confirmar:
		btn_confirmar.pressed.connect(_on_confirmar_posicion_pressed)
	if btn_cambiar_vista:
		btn_cambiar_vista.pressed.connect(_on_cambiar_vista_pressed)
	if btn_elegir_lanzador:
		btn_elegir_lanzador.pressed.connect(_on_elegir_lanzador_pressed)
	if btn_cambio_posicion:
		btn_cambio_posicion.pressed.connect(_on_cambio_posicion_pressed)
	if btn_salir_menu:
		btn_salir_menu.pressed.connect(_on_salir_menu_pressed)
	if btn_modo_regla:
		btn_modo_regla.pressed.connect(_on_modo_regla_pressed)


func _on_modo_regla_pressed() -> void:
	if _en_secuencia_carrera_tl or _en_pausa_post_swipe_tl or estado_actual == EstadoEntrenamiento.TRANSICION_FADE:
		return
	_indice_modo_regla = (_indice_modo_regla + 1) % 3
	if _indice_modo_regla == 0:
		es_tiro_indirecto = false
		faltas_acumuladas = 1
	elif _indice_modo_regla == 1:
		es_tiro_indirecto = true
		faltas_acumuladas = 1
	else:
		es_tiro_indirecto = false
		faltas_acumuladas = 6
	_actualizar_boton_modo_regla()
	_actualizar_indicador_visual_balon()
	if estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP and not _disparo_realizado:
		_iniciar_estado_ejecucion()


func _actualizar_boton_modo_regla() -> void:
	if btn_modo_regla == null:
		return
	if faltas_acumuladas >= 6:
		btn_modo_regla.text = "⚖ MODO: 6ª FALTA (SIN BARRERA)"
	elif es_tiro_indirecto:
		btn_modo_regla.text = "⚖ MODO: TIRO INDIRECTO (2 TOQUES)"
	else:
		btn_modo_regla.text = "⚖ MODO: TIRO DIRECTO"


func _obtener_radio_balon_efectivo() -> float:
	if balon != null and is_instance_valid(balon) and balon.has_method("obtener_radio_efectivo"):
		return balon.obtener_radio_efectivo()
	return radio_balon


# ==============================================================================
# 1. ESTADO: SELECCIÓN INTERACTIVA DE POSICIÓN DE FALTA (VISTA CENITAL)
# ==============================================================================

func _entrar_estado_seleccion_posicion(inmediato: bool = false) -> void:
	estado_actual = EstadoEntrenamiento.SELECCION_POSICION
	if timer_saque_4s:
		timer_saque_4s.stop()
	cuenta_regresiva_4s_actualizada.emit(0.0, false)
	toques_en_jugada = 0
	_disparo_realizado = false
	_en_pausa_post_swipe_tl = false
	_tiempo_pausa_post_swipe_tl = 0.0
	_en_secuencia_carrera_tl = false
	_tiempo_carrera_tl = 0.0
	_accion_tactica_pendiente = ""
	_ejecutando_impacto_tactico = false
	_vel_follow_through_tl = Vector3.ZERO
	_intensidad_folha_pendiente = 0.0
	_tiempo_post_impacto = 0.0
	_tiempo_posesion_defensiva = 0.0
	_tiempo_sin_movimiento_balon = 0.0
	_tiempo_banner_vivo = 0.0
	_ultimo_mensaje_atajada = ""
	_jugador_activo_actual = lanzador
	_kicker_en_cooldown = null
	_t_cooldown_golpeo = 0.0
	_barrera_en_ventana = false
	_buscando_rebote = false
	_regresar_camara_pendiente = false
	_pan_touch_id = -1
	_capturando_swipe = false
	_arrastrando_balon = false
	_swipe_puntos.clear()
	_swipe_pos_actual = Vector2.ZERO
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()
	if _indicador_cono_pase:
		_indicador_cono_pase.visible = false
	if label_guia_swipe:
		label_guia_swipe.visible = false
	if touch_controls:
		touch_controls.visible = false
		touch_controls.set_process_input(false)
		touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if touch_controls.has_method("_soltar_joystick"):
			touch_controls._soltar_joystick()
	if barra_potencia_swipe:
		barra_potencia_swipe.visible = false
	if panel_cuenta_4s:
		panel_cuenta_4s.visible = false
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()

	if panel_seleccion:
		panel_seleccion.visible = true
	if panel_ejecucion:
		panel_ejecucion.visible = false
	if banner_resultado:
		banner_resultado.visible = false

	# Restablecer física del balón y sincronizarlo en el plano horizontal (Y = radio_balon) junto al indicador circular verde
	var hit_pos_inicial: Vector3 = Vector3(_pos_falta_seleccionada.x, 0.0, _pos_falta_seleccionada.z)
	_pos_falta_seleccionada = hit_pos_inicial
	_pos_ejecucion_efectiva = hit_pos_inicial
	var r_balon: float = _obtener_radio_balon_efectivo()
	var pos_balon_inicial: Vector3 = Vector3(hit_pos_inicial.x, r_balon, hit_pos_inicial.z)
	if balon:
		balon.configurar_saque_reglamentario(pos_balon_inicial, lanzador, es_tiro_indirecto)
		balon.sacador_autorizado = null
		balon.linear_velocity = Vector3.ZERO
		balon.angular_velocity = Vector3.ZERO
		balon.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		balon.freeze = true
		balon.global_position = pos_balon_inicial
	if indicador_circulo_verde:
		indicador_circulo_verde.global_position = Vector3(hit_pos_inicial.x, 0.02, hit_pos_inicial.z)

	_actualizar_indicador_visual_balon()

	# Apartar temporalmente al lanzador en espera mientras se elige el punto en vista cenital (NO se arrastra)
	if lanzador:
		lanzador.soltar_posesion()
		lanzador.fijar_en_saque(true, Vector3(-2.0, 0.0, 0.0))
		lanzador.look_at(Vector3(hit_pos_inicial.x, 0.0, hit_pos_inicial.z), Vector3.UP)
		lanzador.rotation.x = 0.0
		lanzador.rotation.z = 0.0
		lanzador.set_congelado(true)

	# Apartar a los compañeros de equipo sobre la banda en vista cenital
	if companero_banda:
		companero_banda.soltar_posesion()
		companero_banda.es_controlado = false
		companero_banda.fijar_en_saque(true, Vector3(2.5, 0.0, 7.8))
		companero_banda.look_at(Vector3(hit_pos_inicial.x, 0.0, hit_pos_inicial.z), Vector3.UP)
		companero_banda.rotation.x = 0.0
		companero_banda.rotation.z = 0.0
		companero_banda.set_congelado(true)

	if companero_frontal:
		companero_frontal.soltar_posesion()
		companero_frontal.es_controlado = false
		companero_frontal.fijar_en_saque(true, Vector3(6.5, 0.0, -7.8))
		companero_frontal.look_at(Vector3(hit_pos_inicial.x, 0.0, hit_pos_inicial.z), Vector3.UP)
		companero_frontal.rotation.x = 0.0
		companero_frontal.rotation.z = 0.0
		companero_frontal.set_congelado(true)

	for i: int in range(_defensores_barrera.size()):
		var def: Jugador3D = _defensores_barrera[i]
		if def:
			def.establecer_pose_barrera(false)
			def.fijar_en_saque(true, Vector3(17.5, 0.0, -5.5 + float(i) * 5.5))
			def.set_congelado(true)

	if portero_rival:
		portero_rival.soltar_posesion()
		portero_rival.fijar_en_saque(false)
		portero_rival.global_position = Vector3(19.35, 0.0, 0.0)
		portero_rival.velocity = Vector3.ZERO
		portero_rival.set_congelado(true)

	# Colocar cámara en vista cenital enfocando el medio campo rival
	if camara:
		camara.activar_camara_cenital_seleccion(Vector3(10.2, 0.0, 0.0), 23.5, inmediato)


func _actualizar_indicador_visual_balon() -> void:
	if indicador_circulo_verde:
		indicador_circulo_verde.visible = (estado_actual == EstadoEntrenamiento.SELECCION_POSICION)
		indicador_circulo_verde.global_position = Vector3(_pos_falta_seleccionada.x, 0.02, _pos_falta_seleccionada.z)
	
	if label_coord_seleccion:
		var dist_arco: float = Vector2(_pos_falta_seleccionada.x, _pos_falta_seleccionada.z).distance_to(Vector2(20.0, 0.0))
		if faltas_acumuladas >= 6:
			var texto_punto: String = "2° PENAL 10.0m" if dist_arco > 10.0 else "PUNTO FALTA %.1fm" % dist_arco
			label_coord_seleccion.text = "6ª FALTA ACUMULADA (SIN BARRERA)  •  EJECUCIÓN: %s" % texto_punto
		else:
			var num_barrera: int = 3 if dist_arco < 12.0 else 2
			var texto_tipo: String = "INDIRECTO" if es_tiro_indirecto else "DIRECTO"
			label_coord_seleccion.text = "TIRO %s  •  DISTANCIA: %.1f m  (BARRERA A 5M: %d)" % [texto_tipo, dist_arco, num_barrera]


## Proyecta un rayo desde la cámara cenital contra el plano del suelo Plane(Vector3.UP, 0.0),
## restringe el impacto dentro de los límites reglamentarios del medio campo ofensivo y asigna
## la posición EXCLUSIVAMENTE al balón y al aro verde indicador. El jugador NO se arrastra.
func _mover_balon_segun_pantalla(pos_pantalla: Vector2) -> void:
	if camara == null or balon == null:
		return
	
	var ray_origin: Vector3 = camara.project_ray_origin(pos_pantalla)
	var ray_dir: Vector3 = camara.project_ray_normal(pos_pantalla)
	var hit_variant: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_dir)
	if hit_variant == null:
		return
	
	var punto_pista: Vector3 = hit_variant as Vector3
	
	# Clamping reglamentario dentro del medio campo ofensivo y fuera del área de meta rival (6m)
	var x_clamp: float = clampf(punto_pista.x, min_x_seleccion, max_x_seleccion)
	var z_clamp: float = clampf(punto_pista.z, -max_z_seleccion, max_z_seleccion)
	
	# Evitar que el tiro libre se sitúe dentro del área penal rival (X > 14.0 y |Z| < 3.2)
	var pos_arco: Vector2 = Vector2(20.0, 0.0)
	var pos_cand_2d: Vector2 = Vector2(x_clamp, z_clamp)
	if pos_cand_2d.distance_to(pos_arco) < 6.2:
		var dir_afuera: Vector2 = (pos_cand_2d - pos_arco).normalized()
		if dir_afuera.length_squared() < 0.001:
			dir_afuera = Vector2(-1.0, 0.0)
		pos_cand_2d = pos_arco + dir_afuera * 6.2
		x_clamp = clampf(pos_cand_2d.x, min_x_seleccion, max_x_seleccion)
		z_clamp = clampf(pos_cand_2d.y, -max_z_seleccion, max_z_seleccion)
	
	var hit_pos: Vector3 = Vector3(x_clamp, 0.0, z_clamp)
	_pos_falta_seleccionada = hit_pos
	
	# El objeto arrastrado DEBE ser el Balón, NO el Jugador
	var alt_balon: float = _obtener_radio_balon_efectivo()
	balon.global_position = Vector3(hit_pos.x, alt_balon, hit_pos.z)
	if indicador_circulo_verde:
		indicador_circulo_verde.global_position = Vector3(hit_pos.x, 0.02, hit_pos.z)
	
	_actualizar_indicador_visual_balon()


func _on_confirmar_posicion_pressed() -> void:
	if estado_actual != EstadoEntrenamiento.SELECCION_POSICION:
		return
	_iniciar_estado_ejecucion()


# ==============================================================================
# 2. ESTADO: EJECUCIÓN DEL TIRO LIBRE (PERSPECTIVA TRASERA + REGLAS FIFA/IFAB)
# ==============================================================================

func _iniciar_estado_ejecucion() -> void:
	estado_actual = EstadoEntrenamiento.FREE_KICK_SETUP
	_disparo_realizado = false
	_en_pausa_post_swipe_tl = false
	_tiempo_pausa_post_swipe_tl = 0.0
	_en_secuencia_carrera_tl = false
	_tiempo_carrera_tl = 0.0
	_accion_tactica_pendiente = ""
	_ejecutando_impacto_tactico = false
	_vel_follow_through_tl = Vector3.ZERO
	_intensidad_folha_pendiente = 0.0
	_tiempo_post_impacto = 0.0
	_tiempo_posesion_defensiva = 0.0
	_tiempo_sin_movimiento_balon = 0.0
	_tiempo_banner_vivo = 0.0
	_kicker_en_cooldown = null
	_t_cooldown_golpeo = 0.0
	_barrera_en_ventana = false
	_buscando_rebote = false
	_regresar_camara_pendiente = false
	_ultimo_mensaje_atajada = ""
	_vista_cenital_alterna = false
	_factor_altura_base_tl = 0.58
	_pan_touch_id = -1
	_capturando_swipe = false
	_swipe_puntos.clear()
	_swipe_pos_actual = Vector2.ZERO
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()
	toques_en_jugada = 0
	if barra_potencia_swipe:
		barra_potencia_swipe.visible = false
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()

	if indicador_circulo_verde:
		indicador_circulo_verde.visible = false
	if panel_seleccion:
		panel_seleccion.visible = false
	if panel_ejecucion:
		panel_ejecucion.visible = true
	if contenedor_botones_aux:
		contenedor_botones_aux.visible = true
	if label_guia_swipe:
		label_guia_swipe.visible = true

	var pos_arco_rival: Vector3 = Vector3(20.0, 0.0, 0.0)
	var pos_falta_plana: Vector3 = Vector3(_pos_falta_seleccionada.x, 0.0, _pos_falta_seleccionada.z)
	
	# En modo entrenamiento libre, respetar exactamente las coordenadas elegidas por el usuario
	if faltas_acumuladas >= 6 and not es_entrenamiento_activo():
		es_tiro_indirecto = false
		if pos_falta_plana.distance_to(pos_arco_rival) > 10.0:
			_pos_ejecucion_efectiva = Vector3(10.0, 0.0, 0.0)
		else:
			_pos_ejecucion_efectiva = pos_falta_plana
	else:
		_pos_ejecucion_efectiva = pos_falta_plana

	# 1. Sincronización inmediata de posición del Balón:
	# Actualiza instantáneamente el transform en SceneTree y PhysicsServer3D antes del primer frame
	var r_balon: float = _obtener_radio_balon_efectivo()
	var pos_balon_ejecucion: Vector3 = Vector3(_pos_ejecucion_efectiva.x, r_balon, _pos_ejecucion_efectiva.z)
	if balon:
		if balon.has_method("soltar_posesion"):
			balon.soltar_posesion()
		balon.sacador_autorizado = null
		balon.linear_velocity = Vector3.ZERO
		balon.angular_velocity = Vector3.ZERO
		balon.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		balon.freeze = true
		balon.sleeping = true
		balon.global_position = pos_balon_ejecucion
		balon.global_transform.origin = pos_balon_ejecucion
		PhysicsServer3D.body_set_state(balon.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), pos_balon_ejecucion))
		PhysicsServer3D.body_set_state(balon.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(balon.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		balon.configurar_saque_reglamentario(pos_balon_ejecucion, lanzador, es_tiro_indirecto)
		balon.freeze = true

	# 2. Configuración y posicionamiento del lanzador con setup_kicker_transform centralizado
	var pateador: Jugador3D = lanzador
	setup_kicker_transform(pateador, pos_balon_ejecucion, pos_arco_rival)

	# 3. Posicionar la formación defensiva según el modo reglamentario (Barrera a 5.0m o 6ª falta sin barrera)
	_posicionar_barrera_rival_5m(pos_balon_ejecucion, pos_arco_rival, _base_forward_tl)

	# 4. Posicionar a los compañeros de equipo en líneas de pase viables fuera de la barrera (Uniforme Rojo)
	_posicionar_companeros_tiro_libre(pos_balon_ejecucion, pos_arco_rival, _base_forward_tl)

	# 6. Conmutación inteligente de vista y controles según distancia a portería (Estilo eFootball):
	# - Si la infracción ocurre detrás de umbral_distancia_remate (> 15.0m): vista por defecto táctica/cenital,
	#   desactivando el lienzo de trazo y mostrando el joystick virtual con botones de acción ("Pase", "Pase Filtrado", "Disparo").
	# - Si la falta está dentro del rango de remate (<= 15.0m): vista por defecto trasera OTS con interfaz táctil de trazo curvo.
	var dist_arco_ejecucion: float = pos_balon_ejecucion.distance_to(pos_arco_rival)
	var es_tiro_lejano: bool = dist_arco_ejecucion > umbral_distancia_remate
	_aplicar_modo_vista_tactica_o_tiro(es_tiro_lejano, true)

	# 7. Desactivación del temporizador reglamentario en Entrenamiento:
	# En modo entrenamiento libre, se desactiva por completo el temporizador de 4 s y aviso de "Tiempo agotado".
	# El lanzador puede permanecer en la fase de preparación de tiro de forma indefinida.
	_reproducir_pitido_arbitral()
	if timer_saque_4s:
		timer_saque_4s.stop()
	if es_entrenamiento_activo():
		_actualizar_hud_cuenta_4s(0.0, false)
	else:
		if timer_saque_4s:
			timer_saque_4s.wait_time = tiempo_saque
			timer_saque_4s.start(tiempo_saque)
		_actualizar_hud_cuenta_4s(tiempo_saque, true)


## Configura de forma estricta y centralizada el Transform3D del lanzador de tiro libre:
## - El vector Forward apunta estrictamente hacia el centro de la portería rival en el plano horizontal (XZ).
## - El lanzador se sitúa en el offset relativo correcto (1.5m detrás del balón) sin superponerse a la pelota.
## - El modelo queda con el pecho hacia los postes y el dorsal/espalda hacia la cámara trasera OTS (NUNCA de cara a la cámara).
## - Se valida contra rotaciones invertidas de 180° y se limpian vectores residuales de movimiento.
func setup_kicker_transform(pateador: Jugador3D, pos_balon: Vector3, pos_arco: Vector3) -> void:
	if pateador == null or not is_instance_valid(pateador):
		return

	# 1. Dirección hacia el centro del arco rival en el plano horizontal (XZ)
	var dir_to_goal: Vector3 = (pos_arco - pos_balon).normalized()
	dir_to_goal.y = 0.0
	if dir_to_goal.length_squared() < 0.001:
		dir_to_goal = Vector3(1.0, 0.0, 0.0)
	else:
		dir_to_goal = dir_to_goal.normalized()

	_base_forward_tl = dir_to_goal
	_direccion_apuntado_tactico = dir_to_goal

	# 2. Situar al lanzador perfilado en diagonal (~35°) detrás e izquierda del balón para despejar la visión
	var vec_derecha: Vector3 = Vector3(-dir_to_goal.z, 0.0, dir_to_goal.x).normalized()
	var pos_lanzador: Vector3 = pos_balon - dir_to_goal * 1.62 - vec_derecha * 1.12
	pos_lanzador.y = 0.0
	_pos_fija_lanzador = pos_lanzador

	pateador.soltar_posesion()
	pateador.set_congelado(false)
	_transferir_control_a(pateador)
	if balon != null:
		# El ejecutor activo es el único autorizado por el balón (permite que Jugador3D.ejecutar_* tome posesión)
		balon.sacador_autorizado = pateador
	pateador.global_position = pos_lanzador
	pateador.velocity = Vector3.ZERO

	# 3. Orientar al lanzador perfilado en diagonal hacia el balón y la portería rival
	var dir_perfil: Vector3 = (dir_to_goal * 0.84 + vec_derecha * 0.34).normalized()
	pateador.look_at(pos_lanzador + dir_perfil * 10.0, Vector3.UP)
	pateador.rotation.x = 0.0
	pateador.rotation.z = 0.0

	# 4. Verificación de seguridad anatómica contra rotación invertida de 180° de cara a la cámara:
	# En Godot el vector frontal natural del nodo es -basis.z.
	if (-pateador.global_transform.basis.z).dot(dir_perfil) < 0.5:
		pateador.rotation.y += PI

	# Asegurar alineación del nodo visual interno (Visual / ModeloJugador)
	if pateador.visual != null:
		pateador.visual.rotation.x = 0.0
		pateador.visual.rotation.z = 0.0
	if pateador.modelo_jugador != null:
		pateador.modelo_jugador.rotation = Vector3(0.0, PI, 0.0)

	# 5. Sincronizar vectores internos de dirección deseada para evitar giros involuntarios
	pateador._direccion_deseada = dir_to_goal
	pateador.direccion_virtual = Vector2(dir_to_goal.x, dir_to_goal.z)
	pateador.fijar_en_saque(true, pos_lanzador)


## Posiciona la formación defensiva aplicando las Reglas Oficiales de Futsal (FIFA/IFAB):
## - En Tiro Libre con barrera (`faltas_acumuladas < 6`):
##   `pos_barrera = balon.global_position + (arco_rival.global_position - balon.global_position).normalized() * 5.0`
##   Ningún jugador rival puede estar dentro de un radio inferior a 5.0 metros del balón.
## - En 6ª Falta Acumulada (`faltas_acumuladas >= 6`):
##   Se desactiva por completo la barrera; todos los jugadores de campo se sitúan detrás de la línea paralela al balón
##   y a >= 5.0m; el portero rival puede adelantarse hasta un límite de 5.0m respecto al balón.
func _posicionar_barrera_rival_5m(pos_balon: Vector3, pos_arco: Vector3, _dir_arco: Vector3) -> void:
	_posiciones_barrera.clear()
	var pos_balon_plana: Vector3 = Vector3(pos_balon.x, 0.0, pos_balon.z)
	var dir_arco_unit: Vector3 = (pos_arco - pos_balon_plana).normalized()
	if dir_arco_unit.length_squared() < 0.01:
		dir_arco_unit = Vector3(1.0, 0.0, 0.0)

	# Caso 6ª Falta Acumulada: Tiro Libre Directo sin Barrera
	if faltas_acumuladas >= 6:
		var x_detras_balon: float = clampf(pos_balon_plana.x - (distancia_barrera + 0.5), -18.0, pos_balon_plana.x - 5.1)
		for i: int in range(_defensores_barrera.size()):
			var def_dp: Jugador3D = _defensores_barrera[i]
			if def_dp == null:
				continue
			var z_fila: float = -6.0 + float(i) * 6.0
			if Vector2(x_detras_balon, z_fila).distance_to(Vector2(pos_balon_plana.x, pos_balon_plana.z)) < distancia_barrera:
				z_fila = -7.8 if pos_balon_plana.z >= 0.0 else 7.8
			var pos_despejada: Vector3 = Vector3(x_detras_balon, 0.0, z_fila)
			def_dp.set_congelado(false)
			def_dp.establecer_pose_barrera(false)
			def_dp.fijar_en_saque(true, pos_despejada)
			def_dp.rotation.y = atan2(-dir_arco_unit.x, -dir_arco_unit.z)
			def_dp.velocity = Vector3.ZERO
			_posiciones_barrera.append(pos_despejada)

		# El portero rival puede adelantarse hasta un límite de 5.0 metros respecto al balón
		if portero_rival:
			var pos_gk_5m: Vector3 = pos_balon_plana + dir_arco_unit * distancia_barrera
			pos_gk_5m.x = clampf(pos_gk_5m.x, 14.0, 19.35)
			pos_gk_5m.z = clampf(pos_gk_5m.z, -1.65, 1.65)
			portero_rival.soltar_posesion()
			portero_rival.fijar_en_saque(false)
			portero_rival.global_position = Vector3(pos_gk_5m.x, 0.0, pos_gk_5m.z)
			portero_rival.velocity = Vector3.ZERO
			var dir_mira_gk_dp: Vector3 = (pos_balon_plana - portero_rival.global_position).normalized()
			portero_rival.rotation.y = atan2(-dir_mira_gk_dp.x, -dir_mira_gk_dp.z)
			portero_rival.set_congelado(false)
		return

	# Caso estándar (1ª a 5ª falta): Barrera reglamentaria a exactamente 5.0m hacia el centro del arco rival
	var dist_al_arco: float = pos_balon_plana.distance_to(pos_arco)
	var num_barrera: int = 3 if dist_al_arco < 12.0 else 2

	var signo_poste_cercano: float = -1.0
	if pos_balon.z > 0.15:
		signo_poste_cercano = 1.0
	elif pos_balon.z < -0.15:
		signo_poste_cercano = -1.0

	var pos_barrera: Vector3 = pos_balon_plana + dir_arco_unit * distancia_barrera
	var vec_perp: Vector3 = Vector3(-dir_arco_unit.z, 0.0, dir_arco_unit.x).normalized()

	# Separación hombro con hombro reglamentaria de 0.55 m entre cada defensor de la barrera
	var offsets: Array[float] = []
	if num_barrera == 2:
		offsets = [-0.275, 0.275]
	else:
		offsets = [-0.55, 0.0, 0.55]

	for i: int in range(_defensores_barrera.size()):
		var def: Jugador3D = _defensores_barrera[i]
		if def == null:
			continue
		if i < num_barrera:
			var pos_5m: Vector3 = pos_barrera + vec_perp * offsets[i]
			pos_5m.x = clampf(pos_5m.x, -18.8, 18.8)
			pos_5m.z = clampf(pos_5m.z, -9.2, 9.2)
			pos_5m.y = 0.0
			def.set_congelado(false)
			def.fijar_en_saque(true, pos_5m)
			def.establecer_pose_barrera(true)
			var dir_mira: Vector3 = (pos_balon_plana - pos_5m).normalized()
			def.rotation.y = atan2(-dir_mira.x, -dir_mira.z)
			def.velocity = Vector3.ZERO
			_posiciones_barrera.append(pos_5m)
		else:
			# Ningún jugador rival puede estar dentro de un radio inferior a 5.0 metros del balón
			var pos_fuera: Vector3 = Vector3(clampf(pos_barrera.x + 1.5, 6.0, 18.0), 0.0, -7.2 if pos_balon.z >= 0.0 else 7.2)
			if pos_fuera.distance_to(pos_balon_plana) < distancia_barrera:
				pos_fuera = pos_balon_plana + (pos_fuera - pos_balon_plana).normalized() * (distancia_barrera + 0.5)
			def.set_congelado(false)
			def.fijar_en_saque(true, pos_fuera)
			def.establecer_pose_barrera(false)
			def.velocity = Vector3.ZERO
			_posiciones_barrera.append(pos_fuera)

	# El arquero rival cubre el poste opuesto con visión limpia hacia el lanzador
	if portero_rival:
		var z_poste_opuesto: float = -signo_poste_cercano * clampf(0.68 + absf(pos_balon.z) * 0.05, 0.62, 1.12)
		portero_rival.soltar_posesion()
		portero_rival.fijar_en_saque(false)
		portero_rival.global_position = Vector3(19.35, 0.0, z_poste_opuesto)
		portero_rival.velocity = Vector3.ZERO
		var dir_mira_gk: Vector3 = (pos_balon_plana - portero_rival.global_position).normalized()
		portero_rival.rotation.y = atan2(-dir_mira_gk.x, -dir_mira_gk.z)
		portero_rival.set_congelado(false)


## Posiciona a los dos compañeros de equipo (Companero_Banda y Companero_Frontal) en líneas de pase viables,
## garantizando que estén fuera del radio de 5.0m de la barrera rival, anclados a Y = 0.0 y mirando al balón.
func _posicionar_companeros_tiro_libre(pos_balon: Vector3, _pos_arco: Vector3, _dir_arco: Vector3) -> void:
	if companero_banda == null or companero_frontal == null:
		_asegurar_companeros_equipo()

	var pos_b_plana: Vector3 = Vector3(pos_balon.x, 0.0, pos_balon.z)

	# 1. Companero_Banda: Ubicado sobre la banda derecha / abierta, adelantado respecto al balón (X + 4.0m)
	var offset_z_banda: float = -3.2 if pos_b_plana.z >= 0.0 else 3.2
	var pos_sug_banda: Vector3 = pos_b_plana + Vector3(4.0, 0.0, offset_z_banda)
	var pos_final_banda: Vector3 = _ajustar_posicion_companero(pos_sug_banda, pos_b_plana)

	if companero_banda and is_instance_valid(companero_banda):
		companero_banda.soltar_posesion()
		companero_banda.es_controlado = false
		companero_banda.set_congelado(false)
		companero_banda.global_position = pos_final_banda
		companero_banda.global_position.y = 0.0
		companero_banda.look_at(pos_balon, Vector3.UP)
		companero_banda.rotation.x = 0.0
		companero_banda.rotation.z = 0.0
		companero_banda.fijar_en_saque(false)
		companero_banda.set_physics_process(true)
		companero_banda.velocity = Vector3.ZERO
		companero_banda.es_opcion_de_pase = true
		if companero_banda.indicador_control:
			companero_banda.indicador_control.visible = true

	# 2. Companero_Frontal: Ubicado en la frontal del área rival o segundo palo para remate de primera
	var offset_z_frontal: float = -4.5 if pos_b_plana.z >= 0.0 else 4.5
	var x_frontal: float = clampf(pos_b_plana.x + 2.5, 11.5, 14.5)
	var pos_sug_frontal: Vector3 = Vector3(x_frontal, 0.0, pos_b_plana.z + offset_z_frontal)
	var pos_final_frontal: Vector3 = _ajustar_posicion_companero(pos_sug_frontal, pos_b_plana)

	if companero_frontal and is_instance_valid(companero_frontal):
		companero_frontal.soltar_posesion()
		companero_frontal.es_controlado = false
		companero_frontal.set_congelado(false)
		companero_frontal.global_position = pos_final_frontal
		companero_frontal.global_position.y = 0.0
		companero_frontal.look_at(pos_balon, Vector3.UP)
		companero_frontal.rotation.x = 0.0
		companero_frontal.rotation.z = 0.0
		companero_frontal.fijar_en_saque(false)
		companero_frontal.set_physics_process(true)
		companero_frontal.velocity = Vector3.ZERO
		companero_frontal.es_opcion_de_pase = true
		if companero_frontal.indicador_control:
			companero_frontal.indicador_control.visible = true


## Ajusta la posición de un compañero para asegurar que permanezca dentro de los límites de pista,
## anclado exactamente en Y = 0.0, a >= 5.0m de la barrera rival y sin colisionar con defensores ni arquero.
func _ajustar_posicion_companero(pos_sugerida: Vector3, pos_balon: Vector3) -> Vector3:
	var pos_aj: Vector3 = pos_sugerida
	pos_aj.x = clampf(pos_aj.x, 2.0, 18.0)
	pos_aj.z = clampf(pos_aj.z, -8.6, 8.6)
	pos_aj.y = 0.0

	# 1. Evitar interferencia y respetar radio mínimo de 5.0m con la barrera rival y sus defensores
	for pos_def: Vector3 in _posiciones_barrera:
		var dist_def: float = pos_aj.distance_to(pos_def)
		if dist_def < 2.5:
			var dir_sep: Vector3 = (pos_aj - pos_def).normalized()
			if dir_sep.length_squared() < 0.01:
				dir_sep = Vector3(0.0, 0.0, 1.0)
			dir_sep.y = 0.0
			pos_aj = pos_def + dir_sep.normalized() * 2.6
			pos_aj.x = clampf(pos_aj.x, 2.0, 18.0)
			pos_aj.z = clampf(pos_aj.z, -8.6, 8.6)
			pos_aj.y = 0.0

	# 2. Respetar distancia mínima de aproximación con el balón (>= 2.2m)
	if pos_aj.distance_to(pos_balon) < 2.2:
		var dir_balon: Vector3 = (pos_aj - pos_balon).normalized()
		if dir_balon.length_squared() < 0.01:
			dir_balon = Vector3(1.0, 0.0, 0.0)
		dir_balon.y = 0.0
		pos_aj = pos_balon + dir_balon.normalized() * 2.5
		pos_aj.x = clampf(pos_aj.x, 2.0, 18.0)
		pos_aj.z = clampf(pos_aj.z, -8.6, 8.6)
		pos_aj.y = 0.0

	# 3. No obstruir el área chica del arquero rival (X > 18.5)
	if pos_aj.x > 18.2:
		pos_aj.x = 18.0

	pos_aj.y = 0.0
	return pos_aj


# ==============================================================================
# 3. GESTIÓN DE INPUT TÁCTIL (DRAG EN SELECCIÓN Y PANTALLA DIVIDIDA EN EJECUCIÓN)
# ==============================================================================

func _input(event: InputEvent) -> void:
	if estado_actual == EstadoEntrenamiento.TRANSICION_FADE:
		return

	if estado_actual == EstadoEntrenamiento.SELECCION_POSICION:
		_manejar_input_seleccion_posicion(event)
	elif estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP and not _disparo_realizado and not _en_secuencia_carrera_tl and not _en_pausa_post_swipe_tl:
		if _vista_cenital_alterna:
			_manejar_input_tactico(event)
		else:
			_manejar_input_swipe_ejecucion(event)


func _es_clic_sobre_ui_interactiva(pos_pantalla: Vector2) -> bool:
	var botones_activos: Array[Button] = [
		btn_confirmar,
		btn_cambiar_vista,
		btn_elegir_lanzador,
		btn_cambio_posicion,
		btn_salir_menu,
		btn_modo_regla
	]
	if contenedor_botones_aux != null and contenedor_botones_aux.is_visible_in_tree() and contenedor_botones_aux.get_global_rect().has_point(pos_pantalla):
		return true
	for b: Button in botones_activos:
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


func _obtener_pos_event(event: InputEvent) -> Vector2:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return event.position
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		return event.position
	return Vector2.ZERO


func _manejar_input_tactico(event: InputEvent) -> void:
	if _es_clic_sobre_ui_interactiva(_obtener_pos_event(event)):
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_procesar_toque_tactil_pase(touch.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_procesar_toque_tactil_pase(mb.position)


func _manejar_input_seleccion_posicion(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _es_clic_sobre_ui_interactiva(touch.position):
				return
			_arrastrando_balon = true
			_drag_touch_id = touch.index
			_mover_balon_segun_pantalla(touch.position)
		else:
			if touch.index == _drag_touch_id:
				_arrastrando_balon = false
				_drag_touch_id = -1

	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if _arrastrando_balon and drag.index == _drag_touch_id:
			_mover_balon_segun_pantalla(drag.position)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _es_clic_sobre_ui_interactiva(mb.position):
					return
				_arrastrando_balon = true
				_drag_touch_id = -99
				_mover_balon_segun_pantalla(mb.position)
			else:
				if _drag_touch_id == -99:
					_arrastrando_balon = false
					_drag_touch_id = -1

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _arrastrando_balon and _drag_touch_id == -99:
			_mover_balon_segun_pantalla(mm.position)


func _manejar_input_swipe_ejecucion(event: InputEvent) -> void:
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
	if _disparo_realizado or _en_secuencia_carrera_tl or _en_pausa_post_swipe_tl:
		return
	var delta_x: float = pos.x - _pan_pos_previa.x
	var delta_y: float = pos.y - _pan_pos_previa.y
	_pan_pos_previa = pos
	var view_h: float = maxf(360.0, get_viewport().get_visible_rect().size.y)
	if camara != null:
		camara.ajustar_paneo_tiro_libre(-delta_x * 0.0022)
		camara.ajustar_altura_tiro_libre(-delta_y / (view_h * 0.34))
		_factor_altura_base_tl = camara.obtener_factor_altura_tl()
		var dir_apuntado: Vector3 = camara.obtener_direccion_apuntado_tl()
		dir_apuntado.y = 0.0
		if dir_apuntado.length_squared() > 0.01:
			dir_apuntado = dir_apuntado.normalized()
		var pateador: Jugador3D = _jugador_activo_actual if _jugador_activo_actual != null else lanzador
		if pateador != null and is_instance_valid(pateador) and balon != null:
			var vec_derecha_pan: Vector3 = Vector3(-dir_apuntado.z, 0.0, dir_apuntado.x).normalized()
			var pos_lanzador: Vector3 = balon.global_position - dir_apuntado * 1.62 - vec_derecha_pan * 1.12
			pos_lanzador.y = 0.0
			_pos_fija_lanzador = pos_lanzador
			pateador.global_position = pos_lanzador
			var dir_perfil_pan: Vector3 = (dir_apuntado * 0.84 + vec_derecha_pan * 0.34).normalized()
			pateador.look_at(pos_lanzador + dir_perfil_pan * 10.0, Vector3.UP)
			pateador.rotation.x = 0.0
			pateador.rotation.z = 0.0
			if (-pateador.global_transform.basis.z).dot(dir_perfil_pan) < 0.5:
				pateador.rotation.y += PI
			pateador._direccion_deseada = dir_apuntado
			pateador.direccion_virtual = Vector2(dir_apuntado.x, dir_apuntado.z)
			pateador.fijar_en_saque(true, pos_lanzador)
		if _capturando_swipe:
			_recalcular_metricas_swipe_en_vivo()
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()


func _finalizar_paneo_camara(pos: Vector2 = Vector2.ZERO) -> void:
	if _pan_touch_id != -1 and pos != Vector2.ZERO:
		var duracion: float = (Time.get_ticks_msec() / 1000.0) - _pan_tiempo_inicio
		var dist_recorrida: float = pos.distance_to(_pan_pos_inicio)
		if dist_recorrida < 25.0 and duracion < 0.40:
			if _procesar_toque_tactil_pase(pos):
				_pan_touch_id = -1
				return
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
	if barra_potencia_swipe:
		barra_potencia_swipe.visible = false
		barra_potencia_swipe.value = _potencia_swipe_actual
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
	if barra_potencia_swipe:
		barra_potencia_swipe.visible = false
		barra_potencia_swipe.value = _potencia_swipe_actual

	if cuerda_len >= 26.0 and _dir_salida_swipe.length_squared() > 0.1:
		var perp_der: Vector2 = Vector2(-_dir_salida_swipe.y, _dir_salida_swipe.x).normalized()
		var desvio_perp_px: float = delta_vec.dot(perp_der)
		var escala_curva_px: float = maxf(78.0, cuerda_len * 0.62)
		var ratio_curva: float = desvio_perp_px / escala_curva_px
		_comba_swipe_actual = clampf(ratio_curva * 1.55, -1.0, 1.0) if absf(ratio_curva) > 0.03 else 0.0
	else:
		_comba_swipe_actual = 0.0

	if cuerda_len >= 28.0:
		var eval_vivo: Dictionary = _evaluar_balistica_swipe_tl(delta_vec, _potencia_swipe_actual, _comba_swipe_actual)
		_puntos_arco_3d_preview = eval_vivo["puntos_3d"] as PackedVector3Array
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
	var p1: Vector2 = _swipe_pos_actual
	var delta_vec: Vector2 = p1 - p0
	var t_retenido_fin: float = (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio

	if delta_vec.length() < 32.0:
		_swipe_puntos.clear()
		_swipe_pos_actual = Vector2.ZERO
		_dir_salida_swipe = Vector2.ZERO
		_vel_pico_inicial_swipe = 0.0
		_puntos_arco_3d_preview.clear()
		_puntos_arco_3d_bloqueado.clear()
		if barra_potencia_swipe:
			barra_potencia_swipe.visible = false
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()
		if t_retenido_fin < 0.38:
			_procesar_toque_tactil_pase(p0)
		return

	_recalcular_metricas_swipe_en_vivo()
	_puntos_arco_3d_bloqueado = _puntos_arco_3d_preview.duplicate()
	_puntos_arco_3d_preview.clear()
	_calcular_y_disparar_swipe(p0, p1, delta_vec)


## Detecta si un toque táctil sobre la pantalla impacta o se aproxima al colisionador de un compañero de equipo
func _detectar_companero_tocado(pos_pantalla: Vector2) -> Jugador3D:
	var cam_activa: Camera3D = camara if camara != null else get_viewport().get_camera_3d()
	if cam_activa == null or get_viewport() == null:
		return null

	var ray_origin: Vector3 = cam_activa.project_ray_origin(pos_pantalla)
	var ray_dir: Vector3 = cam_activa.project_ray_normal(pos_pantalla)

	# 1. Raycast de física directo contra colisionadores de la escena
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		ray_origin,
		ray_origin + ray_dir * 45.0
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var resultado: Dictionary = space_state.intersect_ray(query)
	if not resultado.is_empty():
		var col: Object = resultado.get("collider")
		if col == companero_banda:
			return companero_banda
		if col == companero_frontal:
			return companero_frontal

	# 2. Tolerancia táctil por proximidad al rayo (1.35 metros) para pantallas móviles
	var companeros: Array[Jugador3D] = [companero_banda, companero_frontal]
	var mejor_candidato: Jugador3D = null
	var menor_distancia: float = 1.35

	for comp: Jugador3D in companeros:
		if comp == null or not is_instance_valid(comp):
			continue
		var pos_torso: Vector3 = comp.global_position + Vector3(0.0, 0.9, 0.0)
		var v_cam: Vector3 = pos_torso - ray_origin
		var proy: float = v_cam.dot(ray_dir)
		if proy > 0.5:
			var pt_cercano: Vector3 = ray_origin + ray_dir * proy
			var dist: float = pt_cercano.distance_to(pos_torso)
			if dist < menor_distancia:
				menor_distancia = dist
				mejor_candidato = comp

	return mejor_candidato


## Evalúa un toque simple (Tap) en la pantalla durante FREE_KICK_SETUP delegando en el motor de partido real:
## 1) Sobre un compañero -> `Jugador3D.ejecutar_pase` (pase al pie, "pasa y corre" y cesión del control incluidos).
## 2) Sobre el piso libre -> `Jugador3D.ejecutar_pase_hueco` (pase al hueco con carrera del receptor).
func _procesar_toque_tactil_pase(pos_pantalla: Vector2) -> bool:
	if estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP:
		return false
	if _disparo_realizado or _en_secuencia_carrera_tl or _en_pausa_post_swipe_tl or balon == null:
		return false
	var pateador: Jugador3D = _obtener_ejecutor()
	if pateador == null:
		return false
	var cam_activa: Camera3D = camara if camara != null else get_viewport().get_camera_3d()
	if cam_activa == null:
		return false

	var receptor_pie: Jugador3D = _detectar_companero_tocado(pos_pantalla)
	if receptor_pie != null and receptor_pie != pateador:
		return solicitar_accion_tactica_con_carrera(pateador, "TAP_PIE", 0.55, 0, receptor_pie.global_position)

	var ray_origin: Vector3 = cam_activa.project_ray_origin(pos_pantalla)
	var ray_dir: Vector3 = cam_activa.project_ray_normal(pos_pantalla)
	var hit_suelo: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_dir)
	if hit_suelo != null:
		var punto_suelo: Vector3 = hit_suelo as Vector3
		if _es_espacio_libre_viable(punto_suelo):
			return solicitar_accion_tactica_con_carrera(pateador, "TAP_HUECO", 0.60, 0, punto_suelo)
	return false


## Orienta al ejecutor hacia `destino` y delega el pase en Jugador3D (misma lógica que el partido normal)
func _ejecutar_pase_motor_real(pateador: Jugador3D, destino: Vector3, al_hueco: bool) -> void:
	var dir_pase: Vector3 = destino - balon.global_position
	dir_pase.y = 0.0
	if dir_pase.length_squared() < 0.01:
		return
	dir_pase = dir_pase.normalized()
	pateador.rotation.y = atan2(-dir_pase.x, -dir_pase.z)
	pateador._direccion_deseada = dir_pase
	pateador.direccion_virtual = Vector2(dir_pase.x, dir_pase.z)
	if al_hueco:
		pateador.ejecutar_pase_hueco(0.6)
	else:
		pateador.ejecutar_pase(0.55, Jugador3D.TipoPase.RASO)


## Determina si una coordenada sobre el suelo es un espacio libre viable para pase en profundidad
func _es_espacio_libre_viable(punto_suelo: Vector3) -> bool:
	if balon == null:
		return false
	# Dentro del perímetro reglamentario de la pista
	if punto_suelo.x < -18.5 or punto_suelo.x > 19.5:
		return false
	if absf(punto_suelo.z) > 9.5:
		return false
	# Pase en profundidad hacia adelante o en línea (no hacia atrás a tu propio campo)
	if punto_suelo.x < balon.global_position.x - 1.0:
		return false
	var dist_b: float = balon.global_position.distance_to(punto_suelo)
	if dist_b < 2.0 or dist_b > 25.0:
		return false
	return true


## Busca al compañero más alineado con el vector de dirección especificado
func _obtener_companero_apuntado(dir: Vector3) -> Jugador3D:
	var pateador: Jugador3D = _jugador_activo_actual if _jugador_activo_actual != null else lanzador
	var candidatos: Array[Jugador3D] = []
	if companero_banda and is_instance_valid(companero_banda) and companero_banda != pateador:
		candidatos.append(companero_banda)
	if companero_frontal and is_instance_valid(companero_frontal) and companero_frontal != pateador:
		candidatos.append(companero_frontal)
	if candidatos.is_empty():
		return null
	if candidatos.size() == 1:
		return candidatos[0]

	var dir_norm: Vector3 = dir.normalized() if dir.length_squared() > 0.001 else Vector3(1.0, 0.0, 0.0)
	var mejor: Jugador3D = null
	var mejor_dot: float = -999.0
	for c: Jugador3D in candidatos:
		var pos_ref: Vector3 = balon.global_position if balon != null else global_position
		var hacia_c: Vector3 = (c.global_position - pos_ref).normalized()
		hacia_c.y = 0.0
		var dot: float = dir_norm.dot(hacia_c)
		if dot > mejor_dot:
			mejor_dot = dot
			mejor = c
	return mejor


# ==============================================================================
# PIPELINE DE ACCIONES EN VISTA CENITAL / TÁCTICA (PASE, HUECO, TIRO)
# ==============================================================================

## Inicia una carrera previa diagonal estilo eFootball antes de ejecutar Pase, Hueco o Tiro desde Vista Táctica o Tap
func solicitar_accion_tactica_con_carrera(
	jugador: Jugador3D,
	tipo_accion: String,
	potencia: float,
	subtipo: int = 0,
	destino_tap: Vector3 = Vector3.ZERO
) -> bool:
	if _ejecutando_impacto_tactico or estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP or _disparo_realizado or balon == null:
		return false
	if jugador == null or not is_instance_valid(jugador) or jugador != _obtener_ejecutor():
		return false
	if _en_pausa_post_swipe_tl or _en_secuencia_carrera_tl:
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
		dir_aprox = _base_forward_tl

	_duracion_pausa_post_swipe_tl = 0.08
	_duracion_carrera_tl = 0.62
	_intensidad_folha_pendiente = 0.0
	_iniciar_secuencia_carrera_y_disparo(dir_aprox.normalized(), 12.0, 0.0, false)
	return true


## Calcula la balística completa de un trazo (dirección 3D, velocidad, Folha Seca, compensación Magnus y arco 3D)
func _evaluar_balistica_swipe_tl(delta_vec: Vector2, pot_raw: float, comba_raw: float) -> Dictionary:
	var pot_norm: float = clampf(pot_raw, 0.20, 1.0)
	var ejecutor: Jugador3D = _obtener_ejecutor()
	var pot_stat: float = ejecutor.potencia_tiro if (ejecutor and "potencia_tiro" in ejecutor) else 80.0
	var f_pot: float = ejecutor.factor_stat(pot_stat) if (ejecutor and ejecutor.has_method("factor_stat")) else 0.68

	var f_efecto: float = ejecutor.factor_stat(ejecutor.efecto) if (ejecutor and "efecto" in ejecutor and ejecutor.has_method("factor_stat")) else 0.65
	var f_bp: float = ejecutor.factor_stat(ejecutor.balon_parado) if (ejecutor and "balon_parado" in ejecutor and ejecutor.has_method("factor_stat")) else 0.65
	var factor_comba_stat: float = lerpf(0.85, 1.28, (f_efecto * 0.6 + f_bp * 0.4))
	var comba_ajustada: float = comba_raw * factor_comba_stat

	var view_rect: Rect2 = get_viewport().get_visible_rect()
	var desvio_x_norm: float = clampf(delta_vec.x / maxf(180.0, view_rect.size.x * 0.34), -1.0, 1.0)
	var dist_vertical_px: float = maxf(14.0, -delta_vec.y)
	var altura_swipe_norm: float = clampf(dist_vertical_px / maxf(160.0, view_rect.size.y * 0.42), 0.04, 1.0)
	var factor_alt_izq: float = clampf(_factor_altura_base_tl, 0.0, 1.0)
	var altura_norm: float = clampf(
		altura_swipe_norm * lerpf(0.32, 1.22, factor_alt_izq) + (factor_alt_izq - 0.58) * 0.38,
		0.03,
		1.0
	)

	var pos_b: Vector3 = balon.global_position if balon != null else Vector3(9.5, 0.143, 0.0)
	var delta_x: float = maxf(1.5, 20.0 - pos_b.x)

	var dir_cam_tl: Vector3 = camara.obtener_direccion_apuntado_tl() if camara != null else _base_forward_tl
	var z_apuntado_cam: float = pos_b.z
	if dir_cam_tl.x > 0.15:
		z_apuntado_cam = clampf(pos_b.z + dir_cam_tl.z * (delta_x / dir_cam_tl.x), -2.35, 2.35)
	var target_z_final: float = clampf(z_apuntado_cam + desvio_x_norm * 1.25, -2.15, 2.15)
	var target_y: float = clampf(lerpf(0.18, 1.86, altura_norm), 0.16, 1.90)

	var peso_arco_alto: float = smoothstep(0.40, 0.88, altura_norm)
	var rapidez_raso: float = lerpf(18.5, 24.8, pot_norm * 0.65 + f_pot * 0.35)
	var rapidez_folha: float = lerpf(15.4, 19.2, pot_norm * 0.60 + f_pot * 0.40)
	var rapidez_frontal: float = lerpf(rapidez_raso, rapidez_folha, peso_arco_alto)
	if ejecutor and ejecutor.has_method("tiene_rasgo") and ejecutor.tiene_rasgo("Cañonero"):
		rapidez_frontal *= 1.05

	var t_vuelo: float = delta_x / rapidez_frontal
	var intensidad_folha: float = clampf(peso_arco_alto * lerpf(0.75, 1.15, pot_norm) + absf(comba_ajustada) * 0.28, 0.0, 1.25)
	var acel_folha_balon: float = balon.aceleracion_folha_seca if (balon != null) else 9.2
	var caida_extra_folha: float = 0.25 * acel_folha_balon * intensidad_folha * t_vuelo * t_vuelo

	var masa_b: float = balon.mass if (balon != null and balon.mass > 0.05) else 0.43
	var spin_b: float = balon.factor_spin if balon != null else 3.85
	var lambda_b: float = balon.lambda_decaimiento_magnus if (balon != null and balon.lambda_decaimiento_magnus > 0.1) else 2.85
	var a0_lat: float = (spin_b / masa_b) * comba_ajustada
	var deflexion_magnus_z: float = a0_lat * ((t_vuelo / lambda_b) - ((1.0 - exp(-lambda_b * t_vuelo)) / (lambda_b * lambda_b)))
	var target_z_salida: float = target_z_final - deflexion_magnus_z * 0.85

	var g_val: float = 9.8
	var vy: float = (target_y - pos_b.y + caida_extra_folha) / t_vuelo + 0.5 * g_val * t_vuelo
	var vz: float = (target_z_salida - pos_b.z) / t_vuelo
	var vel_vector: Vector3 = Vector3(rapidez_frontal, vy, vz)

	var vec_lat_curva: Vector3 = Vector3(0.0, 0.0, 1.0)
	if camara != null and is_instance_valid(camara):
		var lat_c: Vector3 = camara.global_transform.basis.x
		lat_c.y = 0.0
		if lat_c.length_squared() > 0.001:
			vec_lat_curva = lat_c.normalized()

	var puntos_3d: PackedVector3Array = PackedVector3Array()
	var num_muestras: int = 18
	for i: int in range(num_muestras + 1):
		var u: float = float(i) / float(num_muestras)
		var t_m: float = t_vuelo * u
		var def_m: float = a0_lat * ((t_m / lambda_b) - ((1.0 - exp(-lambda_b * t_m)) / (lambda_b * lambda_b))) * 0.85
		var y_m: float = maxf(0.14, pos_b.y + vy * t_m - 0.5 * g_val * t_m * t_m - caida_extra_folha * (u * u * u))
		var pt_base: Vector3 = Vector3(pos_b.x + rapidez_frontal * t_m, y_m, pos_b.z + vz * t_m)
		puntos_3d.append(pt_base + vec_lat_curva * def_m)

	return {
		"vel_vector": vel_vector,
		"dir_tiro_3d": vel_vector.normalized(),
		"rapidez_efectiva": vel_vector.length(),
		"comba_ajustada": comba_ajustada,
		"intensidad_folha": intensidad_folha,
		"t_vuelo": t_vuelo,
		"puntos_3d": puntos_3d
	}


## Transforma el vector del trazo 2D al espacio 3D del mundo alineado con el paneo de cámara OTS,
## calculando la compensación balística de curva Magnus y caída Topspin ("Folha Seca") para librar la barrera.
func _calcular_y_disparar_swipe(_p0: Vector2, _p1: Vector2, delta_vec: Vector2) -> void:
	var eval: Dictionary = _evaluar_balistica_swipe_tl(delta_vec, _potencia_swipe_actual, _comba_swipe_actual)
	var dir_tiro_3d: Vector3 = eval["dir_tiro_3d"] as Vector3
	var rapidez_efectiva: float = float(eval["rapidez_efectiva"])
	var comba_ajustada: float = float(eval["comba_ajustada"])
	var intensidad_folha: float = float(eval["intensidad_folha"])
	var t_vuelo: float = float(eval["t_vuelo"])

	_accion_tactica_pendiente = ""
	_intensidad_folha_pendiente = intensidad_folha
	_t_vuelo_estimado_pendiente = t_vuelo
	_iniciar_secuencia_carrera_y_disparo(dir_tiro_3d, rapidez_efectiva, comba_ajustada, false)


## Inicia la pausa de preparación + carrera diagonal rítmica antes de aplicar el impacto físico
func _iniciar_secuencia_carrera_y_disparo(
	dir_tiro: Vector3,
	rapidez_tiro: float,
	comba: float,
	es_cucharita: bool = false
) -> void:
	if balon == null:
		return

	# Detener el temporizador reglamentario de 4 segundos al iniciar la ejecución del disparo
	if timer_saque_4s:
		timer_saque_4s.stop()
	_actualizar_hud_cuenta_4s(0.0, false)

	if label_guia_swipe:
		label_guia_swipe.visible = false
	if contenedor_botones_aux:
		contenedor_botones_aux.visible = false

	if _accion_tactica_pendiente == "":
		_duracion_pausa_post_swipe_tl = 0.22
		_duracion_carrera_tl = 0.72

	var pos_b: Vector3 = balon.global_position
	_dir_tiro_pendiente = dir_tiro
	_impulso_pendiente = dir_tiro * (rapidez_tiro * balon.mass)
	_comba_pendiente = comba
	_es_cucharita_pendiente = es_cucharita
	_tiempo_pausa_post_swipe_tl = 0.0
	_en_pausa_post_swipe_tl = true
	_tiempo_carrera_tl = 0.0
	_en_secuencia_carrera_tl = false

	var ejecutor: Jugador3D = _jugador_activo_actual if _jugador_activo_actual != null else lanzador
	if ejecutor and is_instance_valid(ejecutor):
		_pos_inicio_carrera_tl = Vector3(ejecutor.global_position.x, 0.0, ejecutor.global_position.z)
		var dir_plana: Vector3 = Vector3(dir_tiro.x, 0.0, dir_tiro.z).normalized()
		if dir_plana.length_squared() < 0.01:
			dir_plana = _base_forward_tl
		var vec_der: Vector3 = Vector3(-dir_plana.z, 0.0, dir_plana.x).normalized()
		_pos_impacto_carrera_tl = Vector3(pos_b.x, 0.0, pos_b.z) - dir_plana * 0.36 - vec_der * 0.24
		_pos_impacto_carrera_tl.y = 0.0
		ejecutor._en_carrera_tiro_libre = false
		var dir_aprox: Vector3 = (_pos_impacto_carrera_tl - _pos_inicio_carrera_tl).normalized()
		if dir_aprox.length_squared() > 0.01:
			ejecutor.rotation.y = atan2(-dir_aprox.x, -dir_aprox.z)
			ejecutor.rotation.x = 0.0
			ejecutor.rotation.z = 0.0


func _procesar_secuencia_carrera_tl(delta: float) -> void:
	_tiempo_carrera_tl += delta
	var progreso: float = clampf(_tiempo_carrera_tl / maxf(0.1, _duracion_carrera_tl), 0.0, 1.0)
	var progreso_espacial: float = lerpf(progreso, progreso * progreso, 0.48)

	if camara != null and not _vista_cenital_alterna:
		camara.actualizar_dolly_carrera_tl(progreso)

	var ejecutor: Jugador3D = _jugador_activo_actual if _jugador_activo_actual != null else lanzador
	if ejecutor and is_instance_valid(ejecutor):
		var pos_interp: Vector3 = _pos_inicio_carrera_tl.lerp(_pos_impacto_carrera_tl, progreso_espacial)
		pos_interp.y = 0.0
		ejecutor._pos_anclaje_saque = pos_interp
		ejecutor.global_position = pos_interp
		ejecutor.rotation.x = 0.0
		ejecutor.rotation.z = 0.0
		if progreso >= 0.76:
			var es_tiro_fuerte: bool = (_accion_tactica_pendiente == "" or _accion_tactica_pendiente == "TIRO")
			ejecutor.inclinacion_golpeo_tl = deg_to_rad(26.0 if es_tiro_fuerte else 16.0)
			if ejecutor._t_anim_patada <= 0.0:
				ejecutor._en_carrera_tiro_libre = false
				ejecutor._t_anim_patada = 0.28

	if progreso >= 1.0:
		_en_secuencia_carrera_tl = false
		_aplicar_impacto_balon_post_carrera()


func _aplicar_impacto_balon_post_carrera() -> void:
	if balon == null:
		return

	_disparo_realizado = true
	_tiempo_post_impacto = 0.0

	var ejecutor: Jugador3D = _obtener_ejecutor()
	var pos_b_exacta: Vector3 = balon.global_position
	var pos_final_tiro: Vector3 = pos_b_exacta
	var dir_inercia: Vector3 = (_pos_impacto_carrera_tl - _pos_inicio_carrera_tl)
	dir_inercia.y = 0.0
	dir_inercia = dir_inercia.normalized() if dir_inercia.length_squared() > 0.01 else Vector3(_dir_tiro_pendiente.x, 0.0, _dir_tiro_pendiente.z).normalized()
	_vel_follow_through_tl = dir_inercia * 3.1

	if ejecutor and is_instance_valid(ejecutor):
		ejecutor._en_carrera_tiro_libre = false
		pos_final_tiro = Vector3(ejecutor.global_position.x, 0.0, ejecutor.global_position.z)
		ejecutor.fijar_en_saque(true, pos_final_tiro)
		ejecutor._t_anim_patada = 0.28
		ejecutor.rotation.y = atan2(-_dir_tiro_pendiente.x, -_dir_tiro_pendiente.z)
		ejecutor.rotation.x = 0.0
		ejecutor.rotation.z = 0.0
		ejecutor.velocity = Vector3.ZERO

	# Salto reactivo sincronizado de la barrera ante tiros con elevación hacia portería
	if (_accion_tactica_pendiente == "" and _dir_tiro_pendiente.y > 0.14) or _accion_tactica_pendiente == "TIRO":
		for i: int in range(_defensores_barrera.size()):
			var def: Jugador3D = _defensores_barrera[i]
			if def != null and is_instance_valid(def) and def.en_pose_barrera:
				def.iniciar_salto_barrera(0.06 + float(i) * 0.025, 0.42)

	if _accion_tactica_pendiente != "":
		var accion_act: String = _accion_tactica_pendiente
		_accion_tactica_pendiente = ""
		_ejecutando_impacto_tactico = true
		if camara != null:
			camara.notificar_impacto_tiro_libre()
		if ejecutor and is_instance_valid(ejecutor):
			balon.sacador_autorizado = ejecutor
			if accion_act == "TAP_PIE" or accion_act == "TAP_HUECO":
				_ejecutar_pase_motor_real(ejecutor, _destino_tactico_pendiente, accion_act == "TAP_HUECO")
			else:
				var dir_tactica: Vector3 = _direccion_apuntado_tactico if _direccion_apuntado_tactico.length_squared() > 0.01 else _base_forward_tl
				ejecutor.rotation.y = atan2(-dir_tactica.x, -dir_tactica.z)
				ejecutor._direccion_deseada = dir_tactica
				ejecutor.direccion_virtual = Vector2(dir_tactica.x, dir_tactica.z)
				ejecutor.tomar_posesion(balon)
				balon.global_position = pos_b_exacta
				if accion_act == "PASE":
					ejecutor.ejecutar_pase(_potencia_tactica_pendiente, _subtipo_tactico_pendiente)
				elif accion_act == "HUECO":
					ejecutor.ejecutar_pase_hueco(_potencia_tactica_pendiente)
				elif accion_act == "TIRO":
					ejecutor.ejecutar_tiro(_potencia_tactica_pendiente, _subtipo_tactico_pendiente)
		_ejecutando_impacto_tactico = false
		toques_en_jugada = balon.toques_en_jugada
		return

	if ejecutor and is_instance_valid(ejecutor):
		ejecutor.soltar_posesion()

	if camara != null:
		camara.notificar_impacto_tiro_libre()

	# Notificar de inmediato al arquero rival con el vector de velocidad del tiro para reacción explosiva
	if portero_rival and is_instance_valid(portero_rival) and portero_rival.has_method("_reaccionar_a_disparo_inmediato"):
		portero_rival._reaccionar_a_disparo_inmediato(pos_final_tiro, _impulso_pendiente / balon.mass)

	balon.sacador_autorizado = null
	var cam_activa: Camera3D = camara if camara != null else get_viewport().get_camera_3d()
	if absf(_comba_pendiente) > 0.04 or _es_cucharita_pendiente or _intensidad_folha_pendiente > 0.02:
		balon.liberar_tiro_libre_swipe(
			_impulso_pendiente,
			_comba_pendiente,
			0,
			cam_activa,
			_es_cucharita_pendiente,
			_intensidad_folha_pendiente,
			_t_vuelo_estimado_pendiente
		)
	else:
		balon.liberar(_impulso_pendiente, 0, false)
	toques_en_jugada = balon.toques_en_jugada

	# Mantener la cinta de trayectoria y barra brevemente tras el impacto (+0.15s) como en eFootball
	var tw_trazo: Tween = create_tween()
	tw_trazo.tween_interval(0.15)
	tw_trazo.tween_callback(func() -> void:
		_swipe_puntos.clear()
		_swipe_pos_actual = Vector2.ZERO
		_dir_salida_swipe = Vector2.ZERO
		_vel_pico_inicial_swipe = 0.0
		_puntos_arco_3d_preview.clear()
		_puntos_arco_3d_bloqueado.clear()
		if barra_potencia_swipe:
			barra_potencia_swipe.visible = false
		if capa_trazo_swipe:
			capa_trazo_swipe.queue_redraw()
			if estado_actual == EstadoEntrenamiento.LIVE_PLAY:
				capa_trazo_swipe.visible = false
	)


func _on_capa_trazo_swipe_draw() -> void:
	if capa_trazo_swipe == null:
		return
	var arco_3d_activo: PackedVector3Array = _puntos_arco_3d_preview if _capturando_swipe else _puntos_arco_3d_bloqueado
	var mostrar_trazo_live: bool = (estado_actual == EstadoEntrenamiento.LIVE_PLAY and arco_3d_activo.size() >= 2)
	if estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP and not mostrar_trazo_live:
		return

	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var x_divisoria: float = view_size.x * 0.45

	# 1. Línea divisoria sutil de Pantalla Dividida (Izquierda < 45% Dirección/Altura | Derecha >= 45% Swipe & Hold)
	if estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP and not _disparo_realizado and not _vista_cenital_alterna:
		var y_top_div: float = 75.0
		var y_bot_div: float = view_size.y - 54.0
		var y_cursor: float = y_top_div
		while y_cursor < y_bot_div:
			capa_trazo_swipe.draw_line(
				Vector2(x_divisoria, y_cursor),
				Vector2(x_divisoria, minf(y_cursor + 8.0, y_bot_div)),
				Color(0.45, 0.78, 1.0, 0.22),
				1.5,
				true
			)
			y_cursor += 18.0

	# 2. Columna vertical cian variable de apuntado y barra horizontal de potencia bajo el balón (estilo eFootball)
	if not _vista_cenital_alterna and camara != null and balon != null and is_instance_valid(balon):
		var pos_b_mundo: Vector3 = balon.global_position
		if not camara.is_position_behind(pos_b_mundo):
			var pos_balon_2d: Vector2 = camara.unproject_position(pos_b_mundo)

			if estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP and arco_3d_activo.size() < 2 and not _disparo_realizado:
				var dir_mira_tl: Vector3 = camara.obtener_direccion_apuntado_tl()
				var dist_mira_tl: float = clampf((20.0 - pos_b_mundo.x) / maxf(0.2, dir_mira_tl.x), 3.0, 22.0) if dir_mira_tl.x > 0.1 else 10.0
				var alt_tope_col: float = lerpf(0.78, 3.05, clampf(_factor_altura_base_tl, 0.0, 1.0))
				var pos_tope_mira: Vector3 = pos_b_mundo + dir_mira_tl * minf(dist_mira_tl, 5.0) + Vector3(0.0, alt_tope_col, 0.0)
				if not camara.is_position_behind(pos_tope_mira):
					var pos_tope_2d: Vector2 = camara.unproject_position(pos_tope_mira)
					var dir_col_2d: Vector2 = pos_tope_2d - pos_balon_2d
					var perp_col: Vector2 = Vector2(-dir_col_2d.y, dir_col_2d.x).normalized() if dir_col_2d.length_squared() > 0.01 else Vector2.RIGHT
					var poly_col: PackedVector2Array = PackedVector2Array([
						pos_balon_2d - perp_col * 9.0,
						pos_balon_2d + perp_col * 9.0,
						pos_tope_2d + perp_col * 6.5,
						pos_tope_2d - perp_col * 6.5
					])
					capa_trazo_swipe.draw_colored_polygon(poly_col, Color(0.14, 0.90, 0.88, 0.34))
					capa_trazo_swipe.draw_line(pos_balon_2d, pos_tope_2d, Color(0.52, 0.98, 0.96, 0.58), 2.2, true)

			var ancho_bh: float = 92.0
			var alto_bh: float = 7.0
			var rect_bh: Rect2 = Rect2(pos_balon_2d.x - ancho_bh * 0.5, pos_balon_2d.y + 20.0, ancho_bh, alto_bh)
			capa_trazo_swipe.draw_rect(rect_bh, Color(0.05, 0.08, 0.12, 0.82), true)
			if arco_3d_activo.size() >= 2:
				var pot_norm: float = clampf(_potencia_swipe_actual, 0.0, 1.0)
				var fill_w: float = ancho_bh * pot_norm
				var col_grad: Color = (
					Color(0.22, 0.90, 0.35, 0.95).lerp(Color(0.98, 0.85, 0.18, 0.96), pot_norm * 2.0)
					if pot_norm < 0.5
					else Color(0.98, 0.85, 0.18, 0.96).lerp(Color(0.98, 0.24, 0.18, 0.98), (pot_norm - 0.5) * 2.0)
				)
				capa_trazo_swipe.draw_rect(Rect2(rect_bh.position.x, rect_bh.position.y, fill_w, alto_bh), col_grad, true)
			capa_trazo_swipe.draw_rect(rect_bh, Color(0.75, 0.92, 1.0, 0.72), false, 1.2)

	# 3. Cinta balística 3D cian proyectada desde el balón hacia la portería
	if arco_3d_activo.size() < 2 or camara == null or not is_instance_valid(camara) or _vista_cenital_alterna:
		return

	var pts_2d: PackedVector2Array = PackedVector2Array()
	for pt_3d: Vector3 in arco_3d_activo:
		if not camara.is_position_behind(pt_3d):
			pts_2d.append(camara.unproject_position(pt_3d))

	if pts_2d.size() < 2:
		return

	var total_seg: int = pts_2d.size() - 1
	var col_cuerpo_3d: Color = Color(0.10, 0.88, 0.86, 0.48)
	for i: int in range(total_seg):
		var p_a: Vector2 = pts_2d[i]
		var p_b: Vector2 = pts_2d[i + 1]
		var dir_ab: Vector2 = p_b - p_a
		if dir_ab.length_squared() < 0.01:
			continue
		var perp_ab: Vector2 = Vector2(-dir_ab.y, dir_ab.x).normalized()
		var w_a: float = lerpf(9.0, 2.75, float(i) / float(total_seg))
		var w_b: float = lerpf(9.0, 2.75, float(i + 1) / float(total_seg))
		var trap: PackedVector2Array = PackedVector2Array([
			p_a - perp_ab * w_a,
			p_a + perp_ab * w_a,
			p_b + perp_ab * w_b,
			p_b - perp_ab * w_b
		])
		capa_trazo_swipe.draw_colored_polygon(trap, col_cuerpo_3d)

	capa_trazo_swipe.draw_polyline(pts_2d, Color(0.65, 0.99, 0.96, 0.88), 2.8, true)

	var pt_punta: Vector2 = pts_2d[-1]
	var pt_prev: Vector2 = pts_2d[maxi(0, pts_2d.size() - 2)]
	var dir_punta: Vector2 = (pt_punta - pt_prev).normalized()
	if dir_punta.length_squared() > 0.01:
		var perp_punta: Vector2 = Vector2(-dir_punta.y, dir_punta.x)
		var ala_izq: Vector2 = pt_punta - dir_punta * 13.0 + perp_punta * 7.5
		var ala_der: Vector2 = pt_punta - dir_punta * 13.0 - perp_punta * 7.5
		capa_trazo_swipe.draw_colored_polygon(PackedVector2Array([pt_punta + dir_punta * 4.0, ala_izq, ala_der]), Color(0.75, 1.0, 0.98, 0.96))


# ==============================================================================
# 4. BOTONES AUXILIARES Y TEMPORIZADOR DE 4 SEGUNDOS EN EJECUCIÓN
# ==============================================================================

func _actualizar_hud_cuenta_4s(segundos_restantes: float, activa: bool) -> void:
	if es_entrenamiento_activo():
		activa = false
	cuenta_regresiva_4s_actualizada.emit(segundos_restantes, activa)
	if panel_cuenta_4s:
		panel_cuenta_4s.visible = activa
	if not activa:
		return
	if barra_cuenta_4s:
		barra_cuenta_4s.max_value = tiempo_saque
		barra_cuenta_4s.value = clampf(segundos_restantes, 0.0, tiempo_saque)
	if label_cuenta_4s:
		label_cuenta_4s.text = "⏱ SAQUE REGLAMENTARIO: %.1f s" % maxf(0.0, segundos_restantes)
		if segundos_restantes <= 1.5:
			label_cuenta_4s.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3, 1.0))
		else:
			label_cuenta_4s.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))


func _on_timer_saque_4s_timeout() -> void:
	if es_entrenamiento_activo():
		return
	if estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP or _disparo_realizado or _en_secuencia_carrera_tl:
		return
	_capturando_swipe = false
	_swipe_touch_id = -1
	_pan_touch_id = -1
	_swipe_puntos.clear()
	_swipe_pos_actual = Vector2.ZERO
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()
	if barra_potencia_swipe:
		barra_potencia_swipe.visible = false
	if capa_trazo_swipe:
		capa_trazo_swipe.queue_redraw()
	_actualizar_hud_cuenta_4s(0.0, false)
	_reproducir_pitido_arbitral()
	_iniciar_ciclo_fin_jugada("Tiempo agotado (4s)")


func _on_cambiar_vista_pressed() -> void:
	if estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP or _disparo_realizado or _en_secuencia_carrera_tl or _en_pausa_post_swipe_tl or camara == null:
		return
	_aplicar_modo_vista_tactica_o_tiro(not _vista_cenital_alterna, false)


func _aplicar_modo_vista_tactica_o_tiro(es_tactica: bool, inmediato: bool = false) -> void:
	_vista_cenital_alterna = es_tactica
	_capturando_swipe = false
	_swipe_puntos.clear()
	_swipe_pos_actual = Vector2.ZERO
	_dir_salida_swipe = Vector2.ZERO
	_vel_pico_inicial_swipe = 0.0
	_puntos_arco_3d_preview.clear()
	_puntos_arco_3d_bloqueado.clear()

	if es_tactica:
		# Vista Táctica / Cenital (HUD estándar TouchControls: el modo Ataque/Defensa lo decide la posesión del motor)
		_direccion_apuntado_tactico = _base_forward_tl
		if _indicador_cono_pase:
			_indicador_cono_pase.visible = true
		if camara:
			if inmediato:
				camara.regresar_a_broadcast(0.0)
			else:
				camara.regresar_a_broadcast(0.20)
		if capa_trazo_swipe:
			capa_trazo_swipe.visible = false
			capa_trazo_swipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
			capa_trazo_swipe.queue_redraw()
		if barra_potencia_swipe:
			barra_potencia_swipe.visible = false
		if touch_controls:
			touch_controls.visible = true
			touch_controls.set_process_input(true)
			touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_transferir_control_a(_obtener_ejecutor())
		if label_guia_swipe:
			label_guia_swipe.visible = true
			label_guia_swipe.text = "VISTA TÁCTICA: APUNTA CON EL JOYSTICK Y USA LOS BOTONES DE JUEGO"
		if btn_cambiar_vista:
			btn_cambiar_vista.text = "Vista disparo"
	else:
		# Vista Trasera OTS (Disparo directo con trazo curvo / Magnus)
		var pateador_ots: Jugador3D = _obtener_ejecutor()
		setup_kicker_transform(pateador_ots, balon.global_position if balon != null else _pos_ejecucion_efectiva, Vector3(20.0, 0.0, 0.0))

		if _indicador_cono_pase:
			_indicador_cono_pase.visible = false
		if camara:
			camara.activar_camara_tiro_libre(
				balon.global_position,
				Vector3(20.0, 0.0, 0.0),
				distancia_barrera,
				0.0,
				_base_forward_tl,
				inmediato
			)
		_factor_altura_base_tl = camara.obtener_factor_altura_tl() if camara != null else 0.58
		if touch_controls:
			touch_controls.visible = false
			touch_controls.set_process_input(false)
			touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if touch_controls.has_method("_soltar_joystick"):
				touch_controls._soltar_joystick()
		if capa_trazo_swipe:
			capa_trazo_swipe.visible = true
			capa_trazo_swipe.mouse_filter = Control.MOUSE_FILTER_PASS
			capa_trazo_swipe.queue_redraw()
		if label_guia_swipe:
			label_guia_swipe.visible = true
			label_guia_swipe.text = "◀ IZQUIERDA: DIRECCIÓN Y ALTURA  •  DERECHA: DESLIZA Y MANTÉN PARA POTENCIA Y ARCO ▶"
		if btn_cambiar_vista:
			btn_cambiar_vista.text = "Cambiar vista"


## Transfiere el foco de control del usuario con la misma ruta que el partido normal
## (grupo `jugador_activo`, cámara y TouchControls se sincronizan en Jugador3D._asignar_control_a_este_jugador)
func _transferir_control_a(nuevo_jugador: Jugador3D) -> void:
	if nuevo_jugador == null or not is_instance_valid(nuevo_jugador):
		return
	_jugador_activo_actual = nuevo_jugador
	nuevo_jugador._asignar_control_a_este_jugador()


func _on_bloqueo_barrera_realizado(defensor: Jugador3D, _zona: String) -> void:
	var nombre_def: String = "DEFENSOR"
	if defensor and is_instance_valid(defensor):
		nombre_def = defensor.nombre_jugador if defensor.nombre_jugador != "" else ("#%d" % defensor.dorsal)
	var txt: String = "¡BLOQUEO DE LA BARRERA (%s)! ¡SIGUE LA JUGADA!" % nombre_def
	_ultimo_mensaje_atajada = txt
	_mostrar_banner_resultado(txt)
	if estado_actual == EstadoEntrenamiento.LIVE_PLAY:
		_liberar_barrera_a_ia()
		_registrar_rebote()


func _on_mano_en_barrera(defensor: Jugador3D, _posicion: Vector3, es_penal: bool) -> void:
	_reproducir_pitido_arbitral()
	_disparo_realizado = false
	_en_secuencia_carrera_tl = false
	var nombre_def: String = "DEFENSOR"
	if defensor and is_instance_valid(defensor):
		nombre_def = defensor.nombre_jugador if defensor.nombre_jugador != "" else ("#%d" % defensor.dorsal)
	
	var txt: String = ""
	if es_penal:
		txt = "¡MANO EN LA BARRERA DENTRO DEL ÁREA! ¡PENALTI SANCIONADO! (%s)" % nombre_def
	else:
		txt = "¡MANO EN LA BARRERA! ¡TIRO LIBRE DIRECTO! (%s)" % nombre_def

	_ultimo_mensaje_atajada = txt
	_mostrar_banner_resultado(txt)
	_iniciar_ciclo_fin_jugada(txt)


func _on_elegir_lanzador_pressed() -> void:
	if estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP or _disparo_realizado or _en_secuencia_carrera_tl or _en_pausa_post_swipe_tl:
		return

	var candidatos: Array[Jugador3D] = []
	if lanzador: candidatos.append(lanzador)
	if companero_banda: candidatos.append(companero_banda)
	if companero_frontal: candidatos.append(companero_frontal)
	if candidatos.is_empty():
		return

	var idx_actual: int = candidatos.find(_jugador_activo_actual)
	var siguiente_idx: int = (idx_actual + 1) % candidatos.size()
	var nuevo_lanzador: Jugador3D = candidatos[siguiente_idx]

	var actual: Jugador3D = _jugador_activo_actual if _jugador_activo_actual != null else lanzador
	if actual != nuevo_lanzador and balon != null:
		var pos_antigua_nuevo: Vector3 = nuevo_lanzador.global_position

		# Configurar al nuevo lanzador con setup_kicker_transform centralizado
		setup_kicker_transform(nuevo_lanzador, balon.global_position, Vector3(20.0, 0.0, 0.0))
		nuevo_lanzador.es_opcion_de_pase = false

		actual.es_controlado = false
		actual.global_position = pos_antigua_nuevo
		actual.global_position.y = 0.0
		actual.look_at(balon.global_position, Vector3.UP)
		actual.rotation.x = 0.0
		actual.rotation.z = 0.0
		actual.fijar_en_saque(false)
		actual.set_congelado(false)
		actual.set_physics_process(true)
		actual.es_opcion_de_pase = true

		_jugador_activo_actual = nuevo_lanzador
		if camara != null and not _vista_cenital_alterna:
			camara._sincronizar_etiquetas_ots_jugadores(true)

	_mostrar_banner_resultado("EJECUTOR: #%d %s" % [
		_jugador_activo_actual.dorsal if _jugador_activo_actual else 10,
		_jugador_activo_actual.nombre_jugador if (_jugador_activo_actual and _jugador_activo_actual.nombre_jugador != "") else "J. Álvarez"
	])


func _on_cambio_posicion_pressed() -> void:
	if estado_actual == EstadoEntrenamiento.TRANSICION_FADE or _en_secuencia_carrera_tl or _en_pausa_post_swipe_tl:
		return
	_entrar_estado_seleccion_posicion(true)


func _on_salir_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/MenuEntrenamiento.tscn")


# ==============================================================================
# 5. CICLO DE FALLO / GOL Y FUNDIDO A NEGRO (FADE TO BLACK)
# ==============================================================================

func _physics_process(delta: float) -> void:
	if balon != null and is_instance_valid(balon):
		toques_en_jugada = balon.toques_en_jugada
	if estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP:
		_procesar_setup_tiro_libre(delta)
	elif estado_actual == EstadoEntrenamiento.LIVE_PLAY:
		_procesar_live_play(delta)


## FREE_KICK_SETUP (balón parado): único código propio del entrenamiento durante el setup.
## Mantiene barrera y lanzador en su sitio hasta el golpeo; compañeros y arquero usan la IA real del partido.
func _procesar_setup_tiro_libre(delta: float) -> void:
	# Actualizar cuenta regresiva visual de 4 segundos solo si no es entrenamiento y el temporizador está activo
	if not es_entrenamiento_activo() and not _disparo_realizado and not _en_secuencia_carrera_tl and not _en_pausa_post_swipe_tl and timer_saque_4s != null and not timer_saque_4s.is_stopped():
		_actualizar_hud_cuenta_4s(timer_saque_4s.time_left, true)

	# Mantener fija la barrera en su sitio ÚNICAMENTE durante la fase previa de saque
	if not _disparo_realizado:
		for i: int in range(mini(_defensores_barrera.size(), _posiciones_barrera.size())):
			var def: Jugador3D = _defensores_barrera[i]
			if def and is_instance_valid(def):
				def.global_position = _posiciones_barrera[i]
				def.velocity = Vector3.ZERO

	# Fijación del lanzador y orientación por vector en modo preparación de tiro libre
	if not _disparo_realizado and not _en_secuencia_carrera_tl and not _en_pausa_post_swipe_tl:
		var pateador: Jugador3D = _jugador_activo_actual if _jugador_activo_actual != null else lanzador
		if pateador and is_instance_valid(pateador):
			pateador.global_position = _pos_fija_lanzador
			pateador.velocity = Vector3.ZERO
			pateador._pos_anclaje_saque = _pos_fija_lanzador
			pateador.fijar_en_saque(true, _pos_fija_lanzador)
			
			if _vista_cenital_alterna:
				# 1. Leer entrada del joystick virtual o flechas de teclado
				var joy: Vector2 = Vector2.ZERO
				if touch_controls and is_instance_valid(touch_controls):
					joy = touch_controls.obtener_direccion_joystick()
				if joy.length_squared() < 0.01:
					joy = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
				
				if joy.length_squared() > 0.04:
					_direccion_apuntado_tactico = Vector3(joy.x, 0.0, joy.y).normalized()
				
				# 2. Rotar el modelo del jugador exclusivamente sobre su eje central Y para encarar la flecha
				var angulo_apuntado: float = atan2(-_direccion_apuntado_tactico.x, -_direccion_apuntado_tactico.z)
				pateador.rotation.y = lerp_angle(pateador.rotation.y, angulo_apuntado, clampf(14.0 * delta, 0.0, 1.0))
				pateador.rotation.x = 0.0
				pateador.rotation.z = 0.0
				pateador._direccion_deseada = _direccion_apuntado_tactico
				pateador.direccion_virtual = Vector2(_direccion_apuntado_tactico.x, _direccion_apuntado_tactico.z)
			else:
				# En Vista Trasera OTS / Disparo: Mantener al lanzador perfilado en diagonal (~35°) según el paneo actual
				var dir_ots_cam: Vector3 = camara.obtener_direccion_apuntado_tl() if (camara != null) else (Vector3(20.0, 0.0, 0.0) - balon.global_position).normalized()
				dir_ots_cam.y = 0.0
				dir_ots_cam = dir_ots_cam.normalized() if dir_ots_cam.length_squared() > 0.01 else Vector3(1.0, 0.0, 0.0)
				var vec_der_ots: Vector3 = Vector3(-dir_ots_cam.z, 0.0, dir_ots_cam.x).normalized()
				var dir_perfil_ots: Vector3 = (dir_ots_cam * 0.84 + vec_der_ots * 0.34).normalized()
				var angulo_perfil: float = atan2(-dir_perfil_ots.x, -dir_perfil_ots.z)
				pateador.rotation.y = angulo_perfil
				pateador.rotation.x = 0.0
				pateador.rotation.z = 0.0
				if (-pateador.global_transform.basis.z).dot(dir_perfil_ots) < 0.5:
					pateador.rotation.y += PI
				pateador._direccion_deseada = dir_ots_cam
				pateador.direccion_virtual = Vector2.ZERO
		
		# 3. Actualizar indicador visual de puntería (flecha en el suelo en la posición del balón)
		if _indicador_cono_pase and is_instance_valid(_indicador_cono_pase) and balon:
			var mostrar_indicador: bool = (_vista_cenital_alterna and not _disparo_realizado and not _en_secuencia_carrera_tl and not _en_pausa_post_swipe_tl)
			_indicador_cono_pase.visible = mostrar_indicador
			if mostrar_indicador:
				_indicador_cono_pase.global_position = Vector3(balon.global_position.x, 0.02, balon.global_position.z)
				_indicador_cono_pase.rotation.y = atan2(-_direccion_apuntado_tactico.x, -_direccion_apuntado_tactico.z)
				
				# Comprobar si apunta hacia un compañero para teñir verde vs cyan
				var comp_obj: Jugador3D = _obtener_companero_apuntado(_direccion_apuntado_tactico)
				var alineado: bool = false
				if comp_obj != null and balon != null:
					var vec_comp: Vector3 = (comp_obj.global_position - balon.global_position).normalized()
					vec_comp.y = 0.0
					if _direccion_apuntado_tactico.dot(vec_comp) > 0.82:
						alineado = true
				if _mat_cono_pase:
					_mat_cono_pase.albedo_color = Color(0.25, 0.95, 0.45, 0.92) if alineado else Color(0.2, 0.85, 1.0, 0.85)
	elif _indicador_cono_pase and is_instance_valid(_indicador_cono_pase):
		_indicador_cono_pase.visible = false

	if not _vista_cenital_alterna and capa_trazo_swipe != null and capa_trazo_swipe.visible:
		capa_trazo_swipe.queue_redraw()

	if _en_pausa_post_swipe_tl:
		_tiempo_pausa_post_swipe_tl += delta
		var ejecutor_pausa: Jugador3D = _obtener_ejecutor()
		if ejecutor_pausa and is_instance_valid(ejecutor_pausa) and ejecutor_pausa.visual != null:
			ejecutor_pausa.visual.rotation.x = lerpf(ejecutor_pausa.visual.rotation.x, -0.14, clampf(delta * 12.0, 0.0, 1.0))
		if _tiempo_pausa_post_swipe_tl >= _duracion_pausa_post_swipe_tl:
			_en_pausa_post_swipe_tl = false
			_en_secuencia_carrera_tl = true
			_tiempo_carrera_tl = 0.0
			if ejecutor_pausa and is_instance_valid(ejecutor_pausa):
				ejecutor_pausa._en_carrera_tiro_libre = true
				ejecutor_pausa._fase_carrera = 0.0
		return

	if _en_secuencia_carrera_tl:
		_procesar_secuencia_carrera_tl(delta)
		return


# ==============================================================================
# 4. TRANSICIÓN FREE_KICK_SETUP -> LIVE_PLAY (el motor de partido toma el control)
# ==============================================================================

## Se dispara en el instante exacto en que el balón recibe impulso: trazo OTS, Pase, Hueco o Tiro del motor real.
func _on_balon_liberado() -> void:
	if estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP:
		return
	_iniciar_live_play("¡BALÓN EN JUEGO!")


## Pasa el control del escenario 100% al motor normal: libera barrera/lanzador/compañeros y activa el HUD por posesión.
func _iniciar_live_play(motivo: String) -> void:
	if estado_actual == EstadoEntrenamiento.LIVE_PLAY or estado_actual == EstadoEntrenamiento.TRANSICION_FADE:
		return
	estado_actual = EstadoEntrenamiento.LIVE_PLAY
	_disparo_realizado = true
	_intentos_totales += 1
	_tiempo_post_impacto = 0.0
	_tiempo_posesion_defensiva = 0.0
	_tiempo_sin_movimiento_balon = 0.0
	_buscando_rebote = false
	_capturando_swipe = false
	_pan_touch_id = -1
	var tiene_trazo_activo: bool = (_swipe_puntos.size() >= 2 or _puntos_arco_3d_bloqueado.size() >= 2)
	_pos_origen_golpeo = balon.global_position if balon != null else _pos_ejecucion_efectiva

	if timer_saque_4s:
		timer_saque_4s.stop()
	_actualizar_hud_cuenta_4s(0.0, false)
	if _indicador_cono_pase:
		_indicador_cono_pase.visible = false
	if contenedor_botones_aux:
		contenedor_botones_aux.visible = false

	# Barrera: sigue activa una ventana corta para poder bloquear el disparo; luego usa la IA defensiva normal
	_barrera_en_ventana = false
	for def: Jugador3D in _defensores_barrera:
		if def != null and is_instance_valid(def) and def.en_pose_barrera:
			_barrera_en_ventana = true
	_t_ventana_barrera = VENTANA_BARRERA_VIVA
	if not _barrera_en_ventana:
		_liberar_barrera_a_ia()

	# Lanzador: ventana de 2 pasos de desaceleración post-impacto (0.45 s) y vuelve a ser jugador controlable
	var kicker: Jugador3D = _obtener_ejecutor()
	if kicker != null:
		_kicker_en_cooldown = kicker
		_t_cooldown_golpeo = COOLDOWN_GOLPEO_LANZADOR

	# Compañeros: sin anclas ni congelados; Jugador3D._procesar_ia_tactica decide apoyo, desmarque o rechace
	for local: Jugador3D in _obtener_locales_entrenamiento():
		if local == kicker:
			continue
		local.fijar_en_saque(false)
		local.set_congelado(false)
		local.set_physics_process(true)

	# Cámara: tras un tiro OTS sigue el vuelo del balón hasta el arco y luego corta ágilmente a transmisión
	_regresar_camara_pendiente = (not _vista_cenital_alterna) and camara != null
	_t_regreso_camara = REGRESO_CAMARA_TRAS_TIRO_S

	if capa_trazo_swipe:
		capa_trazo_swipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not tiene_trazo_activo:
			capa_trazo_swipe.visible = false
		capa_trazo_swipe.queue_redraw()
	if barra_potencia_swipe and not tiene_trazo_activo:
		barra_potencia_swipe.visible = false
	if touch_controls:
		touch_controls.visible = true
		touch_controls.set_process_input(true)
		touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if label_guia_swipe:
		label_guia_swipe.visible = true
		label_guia_swipe.text = "¡JUEGO EN VIVO! DISPUTA EL REBOTE Y CONTINÚA LA JUGADA"
	_mostrar_banner_resultado(motivo)
	_tiempo_banner_vivo = 2.2


## Rompe la formación de barrera: los defensores pasan a la IA defensiva normal de marcaje y despeje
func _liberar_barrera_a_ia() -> void:
	_barrera_en_ventana = false
	for def: Jugador3D in _defensores_barrera:
		if def == null or not is_instance_valid(def):
			continue
		def.fijar_en_saque(false)
		def.establecer_pose_barrera(false)
		def.set_congelado(false)
		def.set_physics_process(true)


## Devuelve el jugador local que ejecuta la falta (cursor activo del motor o, en su defecto, el lanzador original)
func _obtener_ejecutor() -> Jugador3D:
	if _jugador_activo_actual != null and is_instance_valid(_jugador_activo_actual):
		return _jugador_activo_actual
	return lanzador


## Los tres jugadores locales de la escena de entrenamiento (sin nulos)
func _obtener_locales_entrenamiento() -> Array[Jugador3D]:
	var res: Array[Jugador3D] = []
	for j: Jugador3D in [lanzador, companero_banda, companero_frontal]:
		if j != null and is_instance_valid(j):
			res.append(j)
	return res


## Jugador local que el motor tiene como cursor del usuario (grupo `jugador_activo`)
func _obtener_jugador_activo_motor() -> Jugador3D:
	for n: Node in get_tree().get_nodes_in_group("jugador_activo"):
		var j: Jugador3D = n as Jugador3D
		if j != null and j.equipo == Jugador3D.Equipo.LOCAL:
			return j
	return null


## Marca un rebote/desvío: el cursor buscará al local más cercano al balón y acorta suavemente el regreso a transmisión
func _registrar_rebote() -> void:
	_buscando_rebote = true
	_t_reevaluar_cursor = 0.0
	if _regresar_camara_pendiente:
		_t_regreso_camara = minf(_t_regreso_camara, 0.42)


# ==============================================================================
# 5. LIVE_PLAY: partido real hasta una condición terminal (gol, fuera, arquero, rival consolidado)
# ==============================================================================

func _procesar_live_play(delta: float) -> void:
	if balon == null or not is_instance_valid(balon):
		return

	_tiempo_post_impacto += delta
	if _tiempo_banner_vivo > 0.0:
		_tiempo_banner_vivo = maxf(0.0, _tiempo_banner_vivo - delta)
		if _tiempo_banner_vivo <= 0.0:
			if banner_resultado:
				banner_resultado.visible = false
			if label_guia_swipe:
				label_guia_swipe.visible = false

	var pos_b: Vector3 = balon.global_position
	var vel_lineal: float = balon.linear_velocity.length()

	_actualizar_cooldown_golpeo(delta)
	_actualizar_ventana_barrera(delta, pos_b)

	if _regresar_camara_pendiente and camara != null:
		_t_regreso_camara -= delta
		if _t_regreso_camara <= 0.0:
			_regresar_camara_pendiente = false
			camara.regresar_a_broadcast(0.26)

	# Condiciones terminales 2: gol en arco propio (contraataque rival), arco rival o salida por cal
	if pos_b.x <= -19.95 and Porteria3D.esta_dentro_marco_gol(pos_b.y, pos_b.z):
		balon.esta_fuera_de_juego = true
		_iniciar_ciclo_fin_jugada("¡CONTRAATAQUE RIVAL! REINICIANDO TIRO LIBRE")
		return
	if pos_b.x >= 20.00 and Porteria3D.esta_dentro_marco_gol(pos_b.y, pos_b.z):
		_on_area_gol_derecha_body_entered(balon)
		if estado_actual == EstadoEntrenamiento.TRANSICION_FADE:
			return
	if absf(pos_b.x) >= 20.05:
		var dentro_marco: bool = Porteria3D.esta_dentro_marco_gol(pos_b.y, pos_b.z)
		if not dentro_marco:
			balon.esta_fuera_de_juego = true
			_iniciar_ciclo_fin_jugada("¡FUERA EN CAMPO PROPIO! REINICIANDO" if pos_b.x < 0.0 else "¡FUERA! SAQUE DE PUERTA")
			return
	if absf(pos_b.z) > 10.08:
		balon.esta_fuera_de_juego = true
		_iniciar_ciclo_fin_jugada("¡FUERA DE BANDA!")
		return

	# Condiciones terminales 3: arquero asegura en manos, despeje hacia mitad propia o posesión rival > 2.0 s
	var portador: Jugador3D = null
	if balon.esta_siendo_conducido() and balon.portador_actual != null and is_instance_valid(balon.portador_actual):
		portador = balon.portador_actual as Jugador3D
	if pos_b.x < -2.5 and (portador == null or portador.equipo != Jugador3D.Equipo.LOCAL):
		_iniciar_ciclo_fin_jugada("¡DESPEJE DEFENSIVO! REINICIANDO TIRO LIBRE")
		return
	if portador != null and portador.equipo != Jugador3D.Equipo.LOCAL:
		if portador.tiene_balon_en_manos:
			_iniciar_ciclo_fin_jugada(_ultimo_mensaje_atajada if _ultimo_mensaje_atajada != "" else "¡EL ARQUERO ATRAPA Y ASEGURA EL BALÓN!")
			return
		_tiempo_posesion_defensiva += delta
		if _tiempo_posesion_defensiva >= LIMITE_POSESION_RIVAL_S:
			_iniciar_ciclo_fin_jugada(_ultimo_mensaje_atajada if _ultimo_mensaje_atajada != "" else "RECUPERACIÓN DEFENSIVA")
			return
	elif portador != null and portador.equipo == Jugador3D.Equipo.LOCAL:
		_tiempo_posesion_defensiva = 0.0
	else:
		if balon.ultimo_toque_equipo != 0 and balon.linear_velocity.x < -1.5:
			_tiempo_posesion_defensiva += delta * 0.5
			if _tiempo_posesion_defensiva >= LIMITE_POSESION_RIVAL_S:
				_iniciar_ciclo_fin_jugada("DESPEJE RIVAL — REINICIANDO TIRO LIBRE")
				return
		else:
			_tiempo_posesion_defensiva = maxf(0.0, _tiempo_posesion_defensiva - delta * 0.35)

	# Desvío no registrado por señales (poste, travesaño): el balón pierde velocidad tras el impacto
	if not _buscando_rebote and portador == null and _tiempo_post_impacto > 0.45 and vel_lineal < 8.0:
		_registrar_rebote()

	_actualizar_control_en_vivo(delta, portador)

	if _tiempo_post_impacto >= TIEMPO_MAX_LIVE_PLAY_S:
		_iniciar_ciclo_fin_jugada("JUGADA FINALIZADA — REINICIANDO TIRO LIBRE")
		return

	# Seguridad: balón detenido sin dueño (> 4.5 s)
	if vel_lineal < 0.15 and portador == null:
		_tiempo_sin_movimiento_balon += delta
		if _tiempo_sin_movimiento_balon >= 4.5:
			_iniciar_ciclo_fin_jugada("BALÓN DETENIDO — FIN DE LA JUGADA")
			return
	else:
		_tiempo_sin_movimiento_balon = 0.0


## Tras el golpeo el ejecutor realiza 2 pasos naturales de desaceleración hacia adelante (0.45 s) y luego queda libre
func _actualizar_cooldown_golpeo(delta: float) -> void:
	if _kicker_en_cooldown == null:
		return
	_t_cooldown_golpeo -= delta
	if _t_cooldown_golpeo > 0.0:
		if is_instance_valid(_kicker_en_cooldown):
			var factor_freno: float = clampf(_t_cooldown_golpeo / COOLDOWN_GOLPEO_LANZADOR, 0.0, 1.0)
			var pos_ft: Vector3 = _kicker_en_cooldown.global_position + _vel_follow_through_tl * factor_freno * delta
			pos_ft.y = 0.0
			_kicker_en_cooldown._en_carrera_tiro_libre = (factor_freno > 0.35)
			_kicker_en_cooldown._pos_anclaje_saque = pos_ft
			_kicker_en_cooldown.global_position = pos_ft
		return
	var kicker: Jugador3D = _kicker_en_cooldown
	_kicker_en_cooldown = null
	_vel_follow_through_tl = Vector3.ZERO
	if is_instance_valid(kicker):
		kicker._en_carrera_tiro_libre = false
		kicker.fijar_en_saque(false)
		kicker.set_congelado(false)


## Mantiene activa la barrera durante su ventana de bloqueo y la libera
## cuando el tiempo expira o el balón ya ha superado la zona de barrera.
func _actualizar_ventana_barrera(delta: float, pos_b: Vector3) -> void:
	if not _barrera_en_ventana:
		return

	_t_ventana_barrera = maxf(0.0, _t_ventana_barrera - delta)

	var desplazamiento_xz: Vector2 = Vector2(
		pos_b.x - _pos_origen_golpeo.x,
		pos_b.z - _pos_origen_golpeo.z
	)
	var recorrido_xz: float = desplazamiento_xz.length()
	var distancia_liberacion: float = maxf(0.0, distancia_barrera) + 1.2

	var tiempo_expirado: bool = _t_ventana_barrera <= 0.0
	var balon_supero_barrera: bool = recorrido_xz > distancia_liberacion

	if tiempo_expirado or balon_supero_barrera:
		_liberar_barrera_a_ia()


## Cursor del usuario: sigue al portador local; en rebotes pasa al local más cercano al punto de caída del balón
func _actualizar_control_en_vivo(delta: float, portador: Jugador3D) -> void:
	var activo: Jugador3D = _obtener_jugador_activo_motor()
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
	_t_reevaluar_cursor = 0.2
	var ref: Jugador3D = activo if activo != null else lanzador
	if ref == null:
		return
	var cercano: Jugador3D = ref.obtener_local_mas_cercano(balon.global_position)
	if cercano == null or cercano == activo:
		return
	var d_activo: float = activo.global_position.distance_to(balon.global_position) if activo != null else INF
	if d_activo - cercano.global_position.distance_to(balon.global_position) > HISTERESIS_CURSOR_M:
		_transferir_control_a(cercano)


## Callback ante atajadas anatómicas registradas por Balon3D o Jugador3D
func _on_atajada_realizada(zona: String, nombre_arquero: String) -> void:
	var texto_cartel: String = ""
	match zona:
		"atrapada":
			texto_cartel = "¡PARADÓN Y BALÓN ASEGURADO!"
		"manos", "antebrazos":
			texto_cartel = "¡DESVÍO CON LA MANO DE %s!" % nombre_arquero
		"pecho", "cabeza":
			texto_cartel = "¡BLOQUEO DE PECHO DE %s!" % nombre_arquero
		"cruz":
			texto_cartel = "¡ACHIQUE EN CRUZ DE %s!" % nombre_arquero
		"piernas":
			texto_cartel = "¡PARADA CON EL PIE DE %s!" % nombre_arquero
		_:
			texto_cartel = "¡DESVÍO DEL ARQUERO!"

	_ultimo_mensaje_atajada = texto_cartel
	_mostrar_banner_resultado(texto_cartel)

	# Desvío o rebote al área (no es captura en manos): el cursor pasa al local más cercano al punto de caída
	if estado_actual == EstadoEntrenamiento.LIVE_PLAY and balon != null:
		if not (balon.esta_siendo_conducido() and balon.portador_actual == portero_rival):
			_registrar_rebote()


func _on_balon_gol_detectado(es_arco_derecho: bool) -> void:
	if not es_arco_derecho:
		if estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP or estado_actual == EstadoEntrenamiento.LIVE_PLAY:
			_iniciar_ciclo_fin_jugada("¡CONTRAATAQUE RIVAL FINALIZADO! REINICIANDO")
		return
	_on_area_gol_derecha_body_entered(balon)


func _on_area_gol_izquierda_body_entered(body: Node3D) -> void:
	if body != balon:
		return
	if estado_actual == EstadoEntrenamiento.FREE_KICK_SETUP or estado_actual == EstadoEntrenamiento.LIVE_PLAY:
		_iniciar_ciclo_fin_jugada("¡CONTRAATAQUE RIVAL! REINICIANDO TIRO LIBRE")


func _on_area_gol_derecha_body_entered(body: Node3D) -> void:
	if (estado_actual != EstadoEntrenamiento.FREE_KICK_SETUP and estado_actual != EstadoEntrenamiento.LIVE_PLAY):
		return
	if body != balon:
		return

	if not balon.es_gol_valido_posicional(true):
		return

	toques_en_jugada = balon.toques_en_jugada
	if not balon.es_gol_valido_reglamentario():
		_reproducir_pitido_arbitral()
		_iniciar_ciclo_fin_jugada("¡GOL ANULADO! TIRO INDIRECTO SIN 2° TOQUE — SAQUE DE META")
		return

	_goles_convertidos += 1
	_iniciar_ciclo_fin_jugada("¡¡GOOOOL!! (%d/%d)" % [_goles_convertidos, _intentos_totales])


func _mostrar_banner_resultado(texto: String) -> void:
	if banner_resultado and label_resultado:
		label_resultado.text = texto
		banner_resultado.visible = true
	if estado_actual == EstadoEntrenamiento.LIVE_PLAY:
		_tiempo_banner_vivo = 2.2


func _iniciar_ciclo_fin_jugada(motivo: String) -> void:
	if estado_actual == EstadoEntrenamiento.TRANSICION_FADE:
		return

	if timer_saque_4s:
		timer_saque_4s.stop()
	_actualizar_hud_cuenta_4s(0.0, false)
	estado_actual = EstadoEntrenamiento.TRANSICION_FADE
	_disparo_realizado = false
	if _indicador_cono_pase:
		_indicador_cono_pase.visible = false
	if label_guia_swipe:
		label_guia_swipe.visible = false
	if touch_controls:
		touch_controls.visible = false
		touch_controls.set_process_input(false)
		touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if touch_controls.has_method("_soltar_joystick"):
			touch_controls._soltar_joystick()
	if companero_banda and is_instance_valid(companero_banda):
		companero_banda.detener_carrera_espacio()
	if companero_frontal and is_instance_valid(companero_frontal):
		companero_frontal.detener_carrera_espacio()
	_mostrar_banner_resultado(motivo)
	
	if rect_fade == null:
		_entrar_estado_seleccion_posicion(true)
		return
	
	rect_fade.visible = true
	rect_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	
	var tween: Tween = create_tween()
	tween.tween_interval(0.35)
	# Fundido a negro (alfa 0.0 -> 1.0)
	tween.tween_property(rect_fade, "color:a", 1.0, duracion_fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		if balon:
			balon.linear_velocity = Vector3.ZERO
			balon.angular_velocity = Vector3.ZERO
		_entrar_estado_seleccion_posicion(true)
	)
	tween.tween_interval(0.12)
	# Abrir fundido a negro (alfa 1.0 -> 0.0)
	tween.tween_property(rect_fade, "color:a", 0.0, duracion_fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		rect_fade.visible = false
	)
