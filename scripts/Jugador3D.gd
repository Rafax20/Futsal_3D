class_name Jugador3D
extends CharacterBody3D

## Controlador de jugador de futsal 3D Low-Poly con estadísticas OVR (1-99),
## posesión magnética calibrada para evitar robos instantáneos injustos,
## sistema de tiro y pase con potencia variable (mientras más se mantenga, mayor potencia),
## control manual del arquero únicamente cuando atrapa con las manos para distribuir con joystick y pase,
## IA rival balanceada con contención (jockey), pases y disparos, y arqueros reactivos.

enum Equipo {
	LOCAL,
	VISITANTE
}

enum EstadoIA {
	REPOSO,
	PRESIÓN,
	COBERTURA,
	DESMARQUE_APOYO,
	DESMARQUE_OFENSIVO,
	PORTERO_BLOQUEO
}

enum EstadoJugador {
	ENTRADA,
	LIBRE,
	CONDUCIENDO,
	DESMARQUE_OFENSIVO,
	PRESIONANDO,
	CONTENIENDO,
	BARRIDA,
	RECUPERACION,
	PAUSA,
	IDLE_ARQUERO,
	ESTADO_PORTERO_MANOS,
	ACHIQUE_CRUZ_K,
	ATAJADA_BAJA,
	ATAJADA_MEDIA,
	SAQUE_MANO
}

enum TipoTiro {
	NORMAL,
	COLOCADO,
	VASELINA,
	IMPRESIONANTE
}

enum TipoPase {
	RASO,
	ELEVADO,
	IMPRESIONANTE
}

enum TipoHueco {
	FILTRADO_RASO,
	FILTRADO_ELEVADO,
	IMPRESIONANTE
}

signal atajada_realizada(zona: String, nombre_arquero: String)
signal bloqueo_barrera(zona: String)
signal mano_en_barrera(posicion: Vector3, es_penal: bool)
signal llegada_espacio_libre(posicion: Vector3)

@export_group("Barrera Defensiva y Reglas")
## Si es true, sanciona mano antinatural en impactos con los brazos extendidos en T-Pose de la barrera.
## Si es false, inhabilita la capa de colisión de los brazos para emular postura con manos pegadas a la espalda.
@export var sancionar_manos_barrera: bool = true:
	set(valor):
		sancionar_manos_barrera = valor
		establecer_sancion_manos_barrera(valor)

var area_torso_piernas_cabeza: Area3D = null
var area_brazos_manos: Area3D = null

@export_group("Identidad y Rol")
@export var equipo: Equipo = Equipo.LOCAL:
	set(valor):
		equipo = valor
		if is_node_ready():
			_cargar_ficha_futsal_3d()
			_actualizar_colores_uniforme()

@export var nombre_jugador: String = ""
@export var siglas_equipo: String = "RFC"
@export var dorsal: int = 10
@export var posicion_tactica: String = "PIVOT" ## PORTERO, CIERRE, ALA_IZQ, ALA_DER, PIVOT
@export var es_arquero: bool = false:
	set(valor):
		es_arquero = valor
		if valor:
			posicion_tactica = "PORTERO"
		if is_node_ready() and valor:
			_configurar_hitboxes_anatomicas_portero()
@export var es_controlado: bool = false:
	set(valor):
		es_controlado = valor
		if is_node_ready():
			_actualizar_indicador_control_visual()

@export_group("Atributos de Campo Estilo FC Mobile (40-99)")
@export_range(40, 99, 1) var ovr: int = 80
@export_range(40.0, 99.0, 1.0) var ritmo: float = 80.0
@export_range(40.0, 99.0, 1.0) var tiro: float = 78.0
@export_range(40.0, 99.0, 1.0) var pase: float = 82.0
@export_range(40.0, 99.0, 1.0) var regate: float = 84.0
@export_range(40.0, 99.0, 1.0) var defensa: float = 76.0
@export_range(40.0, 99.0, 1.0) var fisico: float = 80.0

@export_group("Sub-atributos de Jugador de Campo (40-99)")
## Ritmo: aceleración en corto y velocidad máxima
@export_range(40.0, 99.0, 1.0) var aceleracion: float = 80.0
@export_range(40.0, 99.0, 1.0) var velocidad: float = 80.0:
	set(v):
		velocidad = v
		vel_movimiento = v
## Tiro: finalización, potencia de impacto, efecto Magnus y balón parado
@export_range(40.0, 99.0, 1.0) var finalizacion: float = 78.0:
	set(v):
		finalizacion = v
		precision_tiro = v
@export_range(40.0, 99.0, 1.0) var potencia_tiro: float = 80.0
@export_range(40.0, 99.0, 1.0) var efecto: float = 75.0
@export_range(40.0, 99.0, 1.0) var balon_parado: float = 75.0
## Pase: pase raso tenso, filtrado al hueco y visión periférica
@export_range(40.0, 99.0, 1.0) var pase_raso: float = 82.0
@export_range(40.0, 99.0, 1.0) var pase_hueco: float = 80.0
@export_range(40.0, 99.0, 1.0) var vision: float = 80.0:
	set(v):
		vision = v
		vision_pase = v
## Regate: control de balón en recepción, drible y equilibrio en giros
@export_range(40.0, 99.0, 1.0) var control_balon: float = 84.0
@export_range(40.0, 99.0, 1.0) var drible: float = 82.0
@export_range(40.0, 99.0, 1.0) var equilibrio: float = 80.0
## Defensa: actitud defensiva y entrada limpia / barrida
@export_range(40.0, 99.0, 1.0) var actitud_defensiva: float = 76.0
@export_range(40.0, 99.0, 1.0) var entrada: float = 76.0:
	set(v):
		entrada = v
		defensa_recuperacion = v
## Físico: contacto cuerpo a cuerpo y resistencia al cansancio
@export_range(40.0, 99.0, 1.0) var contacto_fisico: float = 80.0
@export_range(40.0, 99.0, 1.0) var resistencia: float = 80.0
@export_range(0.0, 100.0, 1.0) var estamina_actual: float = 100.0

func establecer_estamina(valor: float) -> void:
	estamina_actual = clampf(valor, 0.0, 100.0)


func obtener_factor_fatiga() -> float:
	return clampf((100.0 - estamina_actual) / 100.0, 0.0, 1.0)

@export_group("Rasgos Especiales (Traits)")
@export var rasgos: Array[String] = []

@export_group("Atributos de Arquero de Futsal (40-99)")
## Precisión para ubicarse en la bisectriz del ángulo de tiro y distancia de achique (1.2 a 3.0m).
@export_range(40.0, 99.0, 1.0) var gk_posicionamiento: float = 84.0
## Tiempo de reacción ante remates a quemarropa y recuperación de Segunda Atajada.
@export_range(40.0, 99.0, 1.0) var gk_reflejos: float = 85.0
## Amplitud y velocidad de piernas en La Cruz y Despliegue en L (Spagat).
@export_range(40.0, 99.0, 1.0) var gk_alcance_achique: float = 86.0
## Probabilidad de embolsar tiros o desviar rebotes fuertes hacia bandas/córner.
@export_range(40.0, 99.0, 1.0) var gk_bloqueo_control: float = 82.0
## Velocidad de salida y despeje en abanico con los pies a ras de suelo.
@export_range(40.0, 99.0, 1.0) var gk_juego_pies: float = 80.0
## Alcance y precisión en saques con la mano al pívot o al espacio libre.
@export_range(40.0, 99.0, 1.0) var gk_saque: float = 80.0

# Aliases de compatibilidad interna y legacy
@export_range(40.0, 99.0, 1.0) var vel_movimiento: float = 80.0
@export_range(40.0, 99.0, 1.0) var precision_tiro: float = 78.0
@export_range(40.0, 99.0, 1.0) var vision_pase: float = 82.0
@export_range(40.0, 99.0, 1.0) var defensa_recuperacion: float = 76.0
@export_range(40.0, 99.0, 1.0) var gk_estirada: float = 85.0:
	set(v):
		gk_estirada = v
		gk_alcance_achique = v
@export_range(40.0, 99.0, 1.0) var gk_manejo: float = 82.0:
	set(v):
		gk_manejo = v
		gk_bloqueo_control = v

@export_group("Física Base")
@export var velocidad_giro: float = 16.0
@export var gravedad: float = 18.0
@export var multiplicador_sprint: float = 1.22

@export_group("Contención y Separación")
@export var radio_contencion: float = 1.6
@export var radio_frenado: float = 3.0
@export var radio_separacion: float = 1.45
@export var radio_dispersion_companeros: float = 2.75
@export var fuerza_separacion: float = 6.8

@export_group("Posesión y Robo")
@export var t_proteccion_recepcion: float = 1.0
@export var t_proteccion_giro: float = 0.5
@export var umbral_giro_cos: float = 0.34
@export var t_cooldown_robo_fallido: float = 1.5
@export var t_cooldown_barrida_fallida: float = 1.2
@export var t_bloqueo_recaptura: float = 0.6

@export_group("Disciplina y Sanciones (FIFA Law 12)")
var tarjetas_amarillas: int = 0
var esta_expulsado: bool = false
var _cooldown_falta_contacto: float = 0.0

@export_group("Pipeline Mid-Poly y Texture Atlas (Batching)")
## Texture Atlas de Albedo compartido por equipo (2048x2048 o 1024x1024).
@export var textura_atlas_albedo: Texture2D = null
## Normal Map del Texture Atlas para proyectar pliegues de tela, costuras y relieve muscular.
@export var textura_atlas_normal: Texture2D = null
## Mapa empaquetado ORM (Occlusion, Roughness, Metallic) opcional del Texture Atlas.
@export var textura_atlas_orm: Texture2D = null
## Variante de tono de piel y cabello en el Cuadrante 1 del Atlas (-1 = automático según dorsal).
@export_range(-1, 3, 1) var variante_aspecto_facial: int = -1
## Si está activo, recalcula normales suaves (Smooth Shading) y tangentes en mallas ArrayMesh importadas.
@export var forzar_smooth_shading: bool = true

const SHADER_JUGADOR_MIDPOLY: Shader = preload("res://shaders/jugador_midpoly.gdshader")
## Pool estático de materiales compartidos por lote de equipo (`LOCAL_CAMPO`, `LOCAL_PORTERO`, `VISITANTE_CAMPO`, `VISITANTE_PORTERO`)
## para garantizar que los jugadores del mismo equipo compartan 1 sola instancia de Material (1 Draw Call Batch).
static var _pool_materiales_atlas: Dictionary = {}
static var _textura_glb_albedo_cache: Texture2D = null
static var _textura_glb_normal_cache: Texture2D = null
static var _mat_anillo_trote: StandardMaterial3D = null
static var _mat_anillo_sprint: StandardMaterial3D = null
static var _mat_anillo_opcion: StandardMaterial3D = null
static var _mat_anillo_apretar: StandardMaterial3D = null

# Referencias a nodos hijos y rig articulado Mid-Poly (Jugador_Futsal.glb)
@onready var collision_shape_jugador: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
@onready var visual: Node3D = $Visual
@onready var modelo_jugador: Node3D = get_node_or_null("Visual/ModeloJugador") as Node3D
@onready var esqueleto_humanoide: Skeleton3D = get_node_or_null("Visual/Skeleton3D") as Skeleton3D
@onready var malla_unificada_midpoly: MeshInstance3D = get_node_or_null("Visual/Skeleton3D/MallaUnificadaMidPoly") as MeshInstance3D
@onready var sombra_contacto_piso: MeshInstance3D = get_node_or_null("Visual/SombraContactoPiso") as MeshInstance3D
@onready var torso_mesh: MeshInstance3D = get_node_or_null("Visual/Torso") as MeshInstance3D
@onready var escudo_pecho: MeshInstance3D = get_node_or_null("Visual/Torso/EscudoPecho") as MeshInstance3D
@onready var label_dorsal: Label3D = (
	get_node_or_null("Visual/LabelDorsal")
	if get_node_or_null("Visual/LabelDorsal") != null
	else get_node_or_null("Visual/Torso/LabelDorsal")
) as Label3D
@onready var label_nombre: Label3D = get_node_or_null("Visual/LabelNombre") as Label3D
@onready var cuello_mesh: MeshInstance3D = get_node_or_null("Visual/Cuello") as MeshInstance3D
@onready var cabeza_mesh: MeshInstance3D = get_node_or_null("Visual/Cabeza") as MeshInstance3D
@onready var pelo_mesh: MeshInstance3D = get_node_or_null("Visual/Pelo") as MeshInstance3D
@onready var pantalones_mesh: MeshInstance3D = get_node_or_null("Visual/Pantalones") as MeshInstance3D
@onready var pivote_brazo_izq: Node3D = get_node_or_null("Visual/PivoteBrazoIzq") as Node3D
@onready var pivote_brazo_der: Node3D = get_node_or_null("Visual/PivoteBrazoDer") as Node3D
@onready var manga_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivoteBrazoIzq/MangaIzq") as MeshInstance3D
@onready var manga_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivoteBrazoDer/MangaDer") as MeshInstance3D
@onready var brazo_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivoteBrazoIzq/BrazoIzq") as MeshInstance3D
@onready var brazo_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivoteBrazoDer/BrazoDer") as MeshInstance3D
@onready var mano_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivoteBrazoIzq/ManoIzq") as MeshInstance3D
@onready var mano_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivoteBrazoDer/ManoDer") as MeshInstance3D
@onready var pivote_pierna_izq: Node3D = get_node_or_null("Visual/PivotePiernaIzq") as Node3D
@onready var pivote_pierna_der: Node3D = get_node_or_null("Visual/PivotePiernaDer") as Node3D
@onready var muslo_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaIzq/MusloIzq") as MeshInstance3D
@onready var muslo_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaDer/MusloDer") as MeshInstance3D
@onready var pierna_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaIzq/PiernaIzq") as MeshInstance3D
@onready var pierna_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaDer/PiernaDer") as MeshInstance3D
@onready var media_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaIzq/MediaIzq") as MeshInstance3D
@onready var media_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaDer/MediaDer") as MeshInstance3D
@onready var botin_izq_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaIzq/BotinIzq") as MeshInstance3D
@onready var botin_der_mesh: MeshInstance3D = get_node_or_null("Visual/PivotePiernaDer/BotinDer") as MeshInstance3D
@onready var indicador_control: MeshInstance3D = get_node_or_null("Visual/IndicadorControl") as MeshInstance3D
@onready var flecha_guia_pase: Node3D = get_node_or_null("FlechaGuiaPase") as Node3D
@onready var cuerpo_flecha_mesh: MeshInstance3D = get_node_or_null("FlechaGuiaPase/CuerpoFlecha") as MeshInstance3D
@onready var punta_flecha_mesh: MeshInstance3D = get_node_or_null("FlechaGuiaPase/PuntaFlecha") as MeshInstance3D
@onready var control_balon_area: Area3D = $ControlBalonArea
@onready var punto_conduccion: Marker3D = $PuntoConduccion
var _mat_flecha_guia: StandardMaterial3D = null

# Hitboxes anatómicas de contacto para el arquero (Manos, Antebrazos, Pecho, Piernas, Cabeza)
var area_manos: Area3D = null
var area_antebrazos: Area3D = null
var area_pecho: Area3D = null
var area_piernas: Area3D = null
var area_cabeza: Area3D = null

# Nodos de malla y huesos descubiertos dinámicamente dentro de `Visual/ModeloJugador` (Jugador_Futsal.glb)
var malla_cuerpo_glb: MeshInstance3D = null
var malla_camiseta_glb: MeshInstance3D = null
var malla_short_glb: MeshInstance3D = null
var malla_medias_glb: MeshInstance3D = null
var malla_botines_glb: MeshInstance3D = null
var malla_pelo_glb: MeshInstance3D = null
var malla_pestanas_glb: MeshInstance3D = null

# Índices y transformaciones de reposo del rig humanoide Mixamo (mixamorig5_*)
var _idx_hips: int = -1
var _idx_spine: int = -1
var _idx_spine1: int = -1
var _idx_spine2: int = -1
var _idx_neck: int = -1
var _idx_head: int = -1
var _idx_left_shoulder: int = -1
var _idx_right_shoulder: int = -1
var _idx_left_arm: int = -1
var _idx_right_arm: int = -1
var _idx_left_forearm: int = -1
var _idx_right_forearm: int = -1
var _idx_left_hand: int = -1
var _idx_right_hand: int = -1
var _idx_left_upleg: int = -1
var _idx_right_upleg: int = -1
var _idx_left_leg: int = -1
var _idx_right_leg: int = -1
var _idx_left_foot: int = -1
var _idx_right_foot: int = -1

var _rest_hips_pos: Vector3 = Vector3.ZERO
var _rest_hips: Quaternion = Quaternion.IDENTITY
var _rest_spine: Quaternion = Quaternion.IDENTITY
var _rest_spine1: Quaternion = Quaternion.IDENTITY
var _rest_spine2: Quaternion = Quaternion.IDENTITY
var _rest_neck: Quaternion = Quaternion.IDENTITY
var _rest_head: Quaternion = Quaternion.IDENTITY
var _rest_left_shoulder: Quaternion = Quaternion.IDENTITY
var _rest_right_shoulder: Quaternion = Quaternion.IDENTITY
var _rest_left_arm: Quaternion = Quaternion.IDENTITY
var _rest_right_arm: Quaternion = Quaternion.IDENTITY
var _rest_left_forearm: Quaternion = Quaternion.IDENTITY
var _rest_right_forearm: Quaternion = Quaternion.IDENTITY
var _rest_left_hand: Quaternion = Quaternion.IDENTITY
var _rest_right_hand: Quaternion = Quaternion.IDENTITY
var _rest_left_upleg: Quaternion = Quaternion.IDENTITY
var _rest_right_upleg: Quaternion = Quaternion.IDENTITY
var _rest_left_leg: Quaternion = Quaternion.IDENTITY
var _rest_right_leg: Quaternion = Quaternion.IDENTITY
var _rest_left_foot: Quaternion = Quaternion.IDENTITY
var _rest_right_foot: Quaternion = Quaternion.IDENTITY

# Sistema de Poses Esqueléticas Procedurales del Arquero de Futsal
enum PoseArquero {
	GUARDIA_BAJA,
	LA_CRUZ,
	DESPLIEGUE_L,
	DESPEJE_PIE,
	BLOQUEO_PECHO,
	ESTIRADA_ALTA,
	MANOS_SEGURAS,
	CAIDA_LATERAL,
	INCORPORACION_SUELO
}

var pose_arquero_actual: int = PoseArquero.GUARDIA_BAJA
var _t_pose_arquero: float = 0.0
var _lado_pose_arquero: float = 1.0 # 1.0 izquierda, -1.0 derecha
var _reaccion_tiro_retardo: float = 0.0
var _t_bloqueo_recuperacion_suelo: float = 0.0
var _doble_atajada_activa: bool = false
var _tiempo_dive_activo: float = 0.0
var _velocidad_dive_actual: float = 0.0
var _lado_dive: float = 0.0
var _target_z_dive: float = 0.0
var en_duelo_penal_arquero: bool = false

# Ángulos interpolados para animación esqueletal humanoide
var _ang_pierna_izq_x: float = 0.0
var _ang_pierna_der_x: float = 0.0
var _ang_pierna_izq_z: float = 0.0
var _ang_pierna_der_z: float = 0.0
var _ang_rodilla_izq_x: float = 0.0
var _ang_rodilla_der_x: float = 0.0
var _ang_brazo_izq_x: float = 0.0
var _ang_brazo_der_x: float = 0.0
var _ang_brazo_izq_z: float = 0.0
var _ang_brazo_der_z: float = 0.0
var _ang_codo_izq_z: float = 0.35
var _ang_codo_der_z: float = -0.35

# Estado de máquina de estados y dinámica
var _estado: EstadoJugador = EstadoJugador.LIBRE
var _congelado: bool = false
var _en_entrada: bool = false
var _destino_entrada: Vector3 = Vector3.ZERO
var _en_posicion_saque: bool = false
var _pos_anclaje_saque: Vector3 = Vector3.ZERO
var tiene_posesion: bool = false
var tiene_balon_en_manos: bool = false
var _balon_referencia: Balon3D = null
var _direccion_deseada: Vector3 = Vector3.ZERO
var _tiempo_inmunidad_robo: float = 0.0
var _posicion_tactica_inicial: Vector3 = Vector3.ZERO
var _estado_ia: EstadoIA = EstadoIA.REPOSO

# Variables de animación procedural de extremidades y estados reglamentarios del arquero de futsal
var _fase_carrera: float = 0.0
var _t_anim_patada: float = 0.0
var _t_anim_atajada: float = 0.0
var _en_achique_cruz_k: bool = false
var _tipo_atajada_actual: EstadoJugador = EstadoJugador.ATAJADA_BAJA
var _lado_atajada: float = 0.0 # -1.0: Izquierda, 1.0: Derecha, 0.0: Frontal
var _t_anim_saque_mano: float = 0.0
var en_pose_barrera: bool = false
var _en_carrera_tiro_libre: bool = false
var inclinacion_golpeo_tl: float = 0.0
var _t_salto_barrera: float = -1.0
var _retraso_salto_barrera: float = 0.08
var _duracion_salto_barrera: float = 0.48
var _altura_max_salto_barrera: float = 0.42

# Objetivo predictivo de recepción de pase al hueco y mecánica "Pasa y Corre" (Give-and-Go)
var _t_carrera_hueco: float = 0.0
var _objetivo_carrera_hueco: Vector3 = Vector3.ZERO
var es_opcion_de_pase: bool = false
var _t_desmarque_ofensivo: float = 0.0
var _objetivo_desmarque_ofensivo: Vector3 = Vector3.ZERO

# Rutina de recepción activa y anticipación de pases
var _esperando_recepcion_pase: bool = false
var _tiempo_espera_recepcion: float = 0.0
var _es_recepcion_hueco: bool = false
var _punto_recepcion_hueco: Vector3 = Vector3.ZERO
var vector_control_orientado: Vector3 = Vector3.ZERO

# Rutina de sprint al espacio libre en reanudaciones y tiro libre
var _corriendo_al_espacio: bool = false
var _objetivo_carrera_espacio: Vector3 = Vector3.ZERO
var _t_carrera_espacio: float = 0.0
var _duracion_carrera_espacio: float = 2.5

# Variables de giro, bloqueo y aturdimiento
var _dir_previa: Vector3 = Vector3.ZERO
var _t_bloqueo_recaptura: float = 0.0
var _t_aturdimiento: float = 0.0

# Estado de barrida y defensa
var _en_barrida: bool = false
var _tiempo_barrida: float = 0.0
var _barrida_toco_balon: bool = false
var _barrida_cometio_falta: bool = false
var _cooldown_intento_robo: float = 0.0
var _cooldown_decision_ia: float = 0.0
var _tiempo_paradon_reciente: float = 0.0
var _orden_presion_equipo: bool = false

# Entrada móvil / teclado
var direccion_virtual: Vector2 = Vector2.ZERO
var sprint_activo: bool = false
var _sprint_tactil_mantenido: bool = false
var _presion_sprint_defensivo: bool = false

# Buffer de acción al primer toque (pre-carga mientras viaja el pase estilo eFootball)
var _buffer_accion_primer_toque: String = ""
var _buffer_potencia_primer_toque: float = 0.0
var _buffer_subtipo_primer_toque: int = 0
var _t_expiracion_buffer_toque: float = 0.0

# Mecánicas tácticas estilo eFootball (Bloque 3)
var _apretar_defensivo_activo: bool = false
var _t_impulso_toque_certero: float = 0.0
var _t_bloqueo_sprint_toque_certero: float = 0.0
var _t_parada_rapida: float = 0.0
var _t_windup_accion: float = 0.0
var _duracion_windup_accion: float = 0.24
var _windup_tipo_accion: String = ""
var _windup_potencia: float = 0.5
var _windup_subtipo: int = 0
var _windup_es_impresionante: bool = false
var _dir_windup_inicial: Vector3 = Vector3.ZERO
var _t_entrada_pie_visual: float = 0.0
var _t_cooldown_entrada_pie: float = 0.0

# Mecánicas de Futsal Vivo: Pase y Corre (Pared / Quiebre diagonal), Regates de Quiebre y Pisadas de Suela
var _es_desmarque_quiebre_curvo: bool = false
var _duracion_desmarque_total: float = 2.65
var _signo_curva_desmarque: float = 1.0
var _t_pose_pisada_suela: float = 0.0
var _t_pose_croqueta: float = 0.0
var _lado_croqueta: float = 1.0
var _t_cooldown_regate_quiebre: float = 0.0
var _t_destello_quiebre_anillo: float = 0.0


func _ready() -> void:
	if name.begins_with("Vis_"):
		equipo = Equipo.VISITANTE
	elif name.begins_with("Local_"):
		equipo = Equipo.LOCAL
	
	_posicion_tactica_inicial = global_position
	
	_actualizar_indicador_control_visual()
	
	_inicializar_flecha_guia_pase()
	_inicializar_nodos_modelo_glb()
	_configurar_geometria_y_sombras_midpoly()
	_cargar_ficha_futsal_3d()
	_asignar_grupos()
	_conectar_sensores_balon()
	_actualizar_colores_uniforme()
	
	if name.findn("portero") != -1 or dorsal == 1 or posicion_tactica == "PORTERO":
		posicion_tactica = "PORTERO"
		es_arquero = true
	
	if es_arquero:
		_configurar_hitboxes_anatomicas_portero()
	else:
		_configurar_hitboxes_barrera()
	
	call_deferred("_configurar_excepcion_colision_balon")


func _inicializar_flecha_guia_pase() -> void:
	if flecha_guia_pase == null:
		return
	_mat_flecha_guia = StandardMaterial3D.new()
	_mat_flecha_guia.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_flecha_guia.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_flecha_guia.albedo_color = Color(0.86, 0.89, 0.90, 0.72)
	if cuerpo_flecha_mesh:
		cuerpo_flecha_mesh.material_override = _mat_flecha_guia
		cuerpo_flecha_mesh.visible = false
	if punta_flecha_mesh:
		punta_flecha_mesh.material_override = _mat_flecha_guia
	flecha_guia_pase.visible = es_controlado


func _asegurar_materiales_anillo() -> void:
	if _mat_anillo_trote == null:
		_mat_anillo_trote = StandardMaterial3D.new()
		_mat_anillo_trote.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_anillo_trote.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_anillo_trote.albedo_color = Color(0.86, 0.89, 0.90, 0.68)
	if _mat_anillo_sprint == null:
		_mat_anillo_sprint = StandardMaterial3D.new()
		_mat_anillo_sprint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_anillo_sprint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_anillo_sprint.albedo_color = Color(0.90, 0.93, 0.95, 0.80)
	if _mat_anillo_opcion == null:
		_mat_anillo_opcion = StandardMaterial3D.new()
		_mat_anillo_opcion.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_anillo_opcion.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_anillo_opcion.albedo_color = Color(0.86, 0.89, 0.90, 0.34)
	if _mat_anillo_apretar == null:
		_mat_anillo_apretar = StandardMaterial3D.new()
		_mat_anillo_apretar.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_anillo_apretar.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_anillo_apretar.albedo_color = Color(0.66, 0.34, 1.0, 0.94)


## Actualiza color y escala del anillo bajo los pies del jugador controlado estilo eFootball
func _actualizar_indicador_control_visual() -> void:
	if indicador_control == null:
		return
	_asegurar_materiales_anillo()
	var debe_verse: bool = es_controlado and not _en_entrada and not esta_expulsado
	indicador_control.visible = debe_verse
	if not debe_verse:
		return
	if (_t_windup_accion > 0.0 and _windup_es_impresionante) or (_apretar_defensivo_activo and not tiene_posesion):
		indicador_control.material_override = _mat_anillo_apretar
		indicador_control.scale = Vector3(1.10, 1.0, 1.10)
	elif _t_destello_quiebre_anillo > 0.0 or _t_impulso_toque_certero > 0.18:
		indicador_control.material_override = _mat_anillo_sprint
		indicador_control.scale = Vector3(1.16, 1.0, 1.16)
	else:
		indicador_control.material_override = _mat_anillo_sprint if sprint_activo else _mat_anillo_trote
		indicador_control.scale = Vector3(1.06, 1.0, 1.06) if sprint_activo else Vector3.ONE


## Descubre e inicializa las mallas (`Ch38_*`), texturas embebidas y huesos del modelo importado `Jugador_Futsal.glb`
func _inicializar_nodos_modelo_glb() -> void:
	if modelo_jugador == null and visual != null:
		modelo_jugador = visual.get_node_or_null("ModeloJugador") as Node3D
	if modelo_jugador == null:
		return

	# Detener AnimationPlayer estático (T-Pose de 2 cuadros) si existe para permitir control procedural del Skeleton3D
	var anim_player: AnimationPlayer = modelo_jugador.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_player != null:
		anim_player.stop()

	if esqueleto_humanoide == null:
		esqueleto_humanoide = modelo_jugador.find_child("Skeleton3D", true, false) as Skeleton3D

	# Localizar las mallas del futbolista humanoide dentro de Jugador_Futsal.glb
	malla_cuerpo_glb = modelo_jugador.find_child("Ch38_Body", true, false) as MeshInstance3D
	malla_camiseta_glb = modelo_jugador.find_child("Ch38_Shirt", true, false) as MeshInstance3D
	malla_short_glb = modelo_jugador.find_child("Ch38_Shorts", true, false) as MeshInstance3D
	malla_medias_glb = modelo_jugador.find_child("Ch38_Socks", true, false) as MeshInstance3D
	malla_botines_glb = modelo_jugador.find_child("Ch38_Shoes", true, false) as MeshInstance3D
	malla_pelo_glb = modelo_jugador.find_child("Ch38_Hair", true, false) as MeshInstance3D
	malla_pestanas_glb = modelo_jugador.find_child("Ch38_Eyelashes", true, false) as MeshInstance3D

	# Mantener compatibilidad con referencias que consulten `torso_mesh`, `cabeza_mesh` o `pantalones_mesh`
	if torso_mesh == null and malla_camiseta_glb != null:
		torso_mesh = malla_camiseta_glb
	if cabeza_mesh == null and malla_cuerpo_glb != null:
		cabeza_mesh = malla_cuerpo_glb
	if pantalones_mesh == null and malla_short_glb != null:
		pantalones_mesh = malla_short_glb
	if pelo_mesh == null and malla_pelo_glb != null:
		pelo_mesh = malla_pelo_glb

	# Extraer y cachear las texturas Diffuse y Normal embebidas en el .glb antes de aplicar material_override
	if _textura_glb_albedo_cache == null and malla_cuerpo_glb != null and malla_cuerpo_glb.mesh != null:
		if malla_cuerpo_glb.mesh.get_surface_count() > 0:
			var mat_orig: Material = malla_cuerpo_glb.get_active_material(0)
			if mat_orig == null:
				mat_orig = malla_cuerpo_glb.mesh.surface_get_material(0)
			if mat_orig is BaseMaterial3D:
				var std_mat: BaseMaterial3D = mat_orig as BaseMaterial3D
				if std_mat.albedo_texture != null:
					_textura_glb_albedo_cache = std_mat.albedo_texture
				if std_mat.normal_texture != null:
					_textura_glb_normal_cache = std_mat.normal_texture

	# Cachear índices y poses de reposo de los huesos principales del rig Mixamo (`mixamorig5_*`)
	if esqueleto_humanoide != null:
		_idx_hips = _buscar_hueso_humanoide(["mixamorig5_Hips", "mixamorig5:Hips", "mixamorig:Hips", "Hips"])
		_idx_spine = _buscar_hueso_humanoide(["mixamorig5_Spine", "mixamorig5:Spine", "mixamorig:Spine", "Spine"])
		_idx_spine1 = _buscar_hueso_humanoide(["mixamorig5_Spine1", "mixamorig5:Spine1", "mixamorig:Spine1", "Spine1"])
		_idx_spine2 = _buscar_hueso_humanoide(["mixamorig5_Spine2", "mixamorig5:Spine2", "mixamorig:Spine2", "Spine2"])
		_idx_neck = _buscar_hueso_humanoide(["mixamorig5_Neck", "mixamorig5:Neck", "mixamorig:Neck", "Neck"])
		_idx_head = _buscar_hueso_humanoide(["mixamorig5_Head", "mixamorig5:Head", "mixamorig:Head", "Head"])
		_idx_left_shoulder = _buscar_hueso_humanoide(["mixamorig5_LeftShoulder", "mixamorig5:LeftShoulder", "LeftShoulder"])
		_idx_right_shoulder = _buscar_hueso_humanoide(["mixamorig5_RightShoulder", "mixamorig5:RightShoulder", "RightShoulder"])
		_idx_left_arm = _buscar_hueso_humanoide(["mixamorig5_LeftArm", "mixamorig5:LeftArm", "LeftArm"])
		_idx_right_arm = _buscar_hueso_humanoide(["mixamorig5_RightArm", "mixamorig5:RightArm", "RightArm"])
		_idx_left_forearm = _buscar_hueso_humanoide(["mixamorig5_LeftForeArm", "mixamorig5:LeftForeArm", "LeftForeArm"])
		_idx_right_forearm = _buscar_hueso_humanoide(["mixamorig5_RightForeArm", "mixamorig5:RightForeArm", "RightForeArm"])
		_idx_left_hand = _buscar_hueso_humanoide(["mixamorig5_LeftHand", "mixamorig5:LeftHand", "LeftHand"])
		_idx_right_hand = _buscar_hueso_humanoide(["mixamorig5_RightHand", "mixamorig5:RightHand", "RightHand"])
		_idx_left_upleg = _buscar_hueso_humanoide(["mixamorig5_LeftUpLeg", "mixamorig5:LeftUpLeg", "LeftUpLeg"])
		_idx_right_upleg = _buscar_hueso_humanoide(["mixamorig5_RightUpLeg", "mixamorig5:RightUpLeg", "RightUpLeg"])
		_idx_left_leg = _buscar_hueso_humanoide(["mixamorig5_LeftLeg", "mixamorig5:LeftLeg", "LeftLeg"])
		_idx_right_leg = _buscar_hueso_humanoide(["mixamorig5_RightLeg", "mixamorig5:RightLeg", "RightLeg"])
		_idx_left_foot = _buscar_hueso_humanoide(["mixamorig5_LeftFoot", "mixamorig5:LeftFoot", "LeftFoot"])
		_idx_right_foot = _buscar_hueso_humanoide(["mixamorig5_RightFoot", "mixamorig5:RightFoot", "RightFoot"])

		if _idx_hips >= 0:
			_rest_hips_pos = esqueleto_humanoide.get_bone_rest(_idx_hips).origin
			_rest_hips = esqueleto_humanoide.get_bone_rest(_idx_hips).basis.get_rotation_quaternion()
		if _idx_spine >= 0:
			_rest_spine = esqueleto_humanoide.get_bone_rest(_idx_spine).basis.get_rotation_quaternion()
		if _idx_spine1 >= 0:
			_rest_spine1 = esqueleto_humanoide.get_bone_rest(_idx_spine1).basis.get_rotation_quaternion()
		if _idx_spine2 >= 0:
			_rest_spine2 = esqueleto_humanoide.get_bone_rest(_idx_spine2).basis.get_rotation_quaternion()
		if _idx_neck >= 0:
			_rest_neck = esqueleto_humanoide.get_bone_rest(_idx_neck).basis.get_rotation_quaternion()
		if _idx_head >= 0:
			_rest_head = esqueleto_humanoide.get_bone_rest(_idx_head).basis.get_rotation_quaternion()
		if _idx_left_shoulder >= 0:
			_rest_left_shoulder = esqueleto_humanoide.get_bone_rest(_idx_left_shoulder).basis.get_rotation_quaternion()
		if _idx_right_shoulder >= 0:
			_rest_right_shoulder = esqueleto_humanoide.get_bone_rest(_idx_right_shoulder).basis.get_rotation_quaternion()
		if _idx_left_arm >= 0:
			_rest_left_arm = esqueleto_humanoide.get_bone_rest(_idx_left_arm).basis.get_rotation_quaternion()
		if _idx_right_arm >= 0:
			_rest_right_arm = esqueleto_humanoide.get_bone_rest(_idx_right_arm).basis.get_rotation_quaternion()
		if _idx_left_forearm >= 0:
			_rest_left_forearm = esqueleto_humanoide.get_bone_rest(_idx_left_forearm).basis.get_rotation_quaternion()
		if _idx_right_forearm >= 0:
			_rest_right_forearm = esqueleto_humanoide.get_bone_rest(_idx_right_forearm).basis.get_rotation_quaternion()
		if _idx_left_hand >= 0:
			_rest_left_hand = esqueleto_humanoide.get_bone_rest(_idx_left_hand).basis.get_rotation_quaternion()
		if _idx_right_hand >= 0:
			_rest_right_hand = esqueleto_humanoide.get_bone_rest(_idx_right_hand).basis.get_rotation_quaternion()
		if _idx_left_upleg >= 0:
			_rest_left_upleg = esqueleto_humanoide.get_bone_rest(_idx_left_upleg).basis.get_rotation_quaternion()
		if _idx_right_upleg >= 0:
			_rest_right_upleg = esqueleto_humanoide.get_bone_rest(_idx_right_upleg).basis.get_rotation_quaternion()
		if _idx_left_leg >= 0:
			_rest_left_leg = esqueleto_humanoide.get_bone_rest(_idx_left_leg).basis.get_rotation_quaternion()
		if _idx_right_leg >= 0:
			_rest_right_leg = esqueleto_humanoide.get_bone_rest(_idx_right_leg).basis.get_rotation_quaternion()
		if _idx_left_foot >= 0:
			_rest_left_foot = esqueleto_humanoide.get_bone_rest(_idx_left_foot).basis.get_rotation_quaternion()
		if _idx_right_foot >= 0:
			_rest_right_foot = esqueleto_humanoide.get_bone_rest(_idx_right_foot).basis.get_rotation_quaternion()

		# Relajar articulaciones inicialmente desde la T-Pose
		if posicion_tactica == "PORTERO" or es_arquero:
			_configurar_hitboxes_anatomicas_portero()
			_actualizar_pose_esqueleto_arquero(0.016)
		else:
			_aplicar_pose_esqueleto_actual()


func _buscar_hueso_humanoide(candidatos: Array[String]) -> int:
	if esqueleto_humanoide == null:
		return -1
	for nombre_hueso: String in candidatos:
		var idx: int = esqueleto_humanoide.find_bone(nombre_hueso)
		if idx >= 0:
			return idx
	return -1


func _aplicar_rotacion_hueso(idx: int, rest_q: Quaternion, rot_x: float, rot_y: float, rot_z: float) -> void:
	if esqueleto_humanoide == null or idx < 0:
		return
	var delta_q: Quaternion = Quaternion.from_euler(Vector3(rot_x, rot_y, rot_z))
	esqueleto_humanoide.set_bone_pose_rotation(idx, rest_q * delta_q)


func _aplicar_rotacion_hueso_slerp(idx: int, rest_q: Quaternion, rot_offset_euler: Vector3, factor: float) -> void:
	if esqueleto_humanoide == null or idx < 0:
		return
	var delta_q: Quaternion = Quaternion.from_euler(rot_offset_euler)
	var target_q: Quaternion = (rest_q * delta_q).normalized()
	var curr_q: Quaternion = esqueleto_humanoide.get_bone_pose_rotation(idx)
	if curr_q.is_equal_approx(Quaternion(0.0, 0.0, 0.0, 0.0)):
		curr_q = rest_q
	var new_q: Quaternion = curr_q.slerp(target_q, clampf(factor, 0.0, 1.0)).normalized()
	esqueleto_humanoide.set_bone_pose_rotation(idx, new_q)


func _aplicar_posicion_hips_lerp(offset_pos: Vector3, factor: float) -> void:
	if esqueleto_humanoide == null or _idx_hips < 0:
		return
	var target_pos: Vector3 = _rest_hips_pos + offset_pos
	var curr_pos: Vector3 = esqueleto_humanoide.get_bone_pose_position(_idx_hips)
	if curr_pos.is_equal_approx(Vector3.ZERO):
		curr_pos = _rest_hips_pos
	esqueleto_humanoide.set_bone_pose_position(_idx_hips, curr_pos.lerp(target_pos, clampf(factor, 0.0, 1.0)))


## Determina si el arquero está en suelo, estirada o achique activo y debe bloquear su rotación corporal
func _arquero_en_compromiso_suelo() -> bool:
	return (
		_t_anim_atajada > 0.0
		or _t_bloqueo_recuperacion_suelo > 0.0
		or _tiempo_dive_activo > 0.0
		or _en_achique_cruz_k
		or pose_arquero_actual in [PoseArquero.LA_CRUZ, PoseArquero.DESPLIEGUE_L, PoseArquero.CAIDA_LATERAL, PoseArquero.INCORPORACION_SUELO]
	)


## Actualiza procedimentalmente las 7 poses esqueléticas de futsal (`mixamorig5:*`)
## con interpolación esférica suave (slerp/lerp) eliminando cualquier T-Pose en el arquero.
func _actualizar_pose_esqueleto_arquero(delta: float) -> void:
	if esqueleto_humanoide == null:
		return
	
	if tiene_balon_en_manos or _estado == EstadoJugador.ESTADO_PORTERO_MANOS:
		pose_arquero_actual = PoseArquero.MANOS_SEGURAS
	elif _t_anim_atajada <= 0.20 and _t_bloqueo_recuperacion_suelo > 0.0 and (pose_arquero_actual in [PoseArquero.CAIDA_LATERAL, PoseArquero.DESPLIEGUE_L, PoseArquero.LA_CRUZ, PoseArquero.ESTIRADA_ALTA, PoseArquero.INCORPORACION_SUELO]):
		pose_arquero_actual = PoseArquero.INCORPORACION_SUELO
	elif _t_anim_atajada <= 0.0 and _t_bloqueo_recuperacion_suelo <= 0.0 and not _en_achique_cruz_k:
		pose_arquero_actual = PoseArquero.GUARDIA_BAJA
	elif _en_achique_cruz_k:
		pose_arquero_actual = PoseArquero.LA_CRUZ
	
	# Transición rápida hacia atajadas explosivas (60.0 rad/s) y progresiva hacia guardia baja / incorporación (24.0 rad/s)
	var vel_transicion: float = 24.0 if pose_arquero_actual in [PoseArquero.GUARDIA_BAJA, PoseArquero.INCORPORACION_SUELO] else 60.0
	var f: float = clampf(vel_transicion * delta, 0.0, 1.0)
	
	match pose_arquero_actual:
		PoseArquero.GUARDIA_BAJA:
			var se_desplaza_lateral: bool = absf(velocity.z) > 0.25
			if se_desplaza_lateral:
				var onda_shuffle: float = sin(_fase_carrera * 1.6)
				var hips_y: float = -0.16 + absf(onda_shuffle) * 0.045
				var abduccion_l_z: float = 0.22 + 0.14 * onda_shuffle
				var abduccion_r_z: float = -0.22 + 0.14 * onda_shuffle
				var flex_rodillas: float = -0.38 - absf(onda_shuffle) * 0.10
				
				_aplicar_posicion_hips_lerp(Vector3(0.0, hips_y, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3(0.0, 0.0, 0.04 * onda_shuffle), f)
				_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(12.0), 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3(deg_to_rad(8.0), 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(-10.0), 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.20, 0.0, abduccion_l_z), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.20, 0.0, abduccion_r_z), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(flex_rodillas, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(flex_rodillas, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.18, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.18, 0.0, 0.0), f)
				
				# Palmas abiertas al frente en guardia activa
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.85, -0.15, 0.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.85, 0.15, -0.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.10, 0.0, 0.45), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.10, 0.0, -0.45), f)
			else:
				var bote_penal: float = absf(sin(_fase_carrera * 2.2)) * 0.055 if en_duelo_penal_arquero else 0.0
				_aplicar_posicion_hips_lerp(Vector3(0.0, -0.18 + bote_penal if en_duelo_penal_arquero else -0.16, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3.ZERO, f)
				_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(12.0), 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3(deg_to_rad(8.0), 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(-10.0), 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.20, 0.0, 0.22), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.20, 0.0, -0.22), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.38, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.38, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.18, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.18, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.85, -0.15, 0.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.85, 0.15, -0.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.10, 0.0, 0.45), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.10, 0.0, -0.45), f)
		
		PoseArquero.LA_CRUZ:
			var factor_k: float = clampf((gk_alcance_achique / 99.0) * 1.25, 0.85, 1.30)
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.42, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3.ZERO, f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(-4.0), 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3.ZERO, f)
			_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(4.0), 0.0, 0.0), f)
			
			if _lado_pose_arquero >= 0.0:
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.18, 0.0, 1.15 * factor_k), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.08, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.25, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.95, 0.0, -0.18), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-1.25, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(-0.20, 0.0, 0.0), f)
			else:
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.18, 0.0, -1.15 * factor_k), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.08, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.25, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.95, 0.0, 0.18), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-1.25, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(-0.20, 0.0, 0.0), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.45, 0.0, 0.88), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.45, 0.0, -0.88), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.28), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.28), f)
		
		PoseArquero.DESPLIEGUE_L:
			var b_act_l: Balon3D = _obtener_balon_juego()
			var y_balon_l: float = clampf(b_act_l.global_position.y if (b_act_l and is_instance_valid(b_act_l)) else 0.25, 0.15, 1.35)
			var factor_alt_brazo_l: float = (y_balon_l - 0.15) / 1.20
			
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.50, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3(0.0, 0.0, 0.10 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(0.05, 0.0, 0.20 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3.ZERO, f)
			
			if _lado_pose_arquero >= 0.0:
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.35, 0.0, 1.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.05, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.15, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.85, 0.0, -0.30), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-1.30, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(-0.10, 0.0, 0.0), f)
				
				var rot_b_z: float = lerpf(0.60, 0.95, factor_alt_brazo_l)
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.80 - factor_alt_brazo_l * 0.35, 0.0, rot_b_z), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.30, 0.0, -0.70), f)
			else:
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.35, 0.0, -1.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.05, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.15, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.85, 0.0, 0.30), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-1.30, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(-0.10, 0.0, 0.0), f)
				
				var rot_b_z: float = lerpf(-0.60, -0.95, factor_alt_brazo_l)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.80 - factor_alt_brazo_l * 0.35, 0.0, rot_b_z), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.30, 0.0, 0.70), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.20), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.20), f)
		
		PoseArquero.DESPEJE_PIE:
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.18, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3.ZERO, f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(-0.05, 0.0, -0.10 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3.ZERO, f)
			
			if _lado_pose_arquero >= 0.0:
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.68, 0.0, 0.65), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.10, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.30, 0.40, 0.35), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.22, 0.0, -0.15), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.65, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.15, 0.0, 0.0), f)
			else:
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.68, 0.0, -0.65), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.10, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.30, -0.40, -0.35), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.22, 0.0, 0.15), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.65, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.15, 0.0, 0.0), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.55, 0.0, 0.75), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.55, 0.0, -0.75), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.35), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.35), f)
		
		PoseArquero.BLOQUEO_PECHO:
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.08, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3.ZERO, f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(10.0), 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3(deg_to_rad(8.0), 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(-5.0), 0.0, 0.0), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.22, 0.0, 0.08), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.22, 0.0, -0.08), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.45, 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.45, 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.15, 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.15, 0.0, 0.0), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.95, -0.12, 0.15), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.95, 0.12, -0.15), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.15, 0.0, 1.05), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.15, 0.0, -1.05), f)
		
		PoseArquero.ESTIRADA_ALTA:
			_aplicar_posicion_hips_lerp(Vector3(0.0, 0.14, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3(0.0, 0.0, 0.12 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(-0.10, 0.0, 0.25 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3.ZERO, f)
			
			if _lado_pose_arquero >= 0.0:
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(-0.25, 0.0, 1.45), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.08), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.50, 0.0, -0.60), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.25), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.15, 0.0, 0.25), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.15, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.55, 0.0, -0.20), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.80, 0.0, 0.0), f)
			else:
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(-0.25, 0.0, -1.45), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.08), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.50, 0.0, 0.60), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.25), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.15, 0.0, -0.25), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.15, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.55, 0.0, 0.20), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.80, 0.0, 0.0), f)
		
		PoseArquero.MANOS_SEGURAS:
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.05, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3.ZERO, f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(14.0), 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3(deg_to_rad(10.0), 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(12.0), 0.0, 0.0), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.15, 0.0, 0.12), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.15, 0.0, -0.12), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.25, 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.25, 0.0, 0.0), f)
			
			_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.85, -0.15, 0.15), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.85, 0.15, -0.15), f)
			_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.35, 0.0, 0.95), f)
			_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.35, 0.0, -0.95), f)
		
		PoseArquero.CAIDA_LATERAL:
			# Caída rasante al piso estilo Futsal: Hips desciende progresivamente a -0.50m
			var b_act_c: Balon3D = _obtener_balon_juego()
			var y_balon_c: float = clampf(b_act_c.global_position.y if (b_act_c and is_instance_valid(b_act_c)) else 0.30, 0.15, 1.35)
			var factor_alt_c: float = (y_balon_c - 0.15) / 1.20
			
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.50, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3(0.0, 0.0, deg_to_rad(25.0) * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(-5.0), 0.0, 0.96 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3(0.0, 0.0, 0.20 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(10.0), 0.0, -0.30 * _lado_pose_arquero), f)
			
			if _lado_pose_arquero >= 0.0:
				var rot_b_z: float = lerpf(1.45, 1.70, factor_alt_c)
				var rot_b_x: float = lerpf(0.10, -0.20, factor_alt_c)
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(rot_b_x, 0.0, rot_b_z), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.05), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.35, 0.0, -0.65), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.20), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.12, 0.0, 1.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.05, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.10, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.20, 0.0, 0.45), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.15, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.10, 0.0, 0.0), f)
			else:
				var rot_b_z: float = lerpf(-1.45, -1.70, factor_alt_c)
				var rot_b_x: float = lerpf(0.10, -0.20, factor_alt_c)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(rot_b_x, 0.0, rot_b_z), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.0, 0.0, -0.05), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.35, 0.0, 0.65), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.0, 0.0, 0.20), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.12, 0.0, -1.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.05, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.10, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.20, 0.0, -0.45), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.15, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.10, 0.0, 0.0), f)
		
		PoseArquero.INCORPORACION_SUELO:
			# Fase intermedia de recuperación e incorporación apoyando rodilla y mano
			_aplicar_posicion_hips_lerp(Vector3(0.0, -0.28, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3(deg_to_rad(8.0), 0.0, 0.08 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3(deg_to_rad(28.0), 0.0, 0.25 * _lado_pose_arquero), f)
			_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3(deg_to_rad(6.0), 0.0, 0.0), f)
			_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(-12.0), 0.0, 0.0), f)
			
			if _lado_pose_arquero >= 0.0:
				# Brazo izquierdo apoyado hacia el suelo empujando el cuerpo, brazo derecho equilibrando
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.38, 0.0, 0.28), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.20, 0.0, 0.25), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.65, 0.15, -0.32), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.15, 0.0, -0.40), f)
				
				# Una rodilla flexionada apoyada y la otra pierna plantada a 90° para empujar hacia arriba
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.65, 0.0, 0.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-1.35, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.20, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.85, 0.0, -0.20), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-1.57, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.45, 0.0, 0.0), f)
			else:
				# Brazo derecho apoyado hacia el suelo empujando el cuerpo, brazo izquierdo equilibrando
				_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(0.38, 0.0, -0.28), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.20, 0.0, -0.25), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(0.65, -0.15, 0.32), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.15, 0.0, 0.40), f)
				
				# Rodilla derecha apoyada y pierna izquierda plantada a 90°
				_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.65, 0.0, -0.35), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-1.35, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.20, 0.0, 0.0), f)
				
				_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.85, 0.0, 0.20), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-1.57, 0.0, 0.0), f)
				_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.45, 0.0, 0.0), f)
	
	# Mientras el arquero está en compromiso de suelo o estrella, la cabeza sigue visualmente el balón (±0.45 rad)
	if _arquero_en_compromiso_suelo() and _idx_head >= 0:
		var b_mira: Balon3D = _obtener_balon_juego()
		if b_mira != null and is_instance_valid(b_mira):
			var hacia_b: Vector3 = b_mira.global_position - global_position
			hacia_b.y = 0.0
			if hacia_b.length_squared() > 0.04:
				var ang_mundo_balon: float = atan2(-hacia_b.x, -hacia_b.z)
				var ang_relativo: float = wrapf(ang_mundo_balon - rotation.y, -PI, PI)
				var ang_cabeza_y: float = clampf(ang_relativo, -0.45, 0.45)
				_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3(deg_to_rad(6.0), ang_cabeza_y, 0.0), f)


## Actualiza procedimentalmente la postura compacta de defensor en barrera de tiro libre
## eliminando cualquier postura en T y pegando los brazos y manos protegiendo el cuerpo.
func _actualizar_pose_esqueleto_barrera(delta: float) -> void:
	if esqueleto_humanoide == null:
		return
	var f: float = clampf(14.0 * delta, 0.0, 1.0)
	_aplicar_posicion_hips_lerp(Vector3.ZERO, f)
	_aplicar_rotacion_hueso_slerp(_idx_hips, _rest_hips, Vector3.ZERO, f)
	_aplicar_rotacion_hueso_slerp(_idx_spine, _rest_spine, Vector3.ZERO, f)
	_aplicar_rotacion_hueso_slerp(_idx_spine1, _rest_spine1, Vector3.ZERO, f)
	_aplicar_rotacion_hueso_slerp(_idx_head, _rest_head, Vector3.ZERO, f)
	
	# Piernas juntas protegiendo el balón
	_aplicar_rotacion_hueso_slerp(_idx_left_upleg, _rest_left_upleg, Vector3(0.0, 0.0, -0.02), f)
	_aplicar_rotacion_hueso_slerp(_idx_right_upleg, _rest_right_upleg, Vector3(0.0, 0.0, 0.02), f)
	_aplicar_rotacion_hueso_slerp(_idx_left_leg, _rest_left_leg, Vector3(-0.04, 0.0, 0.0), f)
	_aplicar_rotacion_hueso_slerp(_idx_right_leg, _rest_right_leg, Vector3(-0.04, 0.0, 0.0), f)
	_aplicar_rotacion_hueso_slerp(_idx_left_foot, _rest_left_foot, Vector3(0.04, 0.0, 0.0), f)
	_aplicar_rotacion_hueso_slerp(_idx_right_foot, _rest_right_foot, Vector3(0.04, 0.0, 0.0), f)
	
	# Brazos pegados al cuerpo protegiendo zona inguinal / torso inferior (cero T-Pose)
	_aplicar_rotacion_hueso_slerp(_idx_left_arm, _rest_left_arm, Vector3(1.10, -0.15, 0.12), f)
	_aplicar_rotacion_hueso_slerp(_idx_right_arm, _rest_right_arm, Vector3(1.10, 0.15, -0.12), f)
	_aplicar_rotacion_hueso_slerp(_idx_left_forearm, _rest_left_forearm, Vector3(0.20, 0.0, 0.55), f)
	_aplicar_rotacion_hueso_slerp(_idx_right_forearm, _rest_right_forearm, Vector3(0.20, 0.0, -0.55), f)


## Aplica los ángulos articulados actuales al `Skeleton3D` humanoide (`mixamorig5:*`),
## bajando los brazos de la T-pose (+1.18 rad en X local) y articulando hombros, codos, muslos y rodillas.
func _aplicar_pose_esqueleto_actual() -> void:
	if esqueleto_humanoide == null:
		return
	# En el rig Mixamo de Jugador_Futsal.glb:
	# - LeftArm / RightArm: +X baja los brazos desde T-pose (0.0) hacia el costado del cuerpo (~1.18 rad).
	#   La abducción lateral (abrir brazos en Z) reduce esa bajada en X.
	#   El balanceo frontal/trasero ocurre en el eje Z local del brazo (+Z en LeftArm avanza, -Z en RightArm avanza).
	var bajada_izq_x: float = clampf(1.18 - clampf(_ang_brazo_izq_z, -0.4, 1.15) * 0.72, 0.15, 1.35)
	var bajada_der_x: float = clampf(1.18 - clampf(-_ang_brazo_der_z, -0.4, 1.15) * 0.72, 0.15, 1.35)
	var swing_izq_z: float = _ang_brazo_izq_x * 0.78
	var swing_der_z: float = -_ang_brazo_der_x * 0.78

	_aplicar_rotacion_hueso(_idx_left_arm, _rest_left_arm, bajada_izq_x, 0.0, swing_izq_z)
	_aplicar_rotacion_hueso(_idx_right_arm, _rest_right_arm, bajada_der_x, 0.0, swing_der_z)
	_aplicar_rotacion_hueso(_idx_left_forearm, _rest_left_forearm, 0.0, 0.0, _ang_codo_izq_z)
	_aplicar_rotacion_hueso(_idx_right_forearm, _rest_right_forearm, 0.0, 0.0, _ang_codo_der_z)

	# Muslos (LeftUpLeg / RightUpLeg): +X avanza el muslo, -X lo retrasa, Z abre lateralmente
	_aplicar_rotacion_hueso(_idx_left_upleg, _rest_left_upleg, _ang_pierna_izq_x, 0.0, _ang_pierna_izq_z)
	_aplicar_rotacion_hueso(_idx_right_upleg, _rest_right_upleg, _ang_pierna_der_x, 0.0, _ang_pierna_der_z)

	# Rodillas (LeftLeg / RightLeg): -X flexiona la rodilla hacia atrás
	_aplicar_rotacion_hueso(_idx_left_leg, _rest_left_leg, _ang_rodilla_izq_x, 0.0, 0.0)
	_aplicar_rotacion_hueso(_idx_right_leg, _rest_right_leg, _ang_rodilla_der_x, 0.0, 0.0)


## Fuerza la actualización de equipo, ficha de datos, grupos y materiales 3D del uniforme
func aplicar_uniforme_equipo(forzar_equipo: int = -1) -> void:
	if forzar_equipo == 0:
		equipo = Equipo.LOCAL
	elif forzar_equipo == 1:
		equipo = Equipo.VISITANTE
	_cargar_ficha_futsal_3d()
	_asignar_grupos()
	_actualizar_colores_uniforme()
	if posicion_tactica == "PORTERO":
		es_arquero = true
	if es_arquero:
		_configurar_hitboxes_anatomicas_portero()
	else:
		_configurar_hitboxes_barrera()


## Inicia la secuencia cinemática de entrada trotando desde la zona de banquillos hacia la posición inicial
func iniciar_entrada_cancha(pos_salida_banquillo: Vector3) -> void:
	_en_entrada = true
	_congelado = false
	_en_posicion_saque = false
	_destino_entrada = _posicion_tactica_inicial
	global_position = pos_salida_banquillo
	velocity = Vector3.ZERO
	_estado = EstadoJugador.ENTRADA


## Finaliza la secuencia de entrada dejando al jugador alineado en su posición táctica inicial
func finalizar_entrada_cancha() -> void:
	_en_entrada = false
	global_position = _posicion_tactica_inicial
	velocity = Vector3.ZERO
	_direccion_deseada = Vector3.ZERO
	var dir_frente: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	rotation.y = atan2(-dir_frente.x, -dir_frente.z)
	_actualizar_estado()


## Asigna un punto proyectado en el espacio libre para que el receptor corra al hueco
func asignar_objetivo_carrera_hueco(punto_destino: Vector3, duracion: float = 1.2) -> void:
	_objetivo_carrera_hueco = punto_destino
	_t_carrera_hueco = duracion


## Activa de inmediato la rutina de sprint (move_and_slide) hacia una coordenada en el espacio libre
## para ganarle la espalda a la barrera defensiva en jugadas a balón parado
func correr_al_espacio(punto_suelo: Vector3, duracion: float = 2.5) -> void:
	fijar_en_saque(false)
	set_congelado(false)
	_corriendo_al_espacio = true
	_objetivo_carrera_espacio = Vector3(punto_suelo.x, 0.0, punto_suelo.z)
	_duracion_carrera_espacio = duracion
	_t_carrera_espacio = 0.0
	sprint_activo = true
	_sprint_tactil_mantenido = true
	es_opcion_de_pase = true
	if indicador_control:
		indicador_control.visible = true


## Detiene la rutina de sprint al espacio libre y estabiliza al jugador
func detener_carrera_espacio() -> void:
	_corriendo_al_espacio = false
	sprint_activo = false
	_sprint_tactil_mantenido = false
	velocity = Vector3.ZERO
	_direccion_deseada = Vector3.ZERO


## Orienta el cuerpo hacia el balón entrante y activa el área de recepción y control (Pase al Pie)
func orientar_y_preparar_recepcion(pos_balon: Vector3) -> void:
	var b: Balon3D = _obtener_balon_juego()
	iniciar_recepcion_pase_entrante(b, false)


## Prepara al compañero receptor para reconocer la trayectoria del balón,
## orientarse en tiempo real hacia él y desplazarse activamente a controlarlo
func iniciar_recepcion_pase_entrante(nodo_balon: Balon3D, es_hueco: bool = false, punto_hueco: Vector3 = Vector3.ZERO) -> void:
	detener_carrera_espacio()
	_en_posicion_saque = false
	set_congelado(false)
	_esperando_recepcion_pase = true
	_tiempo_espera_recepcion = 3.2
	_es_recepcion_hueco = es_hueco
	_punto_recepcion_hueco = punto_hueco
	if nodo_balon != null:
		_balon_referencia = nodo_balon
	es_opcion_de_pase = true
	if indicador_control:
		indicador_control.visible = true
	
	if es_hueco:
		correr_al_espacio(punto_hueco, 2.8)
	else:
		sprint_activo = false
		if nodo_balon != null:
			var dir_b: Vector3 = nodo_balon.global_position - global_position
			dir_b.y = 0.0
			if dir_b.length_squared() > 0.001:
				var dir_n: Vector3 = dir_b.normalized()
				look_at(global_position + dir_n * 5.0, Vector3.UP)
				rotation.x = 0.0
				rotation.z = 0.0


## Recepción Asistida Inteligente (Estilo eFootball / Receiver Lock):
## Bloquea que el joystick desvíe al jugador fuera de la línea de pase entrante.
## Calcula la intercepción perpendicular sobre la trayectoria del balón y orienta el cuerpo hacia él.
## Almacena el vector del joystick en `vector_control_orientado` para ejecutar el control orientado en el primer toque.
func _procesar_recepcion_asistida(delta: float, balon: Balon3D) -> void:
	if balon == null or not is_instance_valid(balon):
		_esperando_recepcion_pase = false
		return
	
	var vel_balon: Vector3 = balon.linear_velocity
	var rapidez_balon: float = vel_balon.length()
	
	# Si el balón se frenó casi por completo, liberar asistencia
	if rapidez_balon < 1.0:
		balon.receptor_destino = null
		_esperando_recepcion_pase = false
		return
	
	# Capturar intención de dirección del usuario en la cola de control orientado (sin sacarlo de la trayectoria)
	var input_usuario: Vector3 = _obtener_input_direccion_usuario()
	if input_usuario.length_squared() > 0.02:
		vector_control_orientado = input_usuario.normalized()
	
	var pos_balon: Vector3 = balon.global_position
	var vec_hacia_balon: Vector3 = pos_balon - global_position
	vec_hacia_balon.y = 0.0
	var dist_balon: float = vec_hacia_balon.length()
	
	# 1. Orientación continua en tiempo real hacia el balón entrante (Look-At horizontal)
	if dist_balon > 0.05:
		var dir_mira_balon: Vector3 = vec_hacia_balon.normalized()
		var ang_balon: float = atan2(-dir_mira_balon.x, -dir_mira_balon.z)
		rotation.y = lerp_angle(rotation.y, ang_balon, clampf(24.0 * delta, 0.0, 1.0))
		rotation.x = 0.0
		rotation.z = 0.0
	
	var en_el_aire: bool = (pos_balon.y > 1.15)
	if en_el_aire:
		# Balón por el aire (Pase Elevado / Sombrerito): esperar en la coordenada futura de caída parabólica
		var vy: float = vel_balon.y
		var delta_y: float = maxf(0.0, pos_balon.y - 0.15)
		var disc: float = maxf(0.0, vy * vy + 19.6 * delta_y)
		var t_aterrizaje: float = (vy + sqrt(disc)) / 9.8
		var pos_aterrizaje: Vector3 = Vector3(
			pos_balon.x + vel_balon.x * t_aterrizaje,
			0.15,
			pos_balon.z + vel_balon.z * t_aterrizaje
		)
		var vec_hacia_aterrizaje: Vector3 = pos_aterrizaje - global_position
		vec_hacia_aterrizaje.y = 0.0
		var dist_aterrizaje: float = vec_hacia_aterrizaje.length()
		if dist_aterrizaje > 0.35:
			_direccion_deseada = vec_hacia_aterrizaje.normalized()
			sprint_activo = dist_aterrizaje > 1.8
		else:
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
		return
	
	# 2. Trayectoria lineal del balón y cálculo de intercepción perpendicular
	var dir_balon: Vector3 = vel_balon
	dir_balon.y = 0.0
	if dir_balon.length_squared() < 0.01:
		dir_balon = -vec_hacia_balon
	if dir_balon.length_squared() < 0.001:
		dir_balon = -global_transform.basis.z
	dir_balon = dir_balon.normalized()
	
	var vec_desde_balon: Vector3 = global_position - pos_balon
	vec_desde_balon.y = 0.0
	var proy_dist: float = vec_desde_balon.dot(dir_balon)
	var punto_intercepcion: Vector3 = pos_balon + dir_balon * maxf(0.0, proy_dist)
	punto_intercepcion.y = global_position.y
	
	var vec_desfase: Vector3 = global_position - punto_intercepcion
	var dist_desfase: float = vec_desfase.length()
	
	# 3. Desplazamiento asistido eFootball
	if dist_desfase < 0.55:
		# Alineado con la trayectoria: dar paso corto de apoyo hacia el balón o frenar para amortiguar
		if dist_balon > 0.35:
			_direccion_deseada = vec_hacia_balon.normalized()
			sprint_activo = false
		else:
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
	elif dist_desfase <= 4.0:
		# Desfasado lateralmente: correr hacia la trayectoria para interceptar limpiamente
		var vec_hacia_intercepcion: Vector3 = punto_intercepcion - global_position
		vec_hacia_intercepcion.y = 0.0
		if vec_hacia_intercepcion.length_squared() > 0.01:
			_direccion_deseada = vec_hacia_intercepcion.normalized()
			sprint_activo = dist_desfase > 1.2 or dist_balon > 2.5
		else:
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
	else:
		# Fuera de rango de intercepción razonable (> 4m), cancelar asistencia
		balon.receptor_destino = null
		_esperando_recepcion_pase = false
	
	# 4. Captura física proactiva si el balón entra en el radio de recepción a ras de suelo (y <= 1.10m)
	if not en_el_aire and pos_balon.y <= 1.10 and dist_balon < 1.25 and puede_tomar_balon():
		tomar_posesion(balon)


## Procesa la anticipación activa de recepción: el receptor reconoce la trayectoria del balón,
## se orienta en tiempo real (Look-At) y se desplaza hacia el balón para controlar de primera
func _procesar_recepcion_pase(delta: float) -> void:
	_tiempo_espera_recepcion -= delta
	if _tiempo_espera_recepcion <= 0.0 or tiene_posesion:
		_esperando_recepcion_pase = false
		return
	
	var nodo_b: Balon3D = _obtener_balon_juego()
	if nodo_b == null or not is_instance_valid(nodo_b):
		_esperando_recepcion_pase = false
		return
	
	var pos_b: Vector3 = nodo_b.global_position
	var vel_b: Vector3 = nodo_b.linear_velocity
	var vec_hacia_b: Vector3 = pos_b - global_position
	vec_hacia_b.y = 0.0
	var dist_b: float = vec_hacia_b.length()
	var en_el_aire_b: bool = (pos_b.y > 1.15)
	
	# 1. Orientación continua e inmediata hacia el balón entrante (Look-At)
	if dist_b > 0.05:
		var dir_mira_b: Vector3 = vec_hacia_b.normalized()
		var ang_b: float = atan2(-dir_mira_b.x, -dir_mira_b.z)
		rotation.y = lerp_angle(rotation.y, ang_b, clampf(24.0 * delta, 0.0, 1.0))
		rotation.x = 0.0
		rotation.z = 0.0
	
	# 2. Guardar intención del usuario en cola de control orientado sin salir de la trayectoria
	var input_usr: Vector3 = _obtener_input_direccion_usuario()
	if input_usr.length_squared() > 0.02:
		vector_control_orientado = input_usr.normalized()
	
	if en_el_aire_b:
		# Desplazamiento hacia el punto de caída parabólica
		var vy_b: float = vel_b.y
		var delta_yb: float = maxf(0.0, pos_b.y - 0.15)
		var disc_b: float = maxf(0.0, vy_b * vy_b + 19.6 * delta_yb)
		var t_caida: float = (vy_b + sqrt(disc_b)) / 9.8
		var pos_caida: Vector3 = Vector3(
			pos_b.x + vel_b.x * t_caida,
			0.15,
			pos_b.z + vel_b.z * t_caida
		)
		var hacia_caida: Vector3 = pos_caida - global_position
		hacia_caida.y = 0.0
		if hacia_caida.length() > 0.35:
			_direccion_deseada = hacia_caida.normalized()
			sprint_activo = hacia_caida.length() > 1.8
		else:
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
		return
	
	# 3. Desplazamiento activo hacia el balón (intercepción / control en avance)
	if not _es_recepcion_hueco:
		if dist_b > 0.35:
			_direccion_deseada = vec_hacia_b.normalized()
			sprint_activo = dist_b > 2.2
		else:
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
	else:
		var hacia_punto: Vector3 = _punto_recepcion_hueco - global_position
		hacia_punto.y = 0.0
		if hacia_punto.length() > 0.35:
			_direccion_deseada = hacia_punto.normalized()
			sprint_activo = true
		else:
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
	
	# 4. Control automático al alcanzar radio de recepción a ras de suelo (y <= 1.10m)
	if not en_el_aire_b and pos_b.y <= 1.10 and dist_b < 1.25 and puede_tomar_balon():
		tomar_posesion(nodo_b)
		_esperando_recepcion_pase = false


## Procesa la cinemática de carrera a máxima velocidad hacia la coordenada de desmarque al hueco
func _procesar_carrera_al_espacio(delta: float) -> void:
	_t_carrera_espacio += delta
	var nodo_b: Balon3D = _obtener_balon_juego()
	if nodo_b != null and is_instance_valid(nodo_b):
		if nodo_b.esta_fuera_de_juego or (nodo_b.esta_siendo_conducido() and nodo_b.portador_actual != self and nodo_b.ultimo_toque_equipo != int(equipo)):
			_corriendo_al_espacio = false
			_direccion_deseada = Vector3.ZERO
			sprint_activo = false
			_sprint_tactil_mantenido = false
			return
		var dist_b: float = global_position.distance_to(nodo_b.global_position)
		if not nodo_b.esta_siendo_conducido() and ((nodo_b.global_position.y <= 1.12 and dist_b < 1.30) or _puede_rematar_aereo_primer_toque(nodo_b)):
			if puede_tomar_balon():
				tomar_posesion(nodo_b)
				if tiene_posesion or _t_bloqueo_recaptura > 0.0:
					_corriendo_al_espacio = false
					return

	var diff: Vector3 = _objetivo_carrera_espacio - global_position
	diff.y = 0.0
	var dist: float = diff.length()

	if nodo_b != null and is_instance_valid(nodo_b) and nodo_b._en_pase_hueco and not nodo_b.esta_siendo_conducido() and nodo_b.ultimo_toque_equipo == int(equipo) and nodo_b.global_position.y < 0.65:
		var vel_b_xz: Vector3 = Vector3(nodo_b.linear_velocity.x, 0.0, nodo_b.linear_velocity.z)
		var rapidez_b: float = vel_b_xz.length()
		if rapidez_b < 6.8 or dist < 1.65:
			var dist_b_vivo: float = global_position.distance_to(nodo_b.global_position)
			var t_alc: float = clampf(dist_b_vivo / maxf(5.5, obtener_velocidad_sprint_max() + rapidez_b * 0.35), 0.08, 0.42)
			var pos_intercepcion: Vector3 = nodo_b.global_position + vel_b_xz * t_alc
			pos_intercepcion.x = clampf(pos_intercepcion.x, -19.2, 19.2)
			pos_intercepcion.z = clampf(pos_intercepcion.z, -9.5, 9.5)
			pos_intercepcion.y = 0.0
			_objetivo_carrera_espacio = _objetivo_carrera_espacio.lerp(pos_intercepcion, clampf(10.0 * delta, 0.0, 1.0))
			diff = _objetivo_carrera_espacio - global_position
			diff.y = 0.0
			dist = diff.length()

	if dist > 0.35 and _t_carrera_espacio < _duracion_carrera_espacio:
		var dir_carrera: Vector3 = diff / dist
		if es_controlado:
			var dir_usr_esp: Vector3 = _obtener_input_direccion_usuario()
			if dir_usr_esp.length_squared() > 0.04 and dir_usr_esp.dot(dir_carrera) > 0.35:
				dir_carrera = (dir_carrera * 0.82 + dir_usr_esp.normalized() * 0.18).normalized()
			if nodo_b != null and is_instance_valid(nodo_b) and global_position.distance_to(nodo_b.global_position) < 2.2 and dir_usr_esp.length_squared() > 0.16:
				vector_control_orientado = dir_usr_esp.normalized()
		_direccion_deseada = dir_carrera
		sprint_activo = true
		_sprint_tactil_mantenido = true
		
		var angulo_obj: float = atan2(-dir_carrera.x, -dir_carrera.z)
		rotation.y = lerp_angle(rotation.y, angulo_obj, clampf(velocidad_giro * delta * 1.4, 0.0, 1.0))
		rotation.x = 0.0
		rotation.z = 0.0
	else:
		_corriendo_al_espacio = false
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false
		_sprint_tactil_mantenido = false
		llegada_espacio_libre.emit(global_position)


## Normaliza una estadística técnica en escala 40-99 a un factor continuo normalizado [0.0, 1.0]
func factor_stat(valor: float) -> float:
	return clampf((valor - 40.0) / 59.0, 0.0, 1.0)


## Retorna true si el jugador posee el rasgo especial (Trait) indicado en su ficha
func tiene_rasgo(nombre_rasgo: String) -> bool:
	return rasgos.has(nombre_rasgo)


## Carga la identidad, dorsal y estadísticas individuales desde la base de datos Futsal_3D
func _cargar_ficha_futsal_3d() -> void:
	var es_loc: bool = (equipo == Equipo.LOCAL)
	var info_eq: Dictionary = Futsal_3D.obtener_info_equipo(es_loc)
	if not info_eq.is_empty():
		siglas_equipo = str(info_eq.get("siglas", "RFC" if es_loc else "ASF"))
	
	var ficha: Dictionary = Futsal_3D.obtener_ficha_jugador(es_loc, posicion_tactica)
	if not ficha.is_empty():
		nombre_jugador = str(ficha.get("nombre", posicion_tactica))
		dorsal = int(ficha.get("dorsal", dorsal))
		
		# Cargar rasgos especiales (traits)
		var r_list: Array = ficha.get("rasgos", []) as Array
		rasgos.clear()
		for r: Variant in r_list:
			rasgos.append(str(r))
		
		if posicion_tactica == "PORTERO":
			ovr = int(ficha.get("ovr", 84))
			ritmo = float(ficha.get("ritmo", 65.0))
			gk_posicionamiento = float(ficha.get("gk_posicionamiento", 84.0))
			gk_reflejos = float(ficha.get("gk_reflejos", 85.0))
			gk_alcance_achique = float(ficha.get("gk_alcance_achique", ficha.get("gk_estirada", 85.0)))
			gk_bloqueo_control = float(ficha.get("gk_bloqueo_control", ficha.get("gk_manejo", 82.0)))
			gk_juego_pies = float(ficha.get("gk_juego_pies", ficha.get("gk_saque", 80.0)))
			gk_saque = float(ficha.get("gk_saque", 80.0))
			gk_estirada = gk_alcance_achique
			gk_manejo = gk_bloqueo_control
			vision_pase = gk_juego_pies
			control_balon = gk_bloqueo_control
			defensa_recuperacion = gk_reflejos
		else:
			ovr = int(ficha.get("ovr", 82))
			ritmo = float(ficha.get("ritmo", ritmo))
			tiro = float(ficha.get("tiro", tiro))
			pase = float(ficha.get("pase", pase))
			regate = float(ficha.get("regate", regate))
			defensa = float(ficha.get("defensa", defensa))
			fisico = float(ficha.get("fisico", fisico))
			
			var subs: Dictionary = ficha.get("sub_atributos", {}) as Dictionary
			aceleracion = float(subs.get("aceleracion", ritmo))
			velocidad = float(subs.get("velocidad", ritmo))
			finalizacion = float(subs.get("finalizacion", tiro))
			potencia_tiro = float(subs.get("potencia_tiro", tiro))
			efecto = float(subs.get("efecto", tiro))
			balon_parado = float(subs.get("balon_parado", tiro))
			pase_raso = float(subs.get("pase_raso", pase))
			pase_hueco = float(subs.get("pase_hueco", pase))
			vision = float(subs.get("vision", pase))
			control_balon = float(subs.get("control_balon", regate))
			drible = float(subs.get("drible", regate))
			equilibrio = float(subs.get("equilibrio", regate))
			actitud_defensiva = float(subs.get("actitud_defensiva", defensa))
			entrada = float(subs.get("entrada", defensa))
			contacto_fisico = float(subs.get("contacto_fisico", fisico))
			resistencia = float(subs.get("resistencia", fisico))
	
	ovr = get_media_ovr()
	if label_dorsal:
		label_dorsal.text = str(dorsal)
	if label_nombre:
		label_nombre.text = "%s (%d)" % [nombre_jugador, ovr]


## Ancla o libera al jugador en el punto de saque reglamentario (sin poder desplazarse hasta patear)
func fijar_en_saque(activo: bool, pos_anclaje: Vector3 = Vector3.ZERO) -> void:
	_en_posicion_saque = activo
	if activo:
		var pos_suelo: Vector3 = Vector3(pos_anclaje.x, 0.0, pos_anclaje.z)
		_pos_anclaje_saque = pos_suelo
		global_position = pos_suelo
		rotation.x = 0.0
		rotation.z = 0.0
		velocity = Vector3.ZERO
	else:
		en_pose_barrera = false
		_en_carrera_tiro_libre = false
		_t_salto_barrera = -1.0
		inclinacion_golpeo_tl = 0.0
		if area_torso_piernas_cabeza != null:
			area_torso_piernas_cabeza.position.y = 0.0


## Activa o desactiva la postura compacta de defensor en barrera de tiro libre
## y conmuta las hitboxes segmentadas de Torso/Piernas/Cabeza vs Brazos/Manos
func establecer_pose_barrera(activo: bool) -> void:
	en_pose_barrera = activo
	if not activo:
		_t_salto_barrera = -1.0
		if area_torso_piernas_cabeza != null:
			area_torso_piernas_cabeza.position.y = 0.0
	_configurar_hitboxes_barrera()

	if area_torso_piernas_cabeza:
		area_torso_piernas_cabeza.monitoring = activo
		area_torso_piernas_cabeza.monitorable = activo
		area_torso_piernas_cabeza.collision_mask = 1 if activo else 0

	if area_brazos_manos:
		var hab_manos: bool = activo and sancionar_manos_barrera
		area_brazos_manos.monitoring = hab_manos
		area_brazos_manos.monitorable = hab_manos
		area_brazos_manos.collision_mask = 1 if hab_manos else 0

	var balon: Balon3D = _obtener_balon_juego()
	if balon and is_instance_valid(balon):
		# Mantenemos la excepción de colisión con el CharacterBody3D para que sean las hitboxes anatómicas
		# dedicadas ("Torso_Legs_Head" vs "Arms_Hands") las que procesen el impacto
		add_collision_exception_with(balon)
		balon.add_collision_exception_with(self)


## Inicia un salto vertical reactivo de los defensores en la barrera tras el impacto del tiro libre
func iniciar_salto_barrera(retraso: float = 0.08, altura_max: float = 0.42) -> void:
	if not en_pose_barrera:
		return
	_retraso_salto_barrera = maxf(0.0, retraso)
	_altura_max_salto_barrera = clampf(altura_max, 0.15, 0.65)
	_t_salto_barrera = 0.0


## Ajusta la visibilidad y escala discreta de la etiqueta de nombre en vista OTS vs Broadcast
func configurar_visibilidad_etiqueta_ots(en_ots: bool, mostrar_discreta: bool = false) -> void:
	if label_nombre == null:
		return
	if en_ots:
		label_nombre.visible = mostrar_discreta
		label_nombre.pixel_size = 0.0021
	else:
		label_nombre.visible = true
		label_nombre.pixel_size = 0.0042


func _configurar_excepcion_colision_balon() -> void:
	var balon: Balon3D = _obtener_balon_juego()
	if balon and is_instance_valid(balon):
		add_collision_exception_with(balon)
		balon.add_collision_exception_with(self)


func _asignar_grupos() -> void:
	add_to_group("jugadores_futsal")
	if equipo == Equipo.LOCAL:
		if is_in_group("equipo_visitante"):
			remove_from_group("equipo_visitante")
		add_to_group("equipo_local")
	else:
		if is_in_group("equipo_local"):
			remove_from_group("equipo_local")
		add_to_group("equipo_visitante")
	
	if es_controlado:
		add_to_group("jugador_activo")


## Retorna true si el jugador está en condiciones físicas de controlar el balón
func puede_tomar_balon() -> bool:
	var balon: Balon3D = _obtener_balon_juego()
	var es_mi_saque: bool = false
	if balon != null and is_instance_valid(balon):
		if balon.sacador_autorizado == self or _en_posicion_saque:
			es_mi_saque = true
	elif _en_posicion_saque:
		es_mi_saque = true

	if _t_bloqueo_recaptura > 0.0 or _t_aturdimiento > 0.0 or _en_entrada or en_pose_barrera:
		return false
	if _congelado and not es_mi_saque:
		return false

	var gestor: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor != null and not es_mi_saque:
		if "estado" in gestor and int(gestor.estado) != 2 and not ("modo_entrenamiento" in gestor and gestor.modo_entrenamiento):
			return false
		if ("esperando_pitazo_arbitro" in gestor and gestor.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor and gestor._en_cinematica_falta):
			return false

	if balon == null or not is_instance_valid(balon):
		return false
	if balon.esta_fuera_de_juego and not es_mi_saque:
		return false
	if balon.sacador_autorizado != null and balon.sacador_autorizado != self:
		return false
	# Prohibición estricta de captura aérea: si el balón está por encima de 1.15m
	# solo el portero con manos dentro de su área propia puede tomarlo.
	if balon.global_position.y > 1.15:
		if posicion_tactica != "PORTERO" or not _esta_en_area_propia(balon.global_position):
			return false
	if balon.has_method("puede_ser_capturado_por") and not balon.puede_ser_capturado_por(self):
		return false
	if balon.has_method("puede_ser_capturado") and not balon.puede_ser_capturado() and not es_mi_saque:
		return false
	return true


## Desbloquea inmediatamente la recaptura del balón cuando otro jugador (compañero o rival) toca la pelota
func desbloquear_recaptura() -> void:
	_t_bloqueo_recaptura = 0.0
	if control_balon_area:
		control_balon_area.set_deferred("monitoring", true)


## Fija el estado de congelamiento del jugador y fuerza el estado PAUSA
func set_congelado(v: bool) -> void:
	_congelado = v
	if v:
		_estado = EstadoJugador.PAUSA
		velocity = Vector3.ZERO
	else:
		_actualizar_estado()


## Retorna true si el portador es vulnerable a intentos de robo
func puede_ser_robado() -> bool:
	return _tiempo_inmunidad_robo <= 0.0 and not tiene_balon_en_manos and not _en_posicion_saque and not _en_entrada


## Deriva el estado dinámico del jugador según entrada, posesión, estados dedicados del arquero, barrida, desmarque y defensa
func _actualizar_estado() -> void:
	var balon: Balon3D = _obtener_balon_juego()
	
	# Garantía de sincronización: si Balon3D no nos tiene como portador_actual, limpiar tiene_posesion
	if tiene_posesion:
		if balon == null or not is_instance_valid(balon) or not balon.esta_siendo_conducido() or balon.portador_actual != self:
			tiene_posesion = false
			tiene_balon_en_manos = false
	elif balon != null and is_instance_valid(balon) and balon.esta_siendo_conducido() and balon.portador_actual == self:
		tiene_posesion = true
		_balon_referencia = balon
	
	# Si el jugador recibe el balón o el rival recupera la posesión, concluir estado de Pasa y Corre o recepción
	if tiene_posesion:
		if _t_desmarque_ofensivo > 0.0:
			_t_desmarque_ofensivo = 0.0
		if _esperando_recepcion_pase:
			_esperando_recepcion_pase = false
	
	_actualizar_indicador_control_visual()
	
	# El arquero NUNCA debe quedar controlado por el usuario si no tiene el balón
	if posicion_tactica == "PORTERO" and es_controlado and not tiene_posesion:
		cambiar_a_mas_cercano_al_balon(false)
	
	if _en_entrada:
		_limpiar_buffer_primer_toque()
		_limpiar_windup_accion()
		_apretar_defensivo_activo = false
		_estado = EstadoJugador.ENTRADA
		return
	
	if _congelado:
		_limpiar_buffer_primer_toque()
		_limpiar_windup_accion()
		_apretar_defensivo_activo = false
		_estado = EstadoJugador.PAUSA
		return
	
	# Estados dedicados exclusivos del arquero de futsal
	if posicion_tactica == "PORTERO":
		_apretar_defensivo_activo = false
		if tiene_balon_en_manos:
			_estado = EstadoJugador.ESTADO_PORTERO_MANOS
			return
		if _t_anim_atajada > 0.0:
			_estado = _tipo_atajada_actual
			return
		if _t_anim_saque_mano > 0.0:
			_estado = EstadoJugador.SAQUE_MANO
			return
		if _en_achique_cruz_k:
			_estado = EstadoJugador.ACHIQUE_CRUZ_K
			return
		_estado = EstadoJugador.IDLE_ARQUERO
		return
	
	if _en_barrida:
		_limpiar_windup_accion()
		_apretar_defensivo_activo = false
		_estado = EstadoJugador.BARRIDA
		return
	
	if _t_aturdimiento > 0.0:
		_limpiar_windup_accion()
		_apretar_defensivo_activo = false
		_estado = EstadoJugador.RECUPERACION
		return
	
	if tiene_posesion:
		_apretar_defensivo_activo = false
		_estado = EstadoJugador.CONDUCIENDO
		return
	
	if _t_desmarque_ofensivo > 0.0:
		_estado = EstadoJugador.DESMARQUE_OFENSIVO
		return
	
	var rival_portador: Jugador3D = null
	if balon and is_instance_valid(balon) and balon.esta_siendo_conducido():
		var p: Jugador3D = balon.portador_actual as Jugador3D
		if p and p.equipo != equipo:
			rival_portador = p
	
	if rival_portador != null:
		_limpiar_buffer_primer_toque()
		var d_rival: float = global_position.distance_to(rival_portador.global_position)
		if (_apretar_defensivo_activo and es_controlado) or d_rival <= radio_contencion:
			_estado = EstadoJugador.CONTENIENDO
		elif d_rival <= radio_frenado:
			_estado = EstadoJugador.PRESIONANDO
		else:
			_estado = EstadoJugador.LIBRE
	elif _apretar_defensivo_activo and es_controlado:
		_estado = EstadoJugador.CONTENIENDO
	else:
		_estado = EstadoJugador.LIBRE


func _physics_process(delta: float) -> void:
	if esta_expulsado:
		return
	
	if _t_anim_patada > 0.0:
		_t_anim_patada -= delta
	if _t_anim_atajada > 0.0:
		_t_anim_atajada -= delta
	if _t_bloqueo_recuperacion_suelo > 0.0:
		_t_bloqueo_recuperacion_suelo -= delta
	if _t_anim_saque_mano > 0.0:
		_t_anim_saque_mano -= delta
	if _t_carrera_hueco > 0.0:
		_t_carrera_hueco -= delta
	if _t_desmarque_ofensivo > 0.0:
		_t_desmarque_ofensivo -= delta
		if _t_desmarque_ofensivo <= 0.0:
			es_opcion_de_pase = false
	if _cooldown_falta_contacto > 0.0:
		_cooldown_falta_contacto -= delta
	if _t_expiracion_buffer_toque > 0.0:
		_t_expiracion_buffer_toque -= delta
		if _t_expiracion_buffer_toque <= 0.0 or not es_controlado:
			_limpiar_buffer_primer_toque()
	elif _buffer_accion_primer_toque != "":
		_limpiar_buffer_primer_toque()
	if _t_impulso_toque_certero > 0.0:
		_t_impulso_toque_certero = maxf(0.0, _t_impulso_toque_certero - delta)
	if _t_bloqueo_sprint_toque_certero > 0.0:
		_t_bloqueo_sprint_toque_certero = maxf(0.0, _t_bloqueo_sprint_toque_certero - delta)
	if _t_parada_rapida > 0.0:
		_t_parada_rapida = maxf(0.0, _t_parada_rapida - delta)
	if _t_entrada_pie_visual > 0.0:
		_t_entrada_pie_visual = maxf(0.0, _t_entrada_pie_visual - delta)
	if _t_cooldown_entrada_pie > 0.0:
		_t_cooldown_entrada_pie = maxf(0.0, _t_cooldown_entrada_pie - delta)
	if _t_pose_pisada_suela > 0.0:
		_t_pose_pisada_suela = maxf(0.0, _t_pose_pisada_suela - delta)
	if _t_pose_croqueta > 0.0:
		_t_pose_croqueta = maxf(0.0, _t_pose_croqueta - delta)
	if _t_cooldown_regate_quiebre > 0.0:
		_t_cooldown_regate_quiebre = maxf(0.0, _t_cooldown_regate_quiebre - delta)
	if _t_destello_quiebre_anillo > 0.0:
		_t_destello_quiebre_anillo = maxf(0.0, _t_destello_quiebre_anillo - delta)
		if _t_destello_quiebre_anillo <= 0.0:
			_actualizar_indicador_control_visual()
	
	_procesar_windup_accion(delta)
	_actualizar_estado()
	
	match _estado:
		EstadoJugador.PAUSA:
			velocity = Vector3.ZERO
			_animar_extremidades(delta)
			return
		EstadoJugador.ENTRADA:
			_procesar_movimiento_entrada(delta)
			move_and_slide()
			_animar_extremidades(delta)
			return
		_:
			pass
	
	if _tiempo_inmunidad_robo > 0.0:
		_tiempo_inmunidad_robo -= delta
	if _cooldown_intento_robo > 0.0:
		_cooldown_intento_robo -= delta
	if _cooldown_decision_ia > 0.0:
		_cooldown_decision_ia -= delta
	if _tiempo_paradon_reciente > 0.0:
		_tiempo_paradon_reciente -= delta
	if _t_bloqueo_recaptura > 0.0:
		_t_bloqueo_recaptura -= delta
		if _t_bloqueo_recaptura <= 0.0:
			if control_balon_area:
				control_balon_area.set_deferred("monitoring", true)
	if _t_aturdimiento > 0.0:
		_t_aturdimiento -= delta
	
	if GameManager != null and GameManager.partido_en_curso and GameManager.reloj_neto_activo and posicion_tactica != "PORTERO":
		var f_res_est: float = factor_stat(resistencia)
		var vel_horiz_est: float = Vector2(velocity.x, velocity.z).length()
		if sprint_activo and vel_horiz_est > 2.2:
			estamina_actual = maxf(8.0, estamina_actual - lerpf(1.75, 0.82, f_res_est) * delta)
		elif vel_horiz_est > 0.6:
			estamina_actual = maxf(8.0, estamina_actual - lerpf(0.48, 0.22, f_res_est) * delta)
		else:
			estamina_actual = minf(100.0, estamina_actual + 0.16 * delta)
	
	# Protección contra caídas al vacío y anclaje al nivel del suelo
	if global_position.y < 0.0:
		global_position.y = 0.0
		velocity.y = 0.0
	
	# Límite de seguridad permanente (Hard Clamp) para PORTERO en defensa del arco
	var gk_bloqueado_con_manos: bool = (posicion_tactica == "PORTERO" and (tiene_balon_en_manos or _estado == EstadoJugador.ESTADO_PORTERO_MANOS))
	if posicion_tactica == "PORTERO":
		global_position.z = clampf(global_position.z, -1.58, 1.58)
		if equipo == Equipo.LOCAL:
			global_position.x = clampf(global_position.x, -19.88, -14.85)
		else:
			global_position.x = clampf(global_position.x, 14.85, 19.88)
	else:
		if _en_posicion_saque:
			global_position.x = clampf(global_position.x, -21.3, 21.3)
			global_position.z = clampf(global_position.z, -11.9, 11.5)
		else:
			global_position.x = clampf(global_position.x, -20.2, 20.2)
			global_position.z = clampf(global_position.z, -11.2, 11.2)
	
	# Gravedad básica
	if not is_on_floor():
		velocity.y -= gravedad * delta
	else:
		velocity.y = 0.0
	
	match _estado:
		EstadoJugador.BARRIDA:
			_tiempo_barrida -= delta
			if not _barrida_toco_balon:
				if _chequear_impacto_barrida():
					_barrida_toco_balon = true
				elif not _barrida_cometio_falta and _chequear_falta_barrida():
					_barrida_cometio_falta = true
			if _tiempo_barrida <= 0.0:
				_en_barrida = false
				if not _barrida_toco_balon:
					_t_aturdimiento = t_cooldown_barrida_fallida
		_:
			var b_actual: Balon3D = _obtener_balon_juego()
			var es_mi_recepcion: bool = (
				b_actual != null
				and is_instance_valid(b_actual)
				and b_actual.receptor_destino == self
				and not tiene_posesion
			)

			# Prioridad 1: el pase al hueco manda al jugador al punto proyectado.
			# No permitir que la recepción asistida sobrescriba el sprint.
			if _corriendo_al_espacio:
				_procesar_carrera_al_espacio(delta)
			elif es_mi_recepcion:
				_procesar_recepcion_asistida(delta, b_actual)
			elif _esperando_recepcion_pase:
				_procesar_recepcion_pase(delta)
			elif es_controlado:
				_procesar_input_jugador()
			else:
				_procesar_ia_tactica(delta)

			_aplicar_movimiento(delta)
	
	if en_duelo_penal_arquero and not _arquero_en_compromiso_suelo():
		_fase_carrera += delta * 5.2
		_direccion_deseada = Vector3.ZERO
		velocity.x = 0.0
		velocity.z = 0.0
	
	if _en_posicion_saque:
		_pos_anclaje_saque.y = 0.0
		global_position = _pos_anclaje_saque
		rotation.x = 0.0
		rotation.z = 0.0
		velocity = Vector3.ZERO
	elif gk_bloqueado_con_manos:
		velocity = Vector3.ZERO
	else:
		move_and_slide()
		_chequear_contacto_fisico_falta()
		if posicion_tactica == "PORTERO":
			global_position.z = clampf(global_position.z, -1.58, 1.58)
			if equipo == Equipo.LOCAL:
				global_position.x = clampf(global_position.x, -19.88, -14.85)
			else:
				global_position.x = clampf(global_position.x, 14.85, 19.88)
	
	# Captura proactiva del balón libre
	_chequear_proximidad_balon()
	
	_gestionar_conduccion_y_robos(delta)
	_actualizar_flecha_guia_pase(delta)
	_animar_extremidades(delta)
	if es_arquero:
		_actualizar_hitboxes_portero()
		_evaluar_colisiones_esqueleto_arquero(delta)


## Actualiza el triángulo direccional bajo el borde exterior del anillo del jugador controlado:
## - Gira 360° libremente hacia la dirección del joystick sin engancharse rígidamente a compañeros.
func _actualizar_flecha_guia_pase(delta: float) -> void:
	if flecha_guia_pase == null:
		return
	
	if not es_controlado or _en_entrada or _congelado:
		flecha_guia_pase.visible = false
		return
	
	flecha_guia_pase.visible = true
	if cuerpo_flecha_mesh != null:
		cuerpo_flecha_mesh.visible = false
	
	var dir_frente: Vector3 = -global_transform.basis.z
	dir_frente.y = 0.0
	if dir_frente.length_squared() < 0.001:
		dir_frente = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	else:
		dir_frente = dir_frente.normalized()
	
	var dir_apuntado: Vector3 = _direccion_deseada if _direccion_deseada.length_squared() > 0.01 else dir_frente
	dir_apuntado.y = 0.0
	dir_apuntado = dir_apuntado.normalized() if dir_apuntado.length_squared() > 0.001 else dir_frente
	
	var angulo_joy: float = atan2(-dir_apuntado.x, -dir_apuntado.z)
	flecha_guia_pase.global_rotation = Vector3(
		0.0,
		lerp_angle(flecha_guia_pase.global_rotation.y, angulo_joy, clampf(24.0 * delta, 0.0, 1.0)),
		0.0
	)
	flecha_guia_pase.scale = Vector3.ONE
	if _mat_flecha_guia != null:
		var en_violeta: bool = (_t_windup_accion > 0.0 and _windup_es_impresionante) or (_apretar_defensivo_activo and not tiene_posesion)
		_mat_flecha_guia.albedo_color = Color(0.76, 0.50, 0.98, 0.86) if en_violeta else Color(0.86, 0.89, 0.90, 0.72)


## Desplaza al jugador trotando desde el banquillo hacia su posición inicial durante el estado ENTRADA
func _procesar_movimiento_entrada(delta: float) -> void:
	var hacia_destino: Vector3 = _destino_entrada - global_position
	hacia_destino.y = 0.0
	var dist: float = hacia_destino.length()
	if dist > 0.22:
		var dir: Vector3 = hacia_destino.normalized()
		_direccion_deseada = dir
		var vel_trote: float = 4.35
		velocity.x = dir.x * vel_trote
		velocity.z = dir.z * vel_trote
		var angulo_obj: float = atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, angulo_obj, clampf(14.0 * delta, 0.0, 1.0))
	else:
		finalizar_entrada_cancha()



func _conectar_sensores_balon() -> void:
	if control_balon_area:
		control_balon_area.body_entered.connect(_on_control_balon_area_body_entered)
		control_balon_area.body_exited.connect(_on_control_balon_area_body_exited)


func _on_control_balon_area_body_entered(body: Node3D) -> void:
	if body is Balon3D:
		var balon: Balon3D = body as Balon3D
		if balon.esta_fuera_de_juego or (balon.sacador_autorizado != null and balon.sacador_autorizado != self):
			return
		var gestor: Node = get_tree().get_first_node_in_group("gestor_partido")
		if gestor != null:
			if "estado" in gestor and int(gestor.estado) != 2 and not ("modo_entrenamiento" in gestor and gestor.modo_entrenamiento):
				return
			if ("esperando_pitazo_arbitro" in gestor and gestor.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor and gestor._en_cinematica_falta):
				return
		if balon.global_position.y > 1.15:
			if posicion_tactica != "PORTERO" or not _esta_en_area_propia(balon.global_position):
				return
		if _t_bloqueo_recaptura > 0.0 or not puede_tomar_balon():
			return
		if not balon.esta_siendo_conducido() and not balon.esta_fuera_de_juego:
			if posicion_tactica == "PORTERO":
				Portero.procesar_recepcion(self, balon)
			else:
				tomar_posesion(balon)
		elif balon.portador_actual != self:
			var portador: Jugador3D = balon.portador_actual as Jugador3D
			if portador and portador.equipo != equipo:
				_intentar_robo(portador, balon)


func _on_control_balon_area_body_exited(body: Node3D) -> void:
	if body == _balon_referencia and not tiene_posesion:
		_balon_referencia = null


func _esta_en_area_propia(pos: Vector3) -> bool:
	var linea_meta_x: float = -19.4 if equipo == Equipo.LOCAL else 19.4
	return abs(pos.x - linea_meta_x) < 5.5 and abs(pos.z) < 3.6


func _puede_rematar_aereo_primer_toque(balon: Balon3D) -> bool:
	if balon == null or not is_instance_valid(balon):
		return false
	if posicion_tactica == "PORTERO" or not tiene_buffer_primer_toque():
		return false
	if _buffer_accion_primer_toque != "TIRO":
		return false
	if balon.esta_siendo_conducido() or balon.global_position.y > 1.82:
		return false
	var dist_xz: float = Vector2(global_position.x - balon.global_position.x, global_position.z - balon.global_position.z).length()
	return dist_xz < 1.38


## Recoge el balón si está libre en las cercanías
func _chequear_proximidad_balon() -> void:
	if tiene_posesion or _en_barrida or _t_bloqueo_recaptura > 0.0:
		return
	if not puede_tomar_balon():
		return
	
	var balon: Balon3D = _obtener_balon_juego()
	if balon == null or not is_instance_valid(balon):
		return
	if balon.esta_fuera_de_juego:
		return
	var remate_aereo_libre: bool = _puede_rematar_aereo_primer_toque(balon)
	if balon.global_position.y > 1.15 and not remate_aereo_libre:
		if posicion_tactica != "PORTERO" or not _esta_en_area_propia(balon.global_position):
			return
	
	# Si el balón está completamente libre, se toma con facilidad al tocarlo según control_balon
	if not balon.esta_siendo_conducido():
		var dist: float = Vector2(global_position.x - balon.global_position.x, global_position.z - balon.global_position.z).length() if remate_aereo_libre else global_position.distance_to(balon.global_position)
		var factor_ctrl: float = factor_stat(control_balon)
		var radio_captura: float = lerpf(0.75, 1.25, factor_ctrl)
		if remate_aereo_libre:
			radio_captura = maxf(radio_captura * 1.18, 1.38)
		elif balon.receptor_destino == self:
			radio_captura = maxf(radio_captura * 1.2, 1.25)
		elif es_controlado and balon.ultimo_toque_equipo == int(equipo):
			radio_captura = maxf(radio_captura * 1.1, 1.15)
		elif es_controlado and _apretar_defensivo_activo and not tiene_posesion:
			radio_captura = maxf(radio_captura * 1.35, 1.48)
		if dist < radio_captura:
			if posicion_tactica == "PORTERO":
				Portero.procesar_recepcion(self, balon)
			else:
				tomar_posesion(balon)
	elif es_controlado and _apretar_defensivo_activo and not tiene_posesion and _cooldown_intento_robo <= 0.0 and posicion_tactica != "PORTERO":
		var portador: Jugador3D = balon.portador_actual as Jugador3D
		if portador != null and is_instance_valid(portador) and portador.equipo != equipo:
			var dist_port: float = global_position.distance_to(balon.global_position)
			if dist_port < 1.32:
				var frente_def: Vector3 = -global_transform.basis.z
				frente_def.y = 0.0
				var dir_a_balon: Vector3 = balon.global_position - global_position
				dir_a_balon.y = 0.0
				if frente_def.length_squared() > 0.01 and dir_a_balon.length_squared() > 0.01 and frente_def.normalized().dot(dir_a_balon.normalized()) > 0.05:
					_intentar_robo(portador, balon)


func _usuario_mantiene_sprint_activo() -> bool:
	if Input.is_key_pressed(KEY_SHIFT):
		return true
	var dispositivos: Array[int] = Input.get_connected_joypads()
	if dispositivos.is_empty():
		dispositivos = [0]
	for joy_id: int in dispositivos:
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_RIGHT) > 0.25:
			return true
	if is_inside_tree() and get_tree() != null:
		var tc: TouchControls = get_tree().get_first_node_in_group("touch_controls") as TouchControls
		if tc != null and is_instance_valid(tc):
			if tc._sprint_touch_id != -1 or tc._sprint_mouse_activo or tc._joy_sprint_down:
				return true
	return false


## Toma posesión magnética del balón con escudo protector inicial
func tomar_posesion(balon: Balon3D) -> void:
	if balon == null:
		return
	var y_balon_aereo: float = balon.global_position.y
	var es_remate_aereo: bool = _puede_rematar_aereo_primer_toque(balon)
	if y_balon_aereo > 1.15 and not es_remate_aereo:
		if posicion_tactica != "PORTERO" or not _esta_en_area_propia(balon.global_position):
			return
	if posicion_tactica == "PORTERO" and balon.sacador_autorizado != self:
		var eq_gk_tp: int = int(equipo)
		var en_propia_tp: bool = (eq_gk_tp == 0 and global_position.x < 0.0) or (eq_gk_tp == 1 and global_position.x > 0.0)
		if (eq_gk_tp == 0 or eq_gk_tp == 1) and en_propia_tp and balon.portero_ya_jugo_sin_rival[eq_gk_tp] and balon.ultimo_toque_equipo == eq_gk_tp:
			var arbol_tp: SceneTree = get_tree()
			var gestor_tp: GestorPartido = arbol_tp.get_first_node_in_group("gestor_partido") as GestorPartido if arbol_tp != null else null
			if gestor_tp != null and not gestor_tp.modo_entrenamiento and not gestor_tp.es_entrenamiento_ofensivo_activo() and not gestor_tp.es_partido_practica_activo():
				balon.portero_ya_jugo_sin_rival[eq_gk_tp] = false
				gestor_tp.registrar_falta_indirecta(eq_gk_tp, global_position, "¡2° TOQUE DEL PORTERO EN CAMPO PROPIO! TIRO LIBRE INDIRECTO")
				return
	var venia_en_carrera_espacio: bool = _corriendo_al_espacio or balon._en_pase_hueco
	var vel_previa_xz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	detener_carrera_espacio()
	if es_controlado and _usuario_mantiene_sprint_activo():
		_sprint_tactil_mantenido = true
		sprint_activo = true
	_limpiar_windup_accion()
	_apretar_defensivo_activo = false
	if tiene_buffer_primer_toque() and _buffer_accion_primer_toque == "AMAGO_DEJAR_CORRER" and posicion_tactica != "PORTERO":
		_limpiar_buffer_primer_toque()
		_t_bloqueo_recaptura = 0.32
		var vel_b_plano: Vector3 = Vector3(balon.linear_velocity.x, 0.0, balon.linear_velocity.z)
		var dir_amago: Vector3 = vel_b_plano.normalized() if vel_b_plano.length_squared() > 0.04 else -global_transform.basis.z
		dir_amago.y = 0.0
		dir_amago = dir_amago.normalized() if dir_amago.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
		rotation.y = atan2(-dir_amago.x, -dir_amago.z)
		_direccion_deseada = dir_amago
		sprint_activo = true
		velocity = dir_amago * (obtener_velocidad_sprint_max() * 1.15)
		_t_destello_quiebre_anillo = 0.32
		if equipo == Equipo.LOCAL:
			_asignar_control_a_este_jugador()
			_emitir_anuncio_hud("¡DEJAR CORRER (AMAGO)!")
		else:
			_actualizar_indicador_control_visual()
		return
	_t_impulso_toque_certero = 0.0
	_t_parada_rapida = 0.0
	_balon_referencia = balon
	tiene_posesion = true
	tiene_balon_en_manos = false
	_tiempo_inmunidad_robo = t_proteccion_recepcion
	balon.capturar_por(self)
	if balon.portador_actual != self:
		tiene_posesion = false
		return
	_actualizar_indicador_control_visual()
	
	if balon.receptor_destino == self:
		balon.receptor_destino = null
	_esperando_recepcion_pase = false
	
	# Cola de orientación al primer toque (Control Orientado con Joystick estilo eFootball)
	if vector_control_orientado.length_squared() > 0.02:
		var dir_salida: Vector3 = vector_control_orientado.normalized()
		dir_salida.y = 0.0
		if dir_salida.length_squared() > 0.01:
			dir_salida = dir_salida.normalized()
			var ang_salida: float = atan2(-dir_salida.x, -dir_salida.z)
			rotation.y = ang_salida
			rotation.x = 0.0
			rotation.z = 0.0
			var vel_salida_ctrl: float = obtener_velocidad_sprint_max() * 0.75
			if venia_en_carrera_espacio and vel_previa_xz.length() > 2.2 and dir_salida.dot(vel_previa_xz.normalized()) > 0.30:
				vel_salida_ctrl = maxf(vel_previa_xz.length() * 0.90, obtener_velocidad_sprint_max() * 0.86)
			velocity = dir_salida * vel_salida_ctrl
			_direccion_deseada = dir_salida
	elif venia_en_carrera_espacio and posicion_tactica != "PORTERO" and vel_previa_xz.length() > 1.8:
		var dir_carrera_rec: Vector3 = vel_previa_xz.normalized()
		var dir_joy_rec: Vector3 = _obtener_input_direccion_usuario() if es_controlado else Vector3.ZERO
		if dir_joy_rec.length_squared() > 0.04 and dir_joy_rec.dot(dir_carrera_rec) > 0.15:
			dir_carrera_rec = (dir_carrera_rec * 0.45 + dir_joy_rec.normalized() * 0.55).normalized()
		rotation.y = atan2(-dir_carrera_rec.x, -dir_carrera_rec.z)
		rotation.x = 0.0
		rotation.z = 0.0
		velocity = dir_carrera_rec * maxf(vel_previa_xz.length() * 0.90, obtener_velocidad_sprint_max() * 0.84)
		_direccion_deseada = dir_carrera_rec
	vector_control_orientado = Vector3.ZERO
	
	# Si el jugador que toma posesión pertenece al equipo LOCAL, darle siempre el control activo al usuario
	if equipo == Equipo.LOCAL and not es_controlado:
		_asignar_control_a_este_jugador()
	elif equipo == Equipo.VISITANTE and posicion_tactica == "PORTERO":
		_cooldown_decision_ia = 0.65
	
	# Consumir acción pre-cargada al primer toque mientras el balón viajaba hacia este receptor
	if tiene_buffer_primer_toque() and posicion_tactica != "PORTERO":
		var acc_buf: String = _buffer_accion_primer_toque
		var pot_buf: float = _buffer_potencia_primer_toque
		var sub_buf: int = _buffer_subtipo_primer_toque
		_limpiar_buffer_primer_toque()
		var dir_joy_actual: Vector3 = _obtener_input_direccion_usuario()
		if dir_joy_actual.length_squared() > 0.01:
			_direccion_deseada = dir_joy_actual
			rotation.y = atan2(-dir_joy_actual.x, -dir_joy_actual.z)
		if acc_buf == "PASE":
			ejecutar_pase(pot_buf, sub_buf, true)
		elif acc_buf == "HUECO":
			ejecutar_pase_hueco(pot_buf, sub_buf, true)
		elif acc_buf == "TIRO":
			if es_remate_aereo and _balon_referencia != null and is_instance_valid(_balon_referencia):
				_balon_referencia.global_position.y = clampf(y_balon_aereo, 0.25, 1.55)
			ejecutar_tiro(pot_buf, sub_buf, true)
		elif acc_buf == "PISADA_CONTROL":
			ejecutar_parada_rapida()
		return


## El portero atrapa con las manos (ESTADO_PORTERO_MANOS):
## Verifica primero la Regla de Cesión al Portero (si fue pase con el pie de un compañero, sanciona Tiro Libre Indirecto).
## Congela de inmediato toda traslación física (velocity = Vector3.ZERO), aísla la posición respecto al arco
## y habilita únicamente rotación con el joystick para apuntar el saque con la mano.
func atrapar_con_manos(balon: Balon3D) -> void:
	if balon == null:
		return
	
	# Regla Futsal: Si el balón proviene de cesión intencional con el pie de un compañero, sancionar Tiro Libre Indirecto
	if Portero.verificar_y_sancionar_cesion_manos(self, balon):
		return
	
	_balon_referencia = balon
	tiene_posesion = true
	tiene_balon_en_manos = true
	_en_achique_cruz_k = false
	_tiempo_dive_activo = 0.0
	_estado = EstadoJugador.ESTADO_PORTERO_MANOS
	velocity = Vector3.ZERO
	_direccion_deseada = Vector3.ZERO
	
	# Iniciar el saque con la mano desde las coordenadas exactas de la atajada (sin sobrescribir global_position)
	# Reorientar suavemente la rotación hacia la cancha con slerp/lerp_angle
	var dir_frente: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var angulo_meta: float = atan2(-dir_frente.x, -dir_frente.z)
	rotation.y = lerp_angle(rotation.y, angulo_meta, 0.35)
	rotation.x = 0.0
	rotation.z = 0.0
	
	_tiempo_inmunidad_robo = 9999.0 # Inmune a robos con la mano
	balon.capturar_por(self)
	
	if equipo == Equipo.LOCAL:
		_asignar_control_a_este_jugador()
		_emitir_anuncio_hud("¡EL ARQUERO TIENE EL BALÓN! APUNTA Y PRESIONA PASE")
	else:
		_cooldown_decision_ia = 0.75


func _asignar_control_a_este_jugador() -> void:
	var dir_heredada: Vector2 = direccion_virtual
	var sprint_heredado: bool = _sprint_tactil_mantenido
	
	var activos: Array[Node] = get_tree().get_nodes_in_group("jugador_activo")
	for act: Node in activos:
		var j_act: Jugador3D = act as Jugador3D
		if j_act and j_act != self:
			if j_act.direccion_virtual.length_squared() > 0.001:
				dir_heredada = j_act.direccion_virtual
			if j_act._sprint_tactil_mantenido:
				sprint_heredado = true
			j_act.direccion_virtual = Vector2.ZERO
			j_act._sprint_tactil_mantenido = false
			j_act.sprint_activo = false
			j_act.es_controlado = false
			j_act._apretar_defensivo_activo = false
			j_act._limpiar_windup_accion()
			j_act._t_impulso_toque_certero = 0.0
			j_act._t_parada_rapida = 0.0
			j_act._limpiar_buffer_primer_toque()
			j_act._actualizar_indicador_control_visual()
			j_act.remove_from_group("jugador_activo")
	
	es_controlado = true
	direccion_virtual = dir_heredada
	_sprint_tactil_mantenido = sprint_heredado
	sprint_activo = sprint_heredado
	if not is_in_group("jugador_activo"):
		add_to_group("jugador_activo")
	_actualizar_indicador_control_visual()
	
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam and "ruta_jugador_activo" in cam:
		cam.ruta_jugador_activo = cam.get_path_to(self)
	
	var tc: TouchControls = get_tree().get_first_node_in_group("touch_controls") as TouchControls
	if tc and is_instance_valid(tc):
		tc.asignar_jugador_referencia(self)


## Libera la posesión del balón
func soltar_posesion() -> void:
	tiene_posesion = false
	tiene_balon_en_manos = false
	if _balon_referencia and _balon_referencia.portador_actual == self:
		_balon_referencia.portador_actual = null


## Intento de robo justo y equilibrado con factores angulares y cooldown de fallo
func _intentar_robo(portador: Jugador3D, balon: Balon3D) -> void:
	if not portador.puede_ser_robado() or not puede_tomar_balon():
		return
	
	var def: float = defensa_recuperacion
	var ctrl: float = portador.control_balon
	var facing_portador: Vector3 = -portador.global_transform.basis.z.normalized()
	var dir_hacia_ladron: Vector3 = (global_position - portador.global_position).normalized()
	var f_ang: float = 1.0 - 0.35 * facing_portador.dot(dir_hacia_ladron)
	
	var prob: float = clampf((def / (def + ctrl * 1.6)) * 0.4 * f_ang, 0.05, 0.6)
	
	if randf() < prob:
		portador.soltar_posesion()
		portador._t_bloqueo_recaptura = t_bloqueo_recaptura
		tomar_posesion(balon)
	else:
		_cooldown_intento_robo = t_cooldown_robo_fallido
		if facing_portador.dot(dir_hacia_ladron) < -0.15 and randf() < 0.16:
			_notificar_falta_arbitro(self, portador.global_position, portador, false)


## Mantiene el balón en los pies o manos del portador
func _gestionar_conduccion_y_robos(delta: float) -> void:
	if not tiene_posesion or _balon_referencia == null or not is_instance_valid(_balon_referencia):
		return
	if not _balon_referencia.esta_siendo_conducido() or _balon_referencia.portador_actual != self:
		tiene_posesion = false
		tiene_balon_en_manos = false
		return
	
	if not tiene_balon_en_manos and not _en_posicion_saque and _balon_referencia.global_position.y > 1.15:
		if posicion_tactica != "PORTERO" or not _esta_en_area_propia(_balon_referencia.global_position):
			soltar_posesion()
			return
	
	if tiene_balon_en_manos:
		# Balón a la altura de las manos / pecho del arquero proyectado al frente según su rotación
		var pos_manos: Vector3 = global_position - global_transform.basis.z * 0.55 + Vector3(0.0, 0.85, 0.0)
		if equipo == Equipo.LOCAL:
			pos_manos.x = clampf(pos_manos.x, -19.80, -16.0)
		else:
			pos_manos.x = clampf(pos_manos.x, 16.0, 19.80)
		pos_manos.z = clampf(pos_manos.z, -1.75, 1.75)
		_balon_referencia.conducir_hacia(pos_manos, delta, 99.0, self)
	elif not _en_posicion_saque:
		var rapidez_plana: float = Vector2(velocity.x, velocity.z).length()
		var cerca_borde: bool = (absf(global_position.x) > 18.4 or absf(global_position.z) > 8.6)
		var es_drible_baldosa: bool = (not sprint_activo and rapidez_plana < 3.6 and not cerca_borde)
		var dist_adelanto: float = 0.55 if cerca_borde else (
			0.38 if (_t_pose_pisada_suela > 0.0 or _t_parada_rapida > 0.0 or es_drible_baldosa) else (
				0.48 if _t_pose_croqueta > 0.0 else (
					1.52 if _t_impulso_toque_certero > 0.0 else (
						0.90 if (sprint_activo and rapidez_plana > 4.4) else 0.58
					)
				)
			)
		)
		var frente_plano: Vector3 = -global_transform.basis.z
		frente_plano.y = 0.0
		if frente_plano.length_squared() > 0.001:
			frente_plano = frente_plano.normalized()
		else:
			frente_plano = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
		var offset_croqueta: Vector3 = Vector3.ZERO
		if _t_pose_croqueta > 0.0:
			offset_croqueta = global_transform.basis.x * (_lado_croqueta * sin((_t_pose_croqueta / 0.28) * PI) * 0.34)
		var pos_destino: Vector3 = global_position + frente_plano * dist_adelanto + offset_croqueta + Vector3(0.0, 0.25, 0.0)
		pos_destino.x = clampf(pos_destino.x, -19.65, 19.65)
		pos_destino.z = clampf(pos_destino.z, -9.65, 9.65)
		_balon_referencia.conducir_hacia(pos_destino, delta, control_balon, self)


## Obtiene el vector de dirección horizontal del usuario (joystick virtual, mando físico gamepad o teclado WASD/flechas)
func _obtener_input_direccion_usuario() -> Vector3:
	if direccion_virtual.length_squared() > 0.01:
		return Vector3(direccion_virtual.x, 0.0, direccion_virtual.y).normalized()
	
	# Soporte directo analógico de Gamepad / Mando físico y D-Pad
	var joy_vec: Vector2 = Vector2.ZERO
	var dispositivos: Array[int] = Input.get_connected_joypads()
	if dispositivos.is_empty():
		dispositivos = [0]
	for joy_id: int in dispositivos:
		var jx: float = Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_X)
		var jy: float = Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_Y)
		var stick: Vector2 = Vector2(jx, jy)
		if stick.length() > 0.15:
			joy_vec = stick
			break
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_LEFT): joy_vec.x -= 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_RIGHT): joy_vec.x += 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_UP): joy_vec.y -= 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_DOWN): joy_vec.y += 1.0
		if joy_vec.length_squared() > 0.01:
			break
	if joy_vec.length_squared() > 0.01:
		joy_vec = joy_vec.normalized()
		return Vector3(joy_vec.x, 0.0, joy_vec.y)

	var dx: float = 0.0
	var dz: float = 0.0
	
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		dx -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		dx += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		dz -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		dz += 1.0
	
	var dir_plana: Vector2 = Vector2(dx, dz)
	if dir_plana.length_squared() > 0.0:
		dir_plana = dir_plana.normalized()
		return Vector3(dir_plana.x, 0.0, dir_plana.y)
	return Vector3.ZERO


func _procesar_input_jugador() -> void:
	var sprint_joy: bool = false
	var dispositivos: Array[int] = Input.get_connected_joypads()
	if dispositivos.is_empty():
		dispositivos = [0]
	for joy_id: int in dispositivos:
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(joy_id, JOY_AXIS_TRIGGER_RIGHT) > 0.25:
			sprint_joy = true
			break

	if Input.is_key_pressed(KEY_SHIFT) or sprint_joy:
		sprint_activo = true
	elif not _sprint_tactil_mantenido:
		sprint_activo = false
	
	_direccion_deseada = _obtener_input_direccion_usuario()
	
	# En Modo Sin Balón (Defensa), el botón ESPRINTAR + PRESIÓN orienta o asiste la carrera rápida hacia el balón
	if _presion_sprint_defensivo and not tiene_posesion and not _en_posicion_saque:
		var balon_def: Balon3D = _obtener_balon_juego()
		if balon_def and is_instance_valid(balon_def):
			var hacia_balon: Vector3 = balon_def.global_position - global_position
			hacia_balon.y = 0.0
			if hacia_balon.length_squared() > 0.04:
				var dir_presion: Vector3 = hacia_balon.normalized()
				if _direccion_deseada.length_squared() > 0.01:
					_direccion_deseada = (_direccion_deseada * 0.55 + dir_presion * 0.45).normalized()
				else:
					_direccion_deseada = dir_presion
	
	# Nota Reglamentaria: En SAQUE_CENTRO (y demás saques), mover el joystick solo rota al sacador para apuntar;
	# el movimiento libre y el reloj neto solo se desbloquean al soltar el balón mediante PASE o HUECO.
	
	# Protección adicional al girar bruscamente con posesión
	if tiene_posesion and _dir_previa.length() > 0.5 and _dir_previa.dot(_direccion_deseada) < umbral_giro_cos:
		_tiempo_inmunidad_robo = maxf(_tiempo_inmunidad_robo, t_proteccion_giro)
	_dir_previa = _direccion_deseada


# ==============================================================================
# ACCIONES CONTEXTUALES Y GESTOS SWIPE / FLICK (FC MOBILE / EFOOTBALL)
# ==============================================================================

## Retorna true si un pase o envío propio viaja actualmente hacia este jugador controlado
func esta_recibiendo_pase_propio() -> bool:
	if tiene_posesion or posicion_tactica == "PORTERO":
		return false
	var balon: Balon3D = _obtener_balon_juego()
	if balon == null or not is_instance_valid(balon):
		return false
	if balon.esta_siendo_conducido() or balon.esta_fuera_de_juego:
		return false
	if balon.ultimo_toque_equipo != int(equipo):
		return false
	if balon.linear_velocity.length() < 1.05:
		return false
	var es_receptor_hueco_ctrl: bool = es_controlado and balon._en_pase_hueco and balon.ultimo_pasador != self
	return (balon.receptor_destino == self) or _esperando_recepcion_pase or _corriendo_al_espacio or es_receptor_hueco_ctrl


func tiene_buffer_primer_toque() -> bool:
	return _buffer_accion_primer_toque != "" and _t_expiracion_buffer_toque > 0.0


func _registrar_buffer_primer_toque(accion: String, potencia: float, subtipo: int = 0) -> void:
	_buffer_accion_primer_toque = accion
	_buffer_potencia_primer_toque = clampf(potencia, 0.05, 1.0)
	_buffer_subtipo_primer_toque = subtipo
	_t_expiracion_buffer_toque = 1.35


func _limpiar_buffer_primer_toque() -> void:
	_buffer_accion_primer_toque = ""
	_buffer_potencia_primer_toque = 0.0
	_buffer_subtipo_primer_toque = 0
	_t_expiracion_buffer_toque = 0.0


func _obtener_direccion_apuntado_actual() -> Vector3:
	if _direccion_deseada.length_squared() > 0.01:
		var d: Vector3 = Vector3(_direccion_deseada.x, 0.0, _direccion_deseada.z)
		if d.length_squared() > 0.001:
			return d.normalized()
	var dir_usr: Vector3 = _obtener_input_direccion_usuario()
	if dir_usr.length_squared() > 0.01:
		return dir_usr.normalized()
	if posicion_tactica == "PORTERO":
		return Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var frente: Vector3 = -global_transform.basis.z
	frente.y = 0.0
	if frente.length_squared() > 0.001:
		return frente.normalized()
	return Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)


func _notificar_linea_accion_hud(tipo: String, origen: Vector3, destino: Vector3, receptor: Jugador3D = null, es_elevado: bool = false) -> void:
	if equipo != Equipo.LOCAL or not is_inside_tree() or get_tree() == null:
		return
	var tc: TouchControls = get_tree().get_first_node_in_group("touch_controls") as TouchControls
	if tc != null and is_instance_valid(tc):
		tc.registrar_linea_accion_ejecutada(tipo, origen, destino, receptor, es_elevado)


func esta_en_windup_impresionante() -> bool:
	return _t_windup_accion > 0.0 and _windup_es_impresionante


func tiene_windup_activo() -> bool:
	return _t_windup_accion > 0.0 and _windup_tipo_accion != ""


func _iniciar_windup_accion(tipo: String, potencia: float, subtipo: int, duracion: float, es_impresionante: bool) -> void:
	_windup_tipo_accion = tipo
	_windup_potencia = clampf(potencia, 0.05, 1.0)
	_windup_subtipo = subtipo
	_duracion_windup_accion = maxf(0.05, duracion)
	_t_windup_accion = _duracion_windup_accion
	_windup_es_impresionante = es_impresionante
	_dir_windup_inicial = _obtener_direccion_apuntado_actual()
	_actualizar_indicador_control_visual()


func _limpiar_windup_accion() -> void:
	var habia: bool = (_t_windup_accion > 0.0 or _windup_tipo_accion != "")
	_t_windup_accion = 0.0
	_windup_tipo_accion = ""
	_windup_potencia = 0.0
	_windup_subtipo = 0
	_windup_es_impresionante = false
	_dir_windup_inicial = Vector3.ZERO
	if habia:
		_actualizar_indicador_control_visual()


func _procesar_windup_accion(delta: float) -> void:
	if _t_windup_accion <= 0.0:
		return
	if not tiene_posesion or tiene_balon_en_manos or _en_posicion_saque or _congelado or _en_barrida or esta_expulsado:
		_limpiar_windup_accion()
		return
	if es_controlado and _windup_tipo_accion == "TIRO":
		var dir_usr: Vector3 = _obtener_input_direccion_usuario()
		if dir_usr.length_squared() > 0.25 and _dir_windup_inicial.length_squared() > 0.25:
			if dir_usr.normalized().dot(_dir_windup_inicial.normalized()) < 0.18:
				ejecutar_finta_tiro()
				return
	_t_windup_accion -= delta
	if _t_windup_accion <= 0.0:
		var tipo_exec: String = _windup_tipo_accion
		var pot_exec: float = _windup_potencia
		var sub_exec: int = _windup_subtipo
		_limpiar_windup_accion()
		if tipo_exec == "TIRO":
			ejecutar_tiro(pot_exec, sub_exec, true)
		elif tipo_exec == "PASE":
			ejecutar_pase(pot_exec, sub_exec, true)
		elif tipo_exec == "HUECO":
			ejecutar_pase_hueco(pot_exec, sub_exec, true)


## Calcula sin efectos secundarios la geometría de pase planeado para el HUD táctico
func calcular_previsualizacion_pase(potencia: float = 0.5, tipo_pase: int = TipoPase.RASO) -> Dictionary:
	var dir_busqueda: Vector3 = _obtener_direccion_apuntado_actual()
	var mejor_companero: Jugador3D = _buscar_mejor_receptor(dir_busqueda, potencia)
	var b_juego: Balon3D = _obtener_balon_juego()
	var origen: Vector3 = Vector3(global_position.x, 0.14, global_position.z)
	if tiene_posesion and b_juego != null and is_instance_valid(b_juego) and not tiene_balon_en_manos:
		origen = Vector3(b_juego.global_position.x, 0.14, b_juego.global_position.z)
	var destino: Vector3 = origen + dir_busqueda * lerpf(5.0, 12.0, clampf(potencia, 0.0, 1.0))
	if mejor_companero != null:
		destino = Vector3(mejor_companero.global_position.x, 0.14, mejor_companero.global_position.z) + Vector3(mejor_companero.velocity.x, 0.0, mejor_companero.velocity.z) * 0.22
	return {
		"tipo": "PASE_IMPRESIONANTE" if tipo_pase == TipoPase.IMPRESIONANTE else "PASE",
		"origen": origen,
		"destino": destino,
		"receptor": mejor_companero,
		"es_elevado": (tipo_pase == TipoPase.ELEVADO)
	}


## Calcula sin efectos secundarios el punto óptimo de pase al hueco entre líneas para el HUD táctico
func calcular_previsualizacion_hueco(potencia: float = 0.5, tipo_hueco: int = TipoHueco.FILTRADO_RASO) -> Dictionary:
	var dir_busqueda: Vector3 = _obtener_direccion_apuntado_actual()
	var b_juego: Balon3D = _obtener_balon_juego()
	var origen: Vector3 = Vector3(global_position.x, 0.14, global_position.z)
	if tiene_posesion and b_juego != null and is_instance_valid(b_juego) and not tiene_balon_en_manos:
		origen = Vector3(b_juego.global_position.x, 0.14, b_juego.global_position.z)
	var companero: Jugador3D = _buscar_mejor_receptor_hueco(origen, dir_busqueda, potencia)
	var etiqueta_hueco: String = "HUECO_IMPRESIONANTE" if tipo_hueco == TipoHueco.IMPRESIONANTE else "HUECO"
	if companero != null and companero.posicion_tactica != "PORTERO":
		var dist_inicial: float = origen.distance_to(companero.global_position)
		var vel_crucero: float = _calcular_velocidad_pase_hueco(potencia)
		var t_est: float = clampf((dist_inicial / maxf(4.0, vel_crucero)) + 0.12 + clampf(potencia, 0.0, 1.0) * 0.18, 0.28, 1.05)
		var p_destino: Vector3 = _calcular_mejor_punto_hueco_conos(origen, companero, t_est, dir_busqueda, potencia)
		p_destino.y = 0.14
		return {
			"tipo": etiqueta_hueco,
			"origen": origen,
			"destino": p_destino,
			"receptor": companero,
			"es_elevado": (tipo_hueco == TipoHueco.FILTRADO_ELEVADO)
		}
	var dir_manual: Vector3 = Vector3(dir_busqueda.x, 0.0, dir_busqueda.z)
	dir_manual = dir_manual.normalized() if dir_manual.length_squared() > 0.001 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var dest_manual: Vector3 = origen + dir_manual * lerpf(5.5, 13.5, clampf(potencia, 0.0, 1.0))
	dest_manual.x = clampf(dest_manual.x, -17.8, 17.8)
	dest_manual.z = clampf(dest_manual.z, -8.8, 8.8)
	dest_manual.y = 0.14
	return {
		"tipo": etiqueta_hueco,
		"origen": origen,
		"destino": dest_manual,
		"receptor": null,
		"es_elevado": (tipo_hueco == TipoHueco.FILTRADO_ELEVADO)
	}


## Calcula sin efectos secundarios el cono/dirección de disparo planeado para el HUD táctico
func calcular_previsualizacion_tiro(potencia: float = 0.5, tipo_tiro: int = TipoTiro.NORMAL) -> Dictionary:
	var arco_x: float = 20.0 if equipo == Equipo.LOCAL else -20.0
	var dir_usr: Vector3 = _obtener_direccion_apuntado_actual()
	var z_obj: float = 0.0
	if tipo_tiro == TipoTiro.COLOCADO:
		z_obj = (1.30 if dir_usr.z > 0.0 else -1.30) if absf(dir_usr.z) > 0.25 else (-1.30 if global_position.z >= 0.0 else 1.30)
	else:
		if dir_usr.z < -0.18:
			z_obj = -1.22
		elif dir_usr.z > 0.18:
			z_obj = 1.22
		else:
			z_obj = clampf(global_position.z * 0.25, -1.1, 1.1)
	var b_juego: Balon3D = _obtener_balon_juego()
	var origen: Vector3 = Vector3(global_position.x, 0.14, global_position.z)
	if tiene_posesion and b_juego != null and is_instance_valid(b_juego):
		origen = Vector3(b_juego.global_position.x, 0.14, b_juego.global_position.z)
	var meta_arco: Vector3 = Vector3(arco_x, 0.14, z_obj)
	var vec_arco: Vector3 = meta_arco - origen
	vec_arco.y = 0.0
	var dir_arco: Vector3 = vec_arco.normalized() if vec_arco.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var dist_cono: float = minf(vec_arco.length(), 5.4)
	return {
		"tipo": "TIRO_IMPRESIONANTE" if tipo_tiro == TipoTiro.IMPRESIONANTE else "TIRO",
		"origen": origen,
		"destino": origen + dir_arco * dist_cono,
		"receptor": null,
		"tipo_tiro": tipo_tiro,
		"potencia": potencia
	}


## Acción del Botón 3 (Ataque: TIRO [Normal, Colocado Swipe Down, Vaselina Swipe Up, Impresionante Horizontal] | Defensa: ENTRADA / BARRIDA)
func accion_principal_presionada(potencia: float = 0.5, tipo_tiro: int = TipoTiro.NORMAL, es_barrida_defensa: bool = true) -> void:
	var nodo_ent_tl: Node = get_tree().get_first_node_in_group("entrenamiento_tiro_libre")
	if nodo_ent_tl != null and nodo_ent_tl.has_method("solicitar_accion_tactica_con_carrera"):
		if bool(nodo_ent_tl.call("solicitar_accion_tactica_con_carrera", self, "TIRO", potencia, tipo_tiro)):
			return
	var balon: Balon3D = _obtener_balon_juego()
	var dist_balon: float = global_position.distance_to(balon.global_position) if balon else 99.0
	
	if tiene_posesion or _en_posicion_saque or (dist_balon < 1.95 and (balon and not balon.esta_siendo_conducido())):
		if not tiene_posesion and balon and (puede_tomar_balon() or _en_posicion_saque):
			tomar_posesion(balon)
		ejecutar_tiro(potencia, tipo_tiro)
	elif esta_recibiendo_pase_propio() or (balon != null and not balon.esta_siendo_conducido() and balon.ultimo_toque_equipo == int(equipo) and dist_balon < 5.5):
		_registrar_buffer_primer_toque("TIRO", potencia, tipo_tiro)
	elif es_barrida_defensa:
		ejecutar_barrida()
	else:
		ejecutar_entrada_pie()


## Acción del Botón 1 (Ataque: PASE [Raso, Elevado Swipe Up, Impresionante Horizontal] | Defensa: CAMBIAR JUGADOR)
func accion_pase_presionada(potencia: float = 0.5, tipo_pase: int = TipoPase.RASO, dir_cambio_def: Vector2 = Vector2.ZERO) -> void:
	if _t_windup_accion > 0.0 and _windup_tipo_accion == "TIRO" and tiene_posesion:
		ejecutar_finta_tiro()
		return
	var nodo_ent_tl: Node = get_tree().get_first_node_in_group("entrenamiento_tiro_libre")
	if nodo_ent_tl != null and nodo_ent_tl.has_method("solicitar_accion_tactica_con_carrera"):
		if bool(nodo_ent_tl.call("solicitar_accion_tactica_con_carrera", self, "PASE", potencia, tipo_pase)):
			return
	var balon: Balon3D = _obtener_balon_juego()
	var es_saque: bool = (balon != null and (balon.sacador_autorizado == self or _en_posicion_saque))
	var dist_balon: float = global_position.distance_to(balon.global_position) if balon else 99.0
	
	if es_saque or tiene_posesion or (dist_balon < 2.5 and (balon and not balon.esta_siendo_conducido())):
		if not tiene_posesion and balon and (puede_tomar_balon() or es_saque):
			tomar_posesion(balon)
		ejecutar_pase(potencia, tipo_pase)
	elif esta_recibiendo_pase_propio():
		_registrar_buffer_primer_toque("PASE", potencia, tipo_pase)
	elif dir_cambio_def.length_squared() > 0.1:
		cambiar_jugador_direccional(dir_cambio_def)
	else:
		cambiar_a_mas_cercano_al_balon()


## Acción del Botón 2 (Ataque: HUECO [Raso, Elevado Swipe Up, Impresionante Horizontal] | Defensa: PRESIÓN 2° DEFENSOR / APRETAR)
func accion_hueco_presionada(potencia: float = 0.5, tipo_hueco: int = TipoHueco.FILTRADO_RASO) -> void:
	var nodo_ent_tl: Node = get_tree().get_first_node_in_group("entrenamiento_tiro_libre")
	if nodo_ent_tl != null and nodo_ent_tl.has_method("solicitar_accion_tactica_con_carrera"):
		if bool(nodo_ent_tl.call("solicitar_accion_tactica_con_carrera", self, "HUECO", potencia, tipo_hueco)):
			return
	var balon: Balon3D = _obtener_balon_juego()
	var es_saque: bool = (balon != null and (balon.sacador_autorizado == self or _en_posicion_saque))
	var dist_balon: float = global_position.distance_to(balon.global_position) if balon else 99.0
	
	if es_saque or tiene_posesion or (dist_balon < 1.45 and balon != null and not balon.esta_siendo_conducido() and puede_tomar_balon()):
		if not tiene_posesion and balon != null and (puede_tomar_balon() or es_saque):
			tomar_posesion(balon)
		ejecutar_pase_hueco(potencia, tipo_hueco)
	elif esta_recibiendo_pase_propio() or (balon != null and not balon.esta_siendo_conducido() and balon.ultimo_toque_equipo == int(equipo) and dist_balon < 5.5):
		_registrar_buffer_primer_toque("HUECO", potencia, tipo_hueco)
	else:
		ordenar_presion_equipo()


## Finta de tiro (Fake Shot): amaga el disparo y realiza un recorte lateral explosivo con protección temporal
func ejecutar_finta_tiro() -> void:
	_limpiar_windup_accion()
	if not tiene_posesion or tiene_balon_en_manos or _en_posicion_saque or _congelado or _en_barrida or esta_expulsado:
		return
	var dir_corte: Vector3 = _obtener_input_direccion_usuario()
	var frente_actual: Vector3 = -global_transform.basis.z
	frente_actual.y = 0.0
	frente_actual = frente_actual.normalized() if frente_actual.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	if dir_corte.length_squared() < 0.05:
		var signo_z: float = -1.0 if global_position.z >= 0.0 else 1.0
		dir_corte = Vector3(frente_actual.x * 0.35, 0.0, signo_z * 0.94).normalized()
	else:
		dir_corte.y = 0.0
		dir_corte = dir_corte.normalized()
	rotation.y = atan2(-dir_corte.x, -dir_corte.z)
	_direccion_deseada = dir_corte
	velocity = dir_corte * (obtener_velocidad_sprint_max() * 0.88)
	_tiempo_inmunidad_robo = maxf(_tiempo_inmunidad_robo, 0.36)
	_t_anim_patada = 0.0
	if _balon_referencia != null and is_instance_valid(_balon_referencia):
		var pos_recorte: Vector3 = global_position + dir_corte * 0.62 + Vector3(0.0, 0.22, 0.0)
		pos_recorte.x = clampf(pos_recorte.x, -19.65, 19.65)
		pos_recorte.z = clampf(pos_recorte.z, -9.65, 9.65)
		_balon_referencia.global_position = _balon_referencia.global_position.lerp(pos_recorte, 0.72)
	# Engañar brevemente al defensor rival más cercano si estaba en distancia de duelo
	var grupo_riv: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	for n_r: Node in get_tree().get_nodes_in_group(grupo_riv):
		var r: Jugador3D = n_r as Jugador3D
		if r != null and is_instance_valid(r) and not r.esta_expulsado and r.posicion_tactica != "PORTERO":
			if r.global_position.distance_to(global_position) < 2.25:
				r._t_aturdimiento = maxf(r._t_aturdimiento, 0.24)
	if equipo == Equipo.LOCAL:
		_emitir_anuncio_hud("¡FINTA DE TIRO!")


## Toque certero (Knock-on / Sharp Touch): empuja el balón largo al espacio para máxima aceleración en sprint
func ejecutar_toque_certero(dir_input: Vector3 = Vector3.ZERO) -> void:
	if not tiene_posesion or tiene_balon_en_manos or _en_posicion_saque or _congelado or _en_barrida or esta_expulsado:
		return
	if _t_bloqueo_sprint_toque_certero > 0.0:
		return
	var dir_impulso: Vector3 = dir_input
	if dir_impulso.length_squared() < 0.05:
		dir_impulso = _obtener_input_direccion_usuario()
	if dir_impulso.length_squared() < 0.05:
		dir_impulso = -global_transform.basis.z
	dir_impulso.y = 0.0
	dir_impulso = dir_impulso.normalized() if dir_impulso.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	rotation.y = atan2(-dir_impulso.x, -dir_impulso.z)
	_direccion_deseada = dir_impulso
	sprint_activo = true
	velocity = dir_impulso * (obtener_velocidad_sprint_max() * 1.28)
	_t_impulso_toque_certero = 0.38
	_t_bloqueo_sprint_toque_certero = 0.72
	_t_parada_rapida = 0.0
	_t_destello_quiebre_anillo = 0.32
	_tiempo_inmunidad_robo = maxf(_tiempo_inmunidad_robo, 0.28)
	_actualizar_indicador_control_visual()
	if equipo == Equipo.LOCAL:
		_emitir_anuncio_hud("¡TOQUE CERTERO!")


func hay_rival_cercano_regate(radio: float = 2.65) -> Jugador3D:
	var grupo_riv: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	var frente_p: Vector3 = -global_transform.basis.z
	frente_p.y = 0.0
	frente_p = frente_p.normalized() if frente_p.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var mejor_r: Jugador3D = null
	var min_d: float = radio
	for n: Node in get_tree().get_nodes_in_group(grupo_riv):
		var r: Jugador3D = n as Jugador3D
		if r == null or r.esta_expulsado or r.posicion_tactica == "PORTERO":
			continue
		var diff_r: Vector3 = r.global_position - global_position
		diff_r.y = 0.0
		var d: float = diff_r.length()
		if d < min_d and d > 0.05 and frente_p.dot(diff_r.normalized()) > -0.25:
			min_d = d
			mejor_r = r
	return mejor_r


## Ejecuta un Quiebre rápido de futsal (La Croqueta lateral o Pisada y recorte de cambio brusco)
func ejecutar_regate_quiebre(dir_corte: Vector3 = Vector3.ZERO) -> bool:
	if not tiene_posesion or tiene_balon_en_manos or _en_posicion_saque or _congelado or _en_barrida or esta_expulsado:
		return false
	if _t_cooldown_regate_quiebre > 0.0:
		return false

	var frente_act: Vector3 = -global_transform.basis.z
	frente_act.y = 0.0
	frente_act = frente_act.normalized() if frente_act.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)

	var dir_salida: Vector3 = dir_corte
	dir_salida.y = 0.0
	if dir_salida.length_squared() < 0.05:
		dir_salida = _obtener_input_direccion_usuario()
		dir_salida.y = 0.0
	if dir_salida.length_squared() < 0.05:
		var rival_cerca: Jugador3D = hay_rival_cercano_regate(2.85)
		var lado_izq_vec: Vector3 = Vector3(frente_act.z, 0.0, -frente_act.x).normalized()
		if rival_cerca != null:
			var a_rival: Vector3 = (rival_cerca.global_position - global_position)
			a_rival.y = 0.0
			var signo_evasion: float = -1.0 if a_rival.dot(lado_izq_vec) >= 0.0 else 1.0
			dir_salida = (frente_act * 0.55 + lado_izq_vec * signo_evasion * 0.85).normalized()
		else:
			dir_salida = (frente_act * 0.6 + lado_izq_vec * 0.8).normalized()
	else:
		dir_salida = dir_salida.normalized()

	var alineacion: float = frente_act.dot(dir_salida)
	var cruce_y: float = frente_act.x * dir_salida.z - frente_act.z * dir_salida.x
	_lado_croqueta = 1.0 if cruce_y >= 0.0 else -1.0

	if alineacion >= 0.15:
		_t_pose_croqueta = 0.28
		_t_pose_pisada_suela = 0.0
		rotation.y = atan2(-dir_salida.x, -dir_salida.z)
		_direccion_deseada = dir_salida
		velocity = dir_salida * (obtener_velocidad_sprint_max() * 1.16)
		_tiempo_inmunidad_robo = maxf(_tiempo_inmunidad_robo, 0.36)
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡LA CROQUETA!")
	else:
		_t_pose_pisada_suela = 0.26
		_t_pose_croqueta = 0.0
		rotation.y = atan2(-dir_salida.x, -dir_salida.z)
		_direccion_deseada = dir_salida
		velocity = dir_salida * (obtener_velocidad_sprint_max() * 1.12)
		_tiempo_inmunidad_robo = maxf(_tiempo_inmunidad_robo, 0.38)
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡PISADA Y RECORTE!")

	_t_cooldown_regate_quiebre = 0.58
	_t_destello_quiebre_anillo = 0.34
	_t_parada_rapida = 0.0
	_t_impulso_toque_certero = 0.0
	_actualizar_indicador_control_visual()

	var grupo_riv_q: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	for n_r: Node in get_tree().get_nodes_in_group(grupo_riv_q):
		var def_r: Jugador3D = n_r as Jugador3D
		if def_r != null and not def_r.esta_expulsado and global_position.distance_to(def_r.global_position) < 1.85:
			def_r._cooldown_intento_robo = maxf(def_r._cooldown_intento_robo, 0.38)
	return true


## Pisada de control (Trap & Face): frena la inercia con la suela, clava el balón bajo el pie y perfila al arco rival
func ejecutar_parada_rapida() -> void:
	if not tiene_posesion or tiene_balon_en_manos or _en_posicion_saque or _congelado or _en_barrida or esta_expulsado:
		return
	velocity = Vector3(velocity.x * 0.08, velocity.y, velocity.z * 0.08)
	_t_impulso_toque_certero = 0.0
	_t_pose_croqueta = 0.0
	_t_parada_rapida = 0.38
	_t_pose_pisada_suela = 0.42
	var arco_x: float = 20.0 if equipo == Equipo.LOCAL else -20.0
	var hacia_arco: Vector3 = Vector3(arco_x, 0.0, 0.0) - Vector3(global_position.x, 0.0, global_position.z)
	if hacia_arco.length_squared() > 0.01:
		var dir_perfil: Vector3 = hacia_arco.normalized()
		rotation.y = atan2(-dir_perfil.x, -dir_perfil.z)
	if _balon_referencia != null and is_instance_valid(_balon_referencia):
		var frente_p: Vector3 = -global_transform.basis.z
		frente_p.y = 0.0
		if frente_p.length_squared() > 0.01:
			var pos_trap: Vector3 = global_position + frente_p.normalized() * 0.36 + Vector3(0.0, 0.145, 0.0)
			pos_trap.x = clampf(pos_trap.x, -19.65, 19.65)
			pos_trap.z = clampf(pos_trap.z, -9.65, 9.65)
			_balon_referencia.global_position = _balon_referencia.global_position.lerp(pos_trap, 0.85)
	if equipo == Equipo.LOCAL:
		_emitir_anuncio_hud("¡PISADA DE CONTROL!")


func pre_cargar_pisada_control() -> bool:
	if not esta_recibiendo_pase_propio():
		return false
	_registrar_buffer_primer_toque("PISADA_CONTROL", 0.5, 0)
	_t_expiracion_buffer_toque = 1.25
	return true


func activar_amago_dejar_correr() -> bool:
	if not esta_recibiendo_pase_propio():
		return false
	_registrar_buffer_primer_toque("AMAGO_DEJAR_CORRER", 0.5, 0)
	_t_expiracion_buffer_toque = 1.25
	return true


## Entrada limpia de pie (Standing Tackle) sin ir al suelo ni sufrir recuperación larga
func ejecutar_entrada_pie() -> void:
	var gestor_bloqueo: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor_bloqueo != null:
		if ("esperando_pitazo_arbitro" in gestor_bloqueo and gestor_bloqueo.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor_bloqueo and gestor_bloqueo._en_cinematica_falta):
			return
	if _congelado or _en_barrida or tiene_posesion or _t_aturdimiento > 0.0 or _en_posicion_saque or _t_cooldown_entrada_pie > 0.0:
		return
	_t_cooldown_entrada_pie = 0.55
	_t_entrada_pie_visual = 0.22
	_t_anim_patada = 0.18
	var balon: Balon3D = _obtener_balon_juego()
	var dir_poke: Vector3 = _direccion_deseada if _direccion_deseada.length_squared() > 0.01 else -global_transform.basis.z
	if balon != null and is_instance_valid(balon):
		var hacia_b: Vector3 = balon.global_position - global_position
		hacia_b.y = 0.0
		if hacia_b.length() > 0.08 and hacia_b.length() < 2.65:
			dir_poke = hacia_b.normalized()
	dir_poke.y = 0.0
	dir_poke = dir_poke.normalized() if dir_poke.length_squared() > 0.01 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	rotation.y = atan2(-dir_poke.x, -dir_poke.z)
	velocity = dir_poke * 7.4
	if equipo == Equipo.LOCAL:
		_emitir_anuncio_hud("¡ENTRADA!")
	if balon == null or not is_instance_valid(balon):
		return
	var radio_poke: float = lerpf(1.08, 1.44, factor_stat(entrada))
	if tiene_rasgo("Entrada Limpia"):
		radio_poke *= 1.12
	var dist_balon: float = Vector2(balon.global_position.x - global_position.x, balon.global_position.z - global_position.z).length()
	if dist_balon < radio_poke:
		if balon.esta_siendo_conducido() and balon.portador_actual != self:
			var portador: Jugador3D = balon.portador_actual as Jugador3D
			if portador != null and portador.equipo != equipo and portador.puede_ser_robado() and puede_tomar_balon():
				var prob_robo: float = clampf((defensa_recuperacion / (defensa_recuperacion + portador.control_balon * 1.28)) * 0.68, 0.28, 0.86)
				if randf() < prob_robo:
					portador.soltar_posesion()
					portador._t_bloqueo_recaptura = t_bloqueo_recaptura
					if randf() < lerpf(0.60, 0.88, factor_stat(control_balon)):
						tomar_posesion(balon)
					else:
						balon.liberar(dir_poke * 6.5 + Vector3(0.0, 0.6, 0.0), int(equipo))
					return
		elif not balon.esta_siendo_conducido():
			if puede_tomar_balon():
				tomar_posesion(balon)
			else:
				balon.liberar(dir_poke * 6.5 + Vector3(0.0, 0.6, 0.0), int(equipo))
			return
	# Evaluar falta mínima si falla el balón y choca por detrás contra un rival
	var grupo_riv: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	for n_r: Node in get_tree().get_nodes_in_group(grupo_riv):
		var rival: Jugador3D = n_r as Jugador3D
		if rival == null or rival.posicion_tactica == "PORTERO" or rival.esta_expulsado:
			continue
		if rival.global_position.distance_to(global_position) < 0.96:
			var facing_riv: Vector3 = -rival.global_transform.basis.z
			var dir_desde_riv: Vector3 = (global_position - rival.global_position).normalized()
			if facing_riv.dot(dir_desde_riv) < -0.25 and randf() < lerpf(0.24, 0.05, factor_stat(entrada)):
				_t_aturdimiento = 0.45
				rival._t_aturdimiento = 0.40
				rival._cooldown_falta_contacto = 1.5
				if rival.tiene_posesion:
					rival.soltar_posesion()
				_notificar_falta_arbitro(self, rival.global_position, rival, false)
				return
	_t_aturdimiento = maxf(_t_aturdimiento, 0.16)


## Activa o desactiva la postura defensiva "APRETAR / Match-up" (intercepción ampliada y Jockey ágil)
func establecer_apretar_defensivo(activo: bool) -> void:
	var nuevo_estado: bool = activo and not tiene_posesion and posicion_tactica != "PORTERO" and not esta_expulsado
	if _apretar_defensivo_activo == nuevo_estado:
		return
	_apretar_defensivo_activo = nuevo_estado
	_actualizar_indicador_control_visual()


## Disparo a portería con soporte para:
## - TipoTiro.NORMAL: Disparo seco y potente directo a puerta.
## - TipoTiro.COLOCADO (Swipe Down): Tiro de calidad con efecto Magnus (curva buscando el segundo poste, menor velocidad lineal y mayor precisión).
## - TipoTiro.VASELINA (Swipe Up): Picadita parabólica suave para superar al arquero en achiques.
func ejecutar_tiro(potencia: float = 0.5, tipo_tiro: int = TipoTiro.NORMAL, sin_windup: bool = false) -> void:
	var gestor_bloqueo: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor_bloqueo != null:
		if ("esperando_pitazo_arbitro" in gestor_bloqueo and gestor_bloqueo.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor_bloqueo and gestor_bloqueo._en_cinematica_falta):
			return

	var balon: Balon3D = _obtener_balon_juego()
	var es_saque: bool = (balon != null and (balon.sacador_autorizado == self or _en_posicion_saque))
	if es_saque and not tiene_posesion:
		if balon != null:
			tomar_posesion(balon)
	elif _en_posicion_saque and not tiene_posesion:
		var b: Balon3D = _obtener_balon_juego()
		if b != null:
			tomar_posesion(b)
	if not tiene_posesion or _balon_referencia == null:
		return
	
	# Si el arquero tiene el balón en las manos (ESTADO_PORTERO_MANOS / SAQUE_META), obligatoriamente distribuye con la mano
	if tiene_balon_en_manos:
		ejecutar_pase(potencia, TipoPase.RASO, true)
		return
	
	# En SAQUE_CENTRO, la regla exige obligatoriamente reanudar mediante pase a un compañero
	var gestor_sc: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor_sc != null and gestor_sc.has_method("es_saque_centro_activo") and gestor_sc.es_saque_centro_activo():
		ejecutar_pase(potencia, TipoPase.RASO, true)
		return

	if not sin_windup and _t_windup_accion <= 0.0 and not es_saque and posicion_tactica != "PORTERO":
		var es_imp_tiro: bool = (tipo_tiro == TipoTiro.IMPRESIONANTE)
		_iniciar_windup_accion("TIRO", potencia, tipo_tiro, 0.26 if es_imp_tiro else 0.10, es_imp_tiro)
		return
	
	var era_portero_local: bool = (posicion_tactica == "PORTERO" and equipo == Equipo.LOCAL and es_controlado)
	var arco_x: float = 20.0 if equipo == Equipo.LOCAL else -20.0
	var objetivo_z: float = 0.0
	
	# Porterías FIFA Futsal de 3.00 m de ancho (postes en ±1.50 m): en Tiro Colocado buscar siempre el segundo poste (más lejano al tirador)
	if tipo_tiro == TipoTiro.COLOCADO:
		objetivo_z = -1.30 if global_position.z >= 0.0 else 1.30
		if abs(_direccion_deseada.z) > 0.25:
			objetivo_z = 1.30 if _direccion_deseada.z > 0.0 else -1.30
	else:
		if _direccion_deseada.z < -0.18:
			objetivo_z = -1.22
		elif _direccion_deseada.z > 0.18:
			objetivo_z = 1.22
		else:
			objetivo_z = -0.88 if randf() > 0.5 else 0.88
	
	var presion: float = calcular_presion_rival()
	var factor_fin: float = factor_stat(finalizacion)
	var f_res_tiro: float = factor_stat(resistencia)
	var error_dispersion: float = ((1.0 - factor_fin * 0.85) * 0.28) + (presion * 0.22) + obtener_factor_fatiga() * lerpf(0.28, 0.12, f_res_tiro)
	if tiene_rasgo("Finalizador Letal") or tiene_rasgo("Remate al primer toque"):
		error_dispersion *= 0.75
	if tipo_tiro == TipoTiro.COLOCADO:
		# Mayor precisión en Tiro de Calidad
		error_dispersion *= 0.42
	elif tipo_tiro == TipoTiro.IMPRESIONANTE:
		error_dispersion *= 0.55
	
	var z_colocado: float = clampf(objetivo_z + randf_range(-error_dispersion, error_dispersion), -1.43, 1.43)
	var pos_origen_tiro: Vector3 = _balon_referencia.global_position
	
	_en_posicion_saque = false
	_t_anim_patada = 0.28
	soltar_posesion()
	_t_bloqueo_recaptura = 1.0
	if control_balon_area:
		control_balon_area.set_deferred("monitoring", false)
	
	if tipo_tiro == TipoTiro.IMPRESIONANTE:
		var vel_max_imp: float = lerpf(29.5, 40.0, factor_stat(potencia_tiro))
		if tiene_rasgo("Cañonero"):
			vel_max_imp *= 1.10
		var vel_imp: float = clampf(vel_max_imp * lerpf(0.78, 1.04, clampf(potencia, 0.0, 1.0)), 22.0, 41.2)
		var elevacion_imp: float = lerpf(0.28, 1.15, clampf(potencia, 0.0, 0.92))
		var destino_imp: Vector3 = Vector3(arco_x, elevacion_imp, z_colocado)
		var dir_imp: Vector3 = (destino_imp - pos_origen_tiro).normalized()
		var impulso_imp: Vector3 = (dir_imp * vel_imp + Vector3(0.0, 0.22 + potencia * 0.22, 0.0)) * _balon_referencia.mass
		var dir_plana_imp: Vector3 = Vector3(dir_imp.x, 0.0, dir_imp.z).normalized()
		var signo_curva_imp: float = 1.0 if z_colocado >= 0.0 else -1.0
		var dir_perp_imp: Vector3 = Vector3(0.0, 0.0, signo_curva_imp)
		dir_perp_imp = (dir_perp_imp - dir_plana_imp * dir_perp_imp.dot(dir_plana_imp)).normalized()
		var mag_curva_imp: float = (1.35 + factor_stat(efecto) * 0.85)
		_balon_referencia.liberar_con_efecto_magnus(impulso_imp, dir_perp_imp * mag_curva_imp, int(equipo), self)
		_notificar_disparo_a_arquero_rival(pos_origen_tiro, impulso_imp / maxf(0.1, _balon_referencia.mass))
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡DISPARO IMPRESIONANTE!")
	elif tipo_tiro == TipoTiro.COLOCADO:
		# SWIPE DOWN -> TIRO COLOCADO CON CURVA BALÍSTICA NATURAL HACIA EL SEGUNDO POSTE:
		# 1. Vector inicial dirigido hacia el poste opuesto con ligera apertura inicial.
		# 2. Fuerza lateral moderada con decaimiento exponencial (F_magnus * e^(-lambda * t)) que cierra al poste sin girar en círculos.
		var signo_curva: float = 1.0 if z_colocado >= 0.0 else -1.0
		var z_apertura: float = z_colocado - signo_curva * 0.48
		var elevacion_colocado: float = lerpf(0.32, 1.05, clampf(potencia, 0.0, 0.90))
		var destino_poste_lejano: Vector3 = Vector3(arco_x, elevacion_colocado, z_apertura)
		var dir_tiro: Vector3 = (destino_poste_lejano - pos_origen_tiro).normalized()
		
		var vel_max_colocado: float = lerpf(22.0, 31.0, factor_stat(potencia_tiro))
		if tiene_rasgo("Cañonero"):
			vel_max_colocado *= 1.10
		var vel_colocado: float = vel_max_colocado * lerpf(0.60, 0.95, clampf(potencia, 0.0, 1.0))
		var impulso_colocado: Vector3 = (dir_tiro * vel_colocado + Vector3(0.0, 0.28 + potencia * 0.25, 0.0)) * _balon_referencia.mass
		
		var dir_plana_avance: Vector3 = Vector3(dir_tiro.x, 0.0, dir_tiro.z).normalized()
		var dir_perp_a_poste: Vector3 = Vector3(0.0, 0.0, signo_curva)
		# Componente puramente perpendicular al eje inicial de avance en el plano XZ
		dir_perp_a_poste = (dir_perp_a_poste - dir_plana_avance * dir_perp_a_poste.dot(dir_plana_avance)).normalized()
		var factor_efecto_curl: float = lerpf(0.8, 1.3, factor_stat(efecto))
		var magnitud_curva: float = (2.2 + factor_stat(efecto) * 1.2) * factor_efecto_curl
		_balon_referencia.liberar_con_efecto_magnus(impulso_colocado, dir_perp_a_poste * magnitud_curva, int(equipo), self)
		_notificar_disparo_a_arquero_rival(pos_origen_tiro, impulso_colocado / maxf(0.1, _balon_referencia.mass))
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡TIRO COLOCADO CON ROSCA!")
	elif tipo_tiro == TipoTiro.VASELINA:
		# SWIPE UP -> MECÁNICA DE "CUCHARITA" (VASELINA / PICADITA PARABÓLICA CON BACKSPIN REGRESIVO):
		# Reduce la fuerza frontal (Z) un 40-50% a favor de la componente vertical (Y) y aplica torque negativo en X de cámara
		var destino_vaselina: Vector3 = Vector3(arco_x, 0.4, clampf(z_colocado * 0.75, -1.35, 1.35))
		var diff_arco: Vector3 = destino_vaselina - pos_origen_tiro
		diff_arco.y = 0.0
		var dist_arco: float = diff_arco.length()
		var dir_plana_vas: Vector3 = diff_arco.normalized() if dist_arco > 0.1 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
		var fuerza_base_vas: float = clampf(dist_arco * 0.65 + 4.2 + potencia * 3.2, 6.8, 14.5) * _balon_referencia.mass
		var fuerza_vert_vas: float = clampf(2.4 + potencia * 1.1, 2.4, 3.6)
		var impulso_vaselina: Vector3 = dir_plana_vas * fuerza_base_vas + Vector3(0.0, fuerza_vert_vas, 0.0)
		var cam_vas: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
		_balon_referencia.liberar_cucharita(impulso_vaselina, cam_vas, int(equipo), false, self)
		_notificar_disparo_a_arquero_rival(pos_origen_tiro, impulso_vaselina / maxf(0.1, _balon_referencia.mass))
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡VASELINA / PICADITA!")
	else:
		# TOQUE NORMAL -> DISPARO SECO Y POTENTE DIRECTO A PUERTA
		var vel_max_tiro: float = lerpf(24.5, 35.0, factor_stat(potencia_tiro))
		if tiene_rasgo("Cañonero"):
			vel_max_tiro *= 1.10
		var factor_carga: float = lerpf(0.62, 1.0, clampf(potencia, 0.0, 1.0))
		var vel_salida: float = vel_max_tiro * factor_carga
		
		var elevacion_y: float = lerpf(0.18, 1.35, clampf(potencia, 0.0, 0.92))
		if potencia > 0.92:
			error_dispersion += 0.18
			elevacion_y = randf_range(1.35, 1.88)
		
		var destino_tiro: Vector3 = Vector3(arco_x, elevacion_y, z_colocado)
		var vector_tiro: Vector3 = (destino_tiro - pos_origen_tiro).normalized()
		var impulso_final: Vector3 = (vector_tiro * vel_salida + Vector3(0.0, 0.25 + potencia * 0.25, 0.0)) * _balon_referencia.mass
		_balon_referencia.liberar(impulso_final, int(equipo), false, self)
		_notificar_disparo_a_arquero_rival(pos_origen_tiro, impulso_final / maxf(0.1, _balon_referencia.mass))
	
	var orig_tiro_suelo: Vector3 = Vector3(pos_origen_tiro.x, 0.14, pos_origen_tiro.z)
	var meta_tiro_suelo: Vector3 = Vector3(arco_x, 0.14, z_colocado)
	var vec_tiro_suelo: Vector3 = meta_tiro_suelo - orig_tiro_suelo
	vec_tiro_suelo.y = 0.0
	var dest_tiro_hud: Vector3 = orig_tiro_suelo + vec_tiro_suelo.normalized() * minf(vec_tiro_suelo.length(), 5.4) if vec_tiro_suelo.length_squared() > 0.01 else orig_tiro_suelo
	_notificar_linea_accion_hud("TIRO_IMPRESIONANTE" if tipo_tiro == TipoTiro.IMPRESIONANTE else "TIRO", orig_tiro_suelo, dest_tiro_hud, null)
	
	if era_portero_local:
		cambiar_a_mas_cercano_al_balon(false)


## Calcula la velocidad de salida de un pase raso de futsal según la potencia cargada y el sub-atributo pase_raso:
## - Toque rápido (< 0.25): 14.0 a 18.0 m/s
## - Carga media (0.25 a 0.70): 18.0 a 23.0 m/s
## - Carga alta (> 0.70): 23.0 a 27.0 m/s
func _calcular_velocidad_pase_raso(potencia_norm: float) -> float:
	var p: float = clampf(potencia_norm, 0.0, 1.0)
	var f_stat: float = factor_stat(pase_raso)
	var v_min: float = lerpf(14.0, 17.0, f_stat)
	var v_max: float = lerpf(22.0, 27.0, f_stat)
	if p < 0.25:
		var t: float = p / 0.25
		return lerpf(v_min, v_min + 2.0, t)
	elif p <= 0.70:
		var t: float = (p - 0.25) / 0.45
		return lerpf(v_min + 2.0, v_max - 3.0, t)
	else:
		var t: float = (p - 0.70) / 0.30
		return lerpf(v_max - 3.0, v_max, t)


## Calcula la velocidad inicial de salida del pase al hueco según potencia cargada y pase_hueco
func _calcular_velocidad_pase_hueco(potencia_norm: float) -> float:
	var p: float = clampf(potencia_norm, 0.0, 1.0)
	var f_stat: float = factor_stat(pase_hueco)
	var v_min: float = lerpf(12.8, 15.2, f_stat)
	var v_max: float = lerpf(20.5, 25.0, f_stat)
	return lerpf(v_min, v_max, p)


## Estima el tiempo real de llegada del balón al hueco en dos fases (tramo rápido + asentamiento)
func _estimar_tiempo_llegada_hueco(dist_hueco: float, vel_crucero: float, vel_asentamiento: float) -> float:
	var d: float = maxf(0.5, dist_hueco)
	var vc: float = maxf(4.0, vel_crucero)
	var va: float = clampf(vel_asentamiento, 2.0, vc)
	var t_tramo_rapido: float = (d * 0.46) / vc
	var t_tramo_asentamiento: float = (d * 0.54) / maxf(2.5, (vc + va) * 0.5)
	return clampf(t_tramo_rapido + t_tramo_asentamiento, 0.30, 1.85)


## Pase con soporte para:
## - TipoPase.RASO: Pase raso firme directo al pie.
## - TipoPase.ELEVADO (Swipe Up): Pase bombeado / sombrerito por el aire para superar piernas estiradas de defensores.
## - Activa automáticamente la mecánica "Pasa y Corre" (Give-and-Go / DESMARQUE_OFENSIVO) en el pasador.
## - Registra si es cesión con el pie de un jugador de campo (Regla Futsal: el portero no puede agarrarla con las manos).
func _es_doble_penalti_en_ejecucion() -> bool:
	var g: Node = get_tree().get_first_node_in_group("gestor_partido")
	if g == null or not ("estado" in g):
		return false
	if int(g.estado) != int(GestorPartido.EstadoPartido.DOBLE_PENALTI):
		return false
	var b_dp: Balon3D = _obtener_balon_juego()
	return _en_posicion_saque or (b_dp != null and b_dp.sacador_autorizado == self)


func ejecutar_pase(potencia: float = 0.5, tipo_pase: int = TipoPase.RASO, sin_windup: bool = false) -> void:
	var gestor_bloqueo: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor_bloqueo != null:
		if ("esperando_pitazo_arbitro" in gestor_bloqueo and gestor_bloqueo.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor_bloqueo and gestor_bloqueo._en_cinematica_falta):
			return
	if _es_doble_penalti_en_ejecucion():
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡DOBLE PENALTI! OBLIGATORIO REMATE DIRECTO A PORTERÍA")
		ejecutar_tiro(maxf(potencia, 0.72), TipoTiro.NORMAL, true)
		return

	var b_saque: Balon3D = _obtener_balon_juego()
	var es_saque: bool = (b_saque != null and (b_saque.sacador_autorizado == self or _en_posicion_saque))
	if es_saque:
		_balon_referencia = b_saque
		tiene_posesion = true
		_en_posicion_saque = false
	elif _en_posicion_saque and not tiene_posesion:
		if b_saque != null:
			tomar_posesion(b_saque)
	if not tiene_posesion or _balon_referencia == null:
		return

	if not sin_windup and _t_windup_accion <= 0.0 and not es_saque and not tiene_balon_en_manos and tipo_pase == TipoPase.IMPRESIONANTE and posicion_tactica != "PORTERO":
		_iniciar_windup_accion("PASE", potencia, tipo_pase, 0.22, true)
		return
	
	var era_saque_mano: bool = tiene_balon_en_manos
	var es_pase_pie_campo: bool = (not era_saque_mano and posicion_tactica != "PORTERO")
	var era_controlado_local: bool = (equipo == Equipo.LOCAL and es_controlado and posicion_tactica != "PORTERO")
	var dir_intencion_joystick: Vector3 = _direccion_deseada
	
	var dir_por_defecto: Vector3 = -global_transform.basis.z.normalized()
	if posicion_tactica == "PORTERO":
		dir_por_defecto = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	
	var dir_busqueda: Vector3 = _direccion_deseada if _direccion_deseada.length_squared() > 0.01 else dir_por_defecto
	var mejor_companero: Jugador3D = _buscar_mejor_receptor(dir_busqueda, potencia)
	
	var presion: float = calcular_presion_rival()
	var stat_precision: float = gk_saque if era_saque_mano else vision
	var f_vis: float = factor_stat(stat_precision)
	var error_total_rad: float = (1.0 - f_vis) * 0.12 + (presion * 0.12)
	if tiene_rasgo("Pase al Primer Toque") or tiene_rasgo("Pase magistral"):
		error_total_rad *= 0.85
	if tipo_pase == TipoPase.IMPRESIONANTE:
		error_total_rad *= 0.50
	var desvio_angulo: float = randf_range(-error_total_rad, error_total_rad)
	
	_en_posicion_saque = false
	if era_saque_mano:
		_t_anim_saque_mano = 0.38
		_estado = EstadoJugador.SAQUE_MANO
	else:
		_t_anim_patada = 0.26
	
	if mejor_companero != null:
		var target: Vector3 = mejor_companero.global_position + (mejor_companero.velocity * 0.22)
		var pos_origen_balon: Vector3 = global_position + Vector3(0.0, 0.25, 0.0) if era_saque_mano else _balon_referencia.global_position
		if era_saque_mano:
			_balon_referencia.global_position = pos_origen_balon
		var dist_comp: float = pos_origen_balon.distance_to(target)
		var dir_pase: Vector3 = (target - pos_origen_balon).rotated(Vector3.UP, desvio_angulo).normalized()
		dir_pase.y = 0.0
		dir_pase = dir_pase.normalized()
		
		# Velocidad de pase raso firme y tensa de futsal (14.0 a 27.0 m/s)
		var vel_pase: float = _calcular_velocidad_pase_raso(potencia)
		if era_saque_mano:
			vel_pase = clampf(vel_pase * 0.85, 9.5, 18.0)
		elif tipo_pase == TipoPase.IMPRESIONANTE:
			vel_pase = clampf(vel_pase * 1.26, 19.0, 32.0)
		
		var vy_elevado: float = 0.0
		if tipo_pase == TipoPase.ELEVADO:
			# SWIPE UP -> PASE ELEVADO / SOMBRERITO parabólico calibrado (altura máxima entre 1.8m y 2.6m)
			vy_elevado = lerpf(5.75, 6.85, clampf(potencia, 0.0, 1.0))
			var t_vuelo: float = (2.0 * vy_elevado) / 9.8
			vel_pase = clampf((dist_comp / t_vuelo) * 1.05, 8.0, 16.0)
			if equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE ELEVADO / SOMBRERITO!")
		elif tipo_pase == TipoPase.IMPRESIONANTE and equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡PASE IMPRESIONANTE!")
		
		_balon_referencia.receptor_destino = mejor_companero
		soltar_posesion()
		_t_bloqueo_recaptura = 1.0
		if control_balon_area:
			control_balon_area.set_deferred("monitoring", false)
		
		# Notificar inmediatamente al compañero receptor para anticipar y dar 1-2 pasos al encuentro del balón
		mejor_companero.iniciar_recepcion_pase_entrante(_balon_referencia, false)
		
		if tipo_pase == TipoPase.ELEVADO:
			var cam_pase: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
			var imp_base_elev: Vector3 = dir_pase * (vel_pase * _balon_referencia.mass) + Vector3(0.0, vy_elevado * _balon_referencia.mass, 0.0)
			_balon_referencia.liberar_cucharita(imp_base_elev, cam_pase, int(equipo), es_pase_pie_campo, self)
		elif tipo_pase == TipoPase.IMPRESIONANTE:
			var imp_pase_imp: Vector3 = (dir_pase * vel_pase + Vector3(0.0, 0.72 if dist_comp > 7.5 else 0.12, 0.0)) * _balon_referencia.mass
			_balon_referencia.liberar_pase_raso(imp_pase_imp, int(equipo), es_pase_pie_campo, self)
		else:
			var impulso_pase: Vector3 = dir_pase * (vel_pase * _balon_referencia.mass)
			_balon_referencia.liberar_pase_raso(impulso_pase, int(equipo), es_pase_pie_campo, self)
		if era_saque_mano:
			_balon_referencia.registrar_liberacion_manos_portero(int(equipo))
		
		_notificar_linea_accion_hud(
			"PASE_IMPRESIONANTE" if tipo_pase == TipoPase.IMPRESIONANTE else "PASE",
			Vector3(pos_origen_balon.x, 0.14, pos_origen_balon.z),
			Vector3(target.x, 0.14, target.z),
			mejor_companero,
			tipo_pase == TipoPase.ELEVADO
		)
		
		# Si estábamos en saque de centro, notificar inmediatamente al gestor de partido para inicio de reloj neto
		var gestor_sc: Node = get_tree().get_first_node_in_group("gestor_partido")
		if gestor_sc and gestor_sc.has_method("notificar_toque_saque_centro"):
			gestor_sc.notificar_toque_saque_centro()
		
		# Activar mecánica "Pasa y Corre" automáticamente en Pase Impresionante (en pase normal lo dispara TouchControls por flick)
		if era_controlado_local and mejor_companero.posicion_tactica != "PORTERO" and tipo_pase == TipoPase.IMPRESIONANTE:
			iniciar_pasa_y_corre(dir_intencion_joystick, false)
		
		# Transferir el foco y control de usuario de inmediato al receptor
		if equipo == Equipo.LOCAL and es_controlado:
			if mejor_companero.posicion_tactica != "PORTERO":
				_transferir_control_a(mejor_companero)
			elif posicion_tactica == "PORTERO":
				cambiar_a_mas_cercano_al_balon(false)
	else:
		_balon_referencia.receptor_destino = null
		var dir_defecto: Vector3 = dir_busqueda.rotated(Vector3.UP, desvio_angulo).normalized()
		var vel_def: float = _calcular_velocidad_pase_raso(potencia)
		if tipo_pase == TipoPase.IMPRESIONANTE:
			vel_def = clampf(vel_def * 1.26, 19.0, 32.0)
		var pos_origen_def: Vector3 = global_position + Vector3(0.0, 0.25, 0.0) if era_saque_mano else _balon_referencia.global_position
		if era_saque_mano:
			_balon_referencia.global_position = pos_origen_def
		soltar_posesion()
		_t_bloqueo_recaptura = 1.0
		if control_balon_area:
			control_balon_area.set_deferred("monitoring", false)
		if tipo_pase == TipoPase.ELEVADO:
			var vy_elev: float = lerpf(5.75, 6.85, clampf(potencia, 0.0, 1.0))
			var cam_p: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
			var imp_elev: Vector3 = dir_defecto * (vel_def * _balon_referencia.mass) + Vector3(0.0, vy_elev * _balon_referencia.mass, 0.0)
			_balon_referencia.liberar_cucharita(imp_elev, cam_p, int(equipo), es_pase_pie_campo, self)
			if equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE ELEVADO / SOMBRERITO!")
		else:
			var imp_def: Vector3 = dir_defecto * (vel_def * _balon_referencia.mass)
			_balon_referencia.liberar_pase_raso(imp_def, int(equipo), es_pase_pie_campo, self)
			if tipo_pase == TipoPase.IMPRESIONANTE and equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE IMPRESIONANTE!")
		if era_saque_mano:
			_balon_referencia.registrar_liberacion_manos_portero(int(equipo))
		var dest_def_hud: Vector3 = Vector3(pos_origen_def.x, 0.14, pos_origen_def.z) + dir_defecto * lerpf(5.0, 11.0, clampf(potencia, 0.0, 1.0))
		_notificar_linea_accion_hud(
			"PASE_IMPRESIONANTE" if tipo_pase == TipoPase.IMPRESIONANTE else "PASE",
			Vector3(pos_origen_def.x, 0.14, pos_origen_def.z),
			dest_def_hud,
			null,
			tipo_pase == TipoPase.ELEVADO
		)
		var gestor_sc2: Node = get_tree().get_first_node_in_group("gestor_partido")
		if gestor_sc2 and gestor_sc2.has_method("notificar_toque_saque_centro"):
			gestor_sc2.notificar_toque_saque_centro()
		if era_controlado_local:
			var comp_cercano: Jugador3D = obtener_local_mas_cercano(dest_def_hud, self)
			if comp_cercano != null and comp_cercano.global_position.distance_to(dest_def_hud) < global_position.distance_to(dest_def_hud) * 0.85:
				_transferir_control_a(comp_cercano)
		elif posicion_tactica == "PORTERO" and equipo == Equipo.LOCAL and es_controlado:
			cambiar_a_mas_cercano_al_balon(false)


## Ejecuta un pase elevado / bombeado por encima de defensores (Swipe Up)
func ejecutar_pase_elevado(potencia: float = 0.5) -> void:
	ejecutar_pase(potencia, TipoPase.ELEVADO)


## Alias para pase picado / sombrerito
func sombrerito(potencia: float = 0.5) -> void:
	ejecutar_pase(potencia, TipoPase.ELEVADO)


# ==============================================================================
# 3. MECÁNICA "PASA Y CORRE" (DESMARQUE INTELIGENTE / GIVE-AND-GO)
# ==============================================================================

## Activa el estado DESMARQUE_OFENSIVO durante 2.6s tras dar un pase:
## El pasador no frena ni vuelve a su ancla pasiva; ataca el espacio libre superando la línea del defensor
## más cercano y levanta la bandera es_opcion_de_pase = true con prioridad alta para cámara y asistencia.
func iniciar_pasa_y_corre(dir_intencion: Vector3 = Vector3.ZERO, es_quiebre_curvo: bool = false) -> void:
	if posicion_tactica == "PORTERO":
		return
	
	# Limpiar banderas previas en otros compañeros para concentrar la prioridad en este corredor
	var grupo_propio: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
	var companeros: Array[Node] = get_tree().get_nodes_in_group(grupo_propio)
	for n: Node in companeros:
		var comp: Jugador3D = n as Jugador3D
		if comp and comp != self:
			comp.es_opcion_de_pase = false
			comp._t_desmarque_ofensivo = 0.0
	
	_es_desmarque_quiebre_curvo = es_quiebre_curvo
	_duracion_desmarque_total = 3.05 if es_quiebre_curvo else 2.65
	if absf(dir_intencion.z) > 0.12:
		_signo_curva_desmarque = signf(dir_intencion.z)
	elif absf(global_position.z) > 1.2:
		_signo_curva_desmarque = -signf(global_position.z)
	else:
		_signo_curva_desmarque = 1.0
	_t_desmarque_ofensivo = _duracion_desmarque_total
	es_opcion_de_pase = true
	_estado = EstadoJugador.DESMARQUE_OFENSIVO
	_estado_ia = EstadoIA.DESMARQUE_OFENSIVO
	_objetivo_desmarque_ofensivo = _calcular_trayectoria_pasa_y_corre(dir_intencion)
	if indicador_control:
		indicador_control.visible = true


## Identifica el espacio libre más cercano hacia la portería rival (área de remate o banda desprotegida),
## trazando una carrera que supera la línea del defensor más cercano y evita el fuera de banda.
func _calcular_trayectoria_pasa_y_corre(dir_intencion: Vector3) -> Vector3:
	var dir_ataque_x: float = 1.0 if equipo == Equipo.LOCAL else -1.0
	var grupo_rivales: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	var rivales: Array[Node] = get_tree().get_nodes_in_group(grupo_rivales)
	
	# 1. Localizar al defensor rival más cercano para romper su línea defensiva
	var def_mas_cercano: Jugador3D = null
	var min_dist_def: float = 999.0
	for n: Node in rivales:
		var r: Jugador3D = n as Jugador3D
		if r == null or r.posicion_tactica == "PORTERO":
			continue
		var d: float = global_position.distance_to(r.global_position)
		if d < min_dist_def:
			min_dist_def = d
			def_mas_cercano = r
	
	# Superar la línea X del defensor más cercano rumbo a la portería rival
	var avance_base_x: float = 9.2 if _es_desmarque_quiebre_curvo else 7.8
	var extra_def_x: float = 3.2 if _es_desmarque_quiebre_curvo else 2.4
	var x_objetivo: float = global_position.x + dir_ataque_x * avance_base_x
	if def_mas_cercano != null:
		if equipo == Equipo.LOCAL:
			x_objetivo = maxf(x_objetivo, def_mas_cercano.global_position.x + extra_def_x)
		else:
			x_objetivo = minf(x_objetivo, def_mas_cercano.global_position.x - extra_def_x)
	x_objetivo = clampf(x_objetivo, -17.2, 17.2)
	
	# 2. Evaluar carriles candidatos (diagonal a espalda del marcador en Quiebre o carril de pared)
	var desplazamiento_z: float = (_signo_curva_desmarque * 4.8) if _es_desmarque_quiebre_curvo else (dir_intencion.z * 4.5 if dir_intencion.length_squared() > 0.04 else 0.0)
	var z_intencion: float = global_position.z + desplazamiento_z
	var z_seguro_quiebre: float = clampf(z_intencion, -8.0, 8.0)
	var carriles_z: Array[float] = [
		z_seguro_quiebre,
		clampf(global_position.z, -7.6, 7.6),
		-5.6,
		0.0,
		5.6
	]
	
	var mejor_punto: Vector3 = Vector3(x_objetivo, 0.0, clampf(z_intencion, -7.8, 7.8))
	var mejor_puntaje_espacio: float = -999.0
	
	for z_cand: float in carriles_z:
		var cand: Vector3 = Vector3(x_objetivo, 0.0, clampf(z_cand, -8.2, 8.2))
		var dist_min_rival: float = 99.0
		for n: Node in rivales:
			var r: Jugador3D = n as Jugador3D
			if r == null or r.posicion_tactica == "PORTERO":
				continue
			var d_r: float = cand.distance_to(r.global_position)
			if d_r < dist_min_rival:
				dist_min_rival = d_r
		
		# Evitar amontonarse con otros compañeros
		var dist_min_comp: float = 99.0
		var grupo_amigos: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
		for n_c: Node in get_tree().get_nodes_in_group(grupo_amigos):
			var c: Jugador3D = n_c as Jugador3D
			if c == null or c == self or c.posicion_tactica == "PORTERO":
				continue
			var d_c: float = cand.distance_to(c.global_position)
			if d_c < dist_min_comp:
				dist_min_comp = d_c
		
		var bonus_intencion: float = -abs(z_cand - z_intencion) * 0.25
		var puntaje_espacio: float = dist_min_rival * 1.4 + minf(dist_min_comp, 4.5) * 0.8 + bonus_intencion
		if puntaje_espacio > mejor_puntaje_espacio:
			mejor_puntaje_espacio = puntaje_espacio
			mejor_punto = cand
	
	return mejor_punto


# ==============================================================================
# 4. IA PREDICTIVA DE PASES FILTRADOS (CONOS DE PASE ENTRE LÍNEAS)
# ==============================================================================

## Pase al hueco entre líneas estilo FC Mobile / eFootball:
## 1) Proyecta P_llegada = P_companero + (v_companero * t_trayectoria).
## 2) Lanza múltiples rayos de colisión (PhysicsRayQueryParameters3D) hacia posiciones candidatas en el tercio ofensivo.
## 3) Descarta trayectorias que intersecten con las áreas de intercepción de defensores rivales.
## 4) Ejecuta un impulso físico limpio (apply_central_impulse) con desaceleración orgánica de rodadura, sin frenazos artificiales.
func ejecutar_pase_hueco(potencia: float = 0.5, tipo_hueco: int = TipoHueco.FILTRADO_RASO, sin_windup: bool = false) -> void:
	var gestor_bloqueo: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor_bloqueo != null:
		if ("esperando_pitazo_arbitro" in gestor_bloqueo and gestor_bloqueo.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor_bloqueo and gestor_bloqueo._en_cinematica_falta):
			return
	if _es_doble_penalti_en_ejecucion():
		if equipo == Equipo.LOCAL:
			_emitir_anuncio_hud("¡DOBLE PENALTI! OBLIGATORIO REMATE DIRECTO A PORTERÍA")
		ejecutar_tiro(maxf(potencia, 0.72), TipoTiro.NORMAL, true)
		return

	var b_saque: Balon3D = _obtener_balon_juego()
	var es_saque: bool = (b_saque != null and (b_saque.sacador_autorizado == self or _en_posicion_saque))
	if es_saque:
		_balon_referencia = b_saque
		tiene_posesion = true
		_en_posicion_saque = false
	elif _en_posicion_saque and not tiene_posesion:
		if b_saque != null:
			tomar_posesion(b_saque)
	if not tiene_posesion or _balon_referencia == null:
		return

	if not sin_windup and _t_windup_accion <= 0.0 and not es_saque and not tiene_balon_en_manos and tipo_hueco == TipoHueco.IMPRESIONANTE and posicion_tactica != "PORTERO":
		_iniciar_windup_accion("HUECO", potencia, tipo_hueco, 0.22, true)
		return
	
	var era_saque_mano: bool = tiene_balon_en_manos
	var es_pase_pie_campo: bool = (not era_saque_mano and posicion_tactica != "PORTERO")
	var era_controlado_local: bool = (equipo == Equipo.LOCAL and es_controlado and posicion_tactica != "PORTERO")
	var dir_intencion_joystick: Vector3 = _direccion_deseada
	var avance_ofensivo: Vector3 = Vector3(1.0, 0.0, 0.0) if equipo == Equipo.LOCAL else Vector3(-1.0, 0.0, 0.0)
	
	var dir_por_defecto: Vector3 = -global_transform.basis.z.normalized()
	if posicion_tactica == "PORTERO":
		dir_por_defecto = avance_ofensivo
	
	var dir_busqueda: Vector3 = _direccion_deseada if _direccion_deseada.length_squared() > 0.01 else dir_por_defecto
	if posicion_tactica != "PORTERO" and dir_busqueda.normalized().dot(avance_ofensivo) < -0.50:
		var comp_atras: Jugador3D = _buscar_mejor_receptor(dir_busqueda, potencia)
		if comp_atras != null and comp_atras.posicion_tactica == "PORTERO":
			var tipo_atras: int = TipoPase.ELEVADO if tipo_hueco == TipoHueco.FILTRADO_ELEVADO else (TipoPase.IMPRESIONANTE if tipo_hueco == TipoHueco.IMPRESIONANTE else TipoPase.RASO)
			ejecutar_pase(potencia, tipo_atras, true)
			return

	var pos_origen: Vector3 = global_position + Vector3(0.0, 0.25, 0.0) if era_saque_mano else _balon_referencia.global_position
	if era_saque_mano:
		_balon_referencia.global_position = pos_origen
	var companero: Jugador3D = _buscar_mejor_receptor_hueco(pos_origen, dir_busqueda, potencia)
	
	var presion: float = calcular_presion_rival()
	var stat_vis: float = gk_saque if era_saque_mano else vision
	var f_vis: float = factor_stat(stat_vis)
	var error_total_rad: float = (1.0 - f_vis) * 0.08 + (presion * 0.08)
	if tiene_rasgo("Pase al Primer Toque") or tiene_rasgo("Pase magistral"):
		error_total_rad *= 0.85
	if tipo_hueco == TipoHueco.IMPRESIONANTE:
		error_total_rad *= 0.55
	var desvio_angulo: float = randf_range(-error_total_rad, error_total_rad)
	
	if companero != null and companero.posicion_tactica != "PORTERO":
		# Un pase al hueco se resuelve mediante carrera a p_destino_real,
		# no mediante el bloqueo de recepción asistida hacia el balón.
		_balon_referencia.receptor_destino = null
		
		var dist_inicial: float = pos_origen.distance_to(companero.global_position)
		var vel_crucero_base: float = _calcular_velocidad_pase_hueco(potencia)
		var t_est_ini: float = clampf((dist_inicial / maxf(4.0, vel_crucero_base)) + 0.12 + clampf(potencia, 0.0, 1.0) * 0.18, 0.28, 1.05)
		
		# Calcular el punto óptimo mediante Conos de Pase y múltiples PhysicsRayQueryParameters3D
		var p_destino: Vector3 = _calcular_mejor_punto_hueco_conos(pos_origen, companero, t_est_ini, dir_busqueda, potencia)
		
		var vector_hacia_hueco: Vector3 = p_destino - pos_origen
		vector_hacia_hueco.y = 0.0
		var dist_hueco: float = vector_hacia_hueco.length()
		var dir_hueco: Vector3 = vector_hacia_hueco.rotated(Vector3.UP, desvio_angulo).normalized() if dist_hueco > 0.1 else avance_ofensivo
		var p_destino_real: Vector3 = Vector3(pos_origen.x, 0.0, pos_origen.z) + dir_hueco * maxf(dist_hueco, 1.5)
		p_destino_real.x = clampf(p_destino_real.x, -18.0, 18.0)
		p_destino_real.z = clampf(p_destino_real.z, -9.0, 9.0)
		var vec_real_hueco: Vector3 = p_destino_real - Vector3(pos_origen.x, 0.0, pos_origen.z)
		vec_real_hueco.y = 0.0
		dist_hueco = maxf(1.0, vec_real_hueco.length())
		dir_hueco = vec_real_hueco / dist_hueco
		
		if not era_saque_mano and dir_hueco.length_squared() > 0.01:
			rotation.y = atan2(-dir_hueco.x, -dir_hueco.z)
		
		# Salida tensa en primer tramo y asentamiento por debajo del sprint del receptor en el segundo tramo
		var factor_dist_vel: float = clampf(0.84 + (dist_hueco / 18.0) * 0.26, 0.84, 1.12)
		var vel_crucero_hueco: float = clampf(vel_crucero_base * factor_dist_vel, 11.5, 27.5)
		if era_saque_mano:
			vel_crucero_hueco = clampf(vel_crucero_hueco * 0.84, 9.5, 19.5)
		elif tipo_hueco == TipoHueco.IMPRESIONANTE:
			vel_crucero_hueco = clampf(vel_crucero_hueco * 1.24, 16.5, 31.0)
		
		var vel_sprint_rec: float = companero.obtener_velocidad_sprint_max()
		var vel_asentamiento: float = clampf(vel_sprint_rec * lerpf(0.50, 0.65, clampf(potencia, 0.0, 1.0)), 2.8, 4.5)
		if tipo_hueco == TipoHueco.IMPRESIONANTE:
			vel_asentamiento = clampf(vel_asentamiento * 1.12, 3.2, 5.0)
		
		var fuerza: float = _balon_referencia.calcular_impulso_rodado(dist_hueco * 0.46, vel_crucero_hueco)
		var t_llegada_real: float = _estimar_tiempo_llegada_hueco(dist_hueco, vel_crucero_hueco, vel_asentamiento)
		
		_en_posicion_saque = false
		if era_saque_mano:
			_t_anim_saque_mano = 0.38
			_estado = EstadoJugador.SAQUE_MANO
		else:
			_t_anim_patada = 0.26
		
		soltar_posesion()
		_t_bloqueo_recaptura = 1.0
		if control_balon_area:
			control_balon_area.set_deferred("monitoring", false)
		_balon_referencia.registrar_pasador(self, 1.0)
		if tipo_hueco == TipoHueco.FILTRADO_ELEVADO and not era_saque_mano:
			var vy_h_elev: float = lerpf(5.45, 6.75, clampf(potencia, 0.0, 1.0))
			var t_vuelo_h: float = (2.0 * vy_h_elev) / 9.8
			var vel_horiz_h: float = clampf(dist_hueco / maxf(0.4, t_vuelo_h), 7.5, 16.5)
			var cam_h: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
			var imp_h_elev: Vector3 = dir_hueco * (vel_horiz_h * _balon_referencia.mass) + Vector3(0.0, vy_h_elev * _balon_referencia.mass, 0.0)
			_balon_referencia.liberar_cucharita(imp_h_elev, cam_h, int(equipo), es_pase_pie_campo, self)
			_balon_referencia._en_pase_hueco = true
			_balon_referencia._pos_origen_hueco = pos_origen
			_balon_referencia._punto_objetivo_hueco = p_destino_real
			_balon_referencia._vel_asentamiento_hueco = vel_asentamiento
			_balon_referencia._tiempo_pase_hueco = 0.0
			t_llegada_real = maxf(t_llegada_real, t_vuelo_h)
			if equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE AL HUECO ELEVADO!")
		else:
			_balon_referencia.liberar_al_hueco(dir_hueco * fuerza + Vector3(0.0, 0.08, 0.0), p_destino_real, int(equipo), es_pase_pie_campo, self, vel_asentamiento)
			if tipo_hueco == TipoHueco.IMPRESIONANTE and equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE AL HUECO IMPRESIONANTE!")
		if era_saque_mano:
			_balon_referencia.registrar_liberacion_manos_portero(int(equipo))
		_notificar_linea_accion_hud(
			"HUECO_IMPRESIONANTE" if tipo_hueco == TipoHueco.IMPRESIONANTE else "HUECO",
			Vector3(pos_origen.x, 0.14, pos_origen.z),
			Vector3(p_destino_real.x, 0.14, p_destino_real.z),
			companero,
			tipo_hueco == TipoHueco.FILTRADO_ELEVADO
		)
		
		# Si estábamos en saque de centro, notificar inmediatamente al gestor de partido
		var gestor_sc: Node = get_tree().get_first_node_in_group("gestor_partido")
		if gestor_sc and gestor_sc.has_method("notificar_toque_saque_centro"):
			gestor_sc.notificar_toque_saque_centro()
		
		# Activar "Pasa y Corre" automáticamente en Pase al Hueco Impresionante (en normal lo dispara TouchControls por flick)
		if era_controlado_local and tipo_hueco == TipoHueco.IMPRESIONANTE:
			iniciar_pasa_y_corre(dir_intencion_joystick, false)

		companero.correr_al_espacio(p_destino_real, maxf(t_llegada_real + 1.15, 2.10))

		if equipo == Equipo.LOCAL and es_controlado:
			_transferir_control_a(companero)
	else:
		_balon_referencia.receptor_destino = null
		var dir_base_manual: Vector3 = Vector3(dir_busqueda.x, 0.0, dir_busqueda.z)
		dir_base_manual = dir_base_manual.normalized() if dir_base_manual.length_squared() > 0.001 else avance_ofensivo
		var dir_manual: Vector3 = dir_base_manual.rotated(Vector3.UP, desvio_angulo).normalized()
		var p_espacio_manual: Vector3 = Vector3(pos_origen.x, 0.0, pos_origen.z) + dir_manual * lerpf(5.5, 13.5, clampf(potencia, 0.0, 1.0))
		p_espacio_manual.x = clampf(p_espacio_manual.x, -17.8, 17.8)
		p_espacio_manual.z = clampf(p_espacio_manual.z, -8.8, 8.8)
		var vec_manual: Vector3 = p_espacio_manual - Vector3(pos_origen.x, 0.0, pos_origen.z)
		vec_manual.y = 0.0
		var dist_manual: float = maxf(1.5, vec_manual.length())
		dir_manual = (vec_manual / dist_manual) if vec_manual.length_squared() > 0.01 else dir_base_manual
		if not era_saque_mano and dir_manual.length_squared() > 0.01:
			rotation.y = atan2(-dir_manual.x, -dir_manual.z)
		var vel_crucero_m: float = clampf(_calcular_velocidad_pase_hueco(potencia) * clampf(0.84 + (dist_manual / 18.0) * 0.26, 0.84, 1.12), 11.5, 27.5)
		if era_saque_mano:
			vel_crucero_m = clampf(vel_crucero_m * 0.84, 9.5, 19.5)
		elif tipo_hueco == TipoHueco.IMPRESIONANTE:
			vel_crucero_m = clampf(vel_crucero_m * 1.24, 16.5, 31.0)
		var vel_asent_m: float = 4.0 if tipo_hueco == TipoHueco.IMPRESIONANTE else 3.4
		var fuerza_m: float = _balon_referencia.calcular_impulso_rodado(dist_manual * 0.46, vel_crucero_m)
		var t_llegada_m: float = _estimar_tiempo_llegada_hueco(dist_manual, vel_crucero_m, vel_asent_m)
		_en_posicion_saque = false
		if era_saque_mano:
			_t_anim_saque_mano = 0.38
			_estado = EstadoJugador.SAQUE_MANO
		else:
			_t_anim_patada = 0.26
		soltar_posesion()
		_t_bloqueo_recaptura = 1.0
		if control_balon_area:
			control_balon_area.set_deferred("monitoring", false)
		_balon_referencia.registrar_pasador(self, 1.0)
		if tipo_hueco == TipoHueco.FILTRADO_ELEVADO and not era_saque_mano:
			var vy_m_elev: float = lerpf(5.45, 6.75, clampf(potencia, 0.0, 1.0))
			var t_vuelo_m: float = (2.0 * vy_m_elev) / 9.8
			var vel_horiz_m: float = clampf(dist_manual / maxf(0.4, t_vuelo_m), 7.5, 16.5)
			var cam_m: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
			var imp_m_elev: Vector3 = dir_manual * (vel_horiz_m * _balon_referencia.mass) + Vector3(0.0, vy_m_elev * _balon_referencia.mass, 0.0)
			_balon_referencia.liberar_cucharita(imp_m_elev, cam_m, int(equipo), es_pase_pie_campo, self)
			_balon_referencia._en_pase_hueco = true
			_balon_referencia._pos_origen_hueco = pos_origen
			_balon_referencia._punto_objetivo_hueco = p_espacio_manual
			_balon_referencia._vel_asentamiento_hueco = vel_asent_m
			_balon_referencia._tiempo_pase_hueco = 0.0
			t_llegada_m = maxf(t_llegada_m, t_vuelo_m)
			if equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE AL HUECO ELEVADO!")
		else:
			_balon_referencia.liberar_al_hueco(dir_manual * fuerza_m + Vector3(0.0, 0.08, 0.0), p_espacio_manual, int(equipo), es_pase_pie_campo, self, vel_asent_m)
			if tipo_hueco == TipoHueco.IMPRESIONANTE and equipo == Equipo.LOCAL:
				_emitir_anuncio_hud("¡PASE AL HUECO IMPRESIONANTE!")
		if era_saque_mano:
			_balon_referencia.registrar_liberacion_manos_portero(int(equipo))
		_notificar_linea_accion_hud(
			"HUECO_IMPRESIONANTE" if tipo_hueco == TipoHueco.IMPRESIONANTE else "HUECO",
			Vector3(pos_origen.x, 0.14, pos_origen.z),
			Vector3(p_espacio_manual.x, 0.14, p_espacio_manual.z),
			null,
			tipo_hueco == TipoHueco.FILTRADO_ELEVADO
		)
		var gestor_sc_m: Node = get_tree().get_first_node_in_group("gestor_partido")
		if gestor_sc_m and gestor_sc_m.has_method("notificar_toque_saque_centro"):
			gestor_sc_m.notificar_toque_saque_centro()
		if era_controlado_local and tipo_hueco == TipoHueco.IMPRESIONANTE:
			iniciar_pasa_y_corre(dir_intencion_joystick, false)
		if equipo == Equipo.LOCAL:
			var comp_m: Jugador3D = obtener_local_mas_cercano(p_espacio_manual, self)
			if comp_m != null and comp_m.global_position.distance_to(p_espacio_manual) < global_position.distance_to(p_espacio_manual) * 0.95:
				comp_m.correr_al_espacio(p_espacio_manual, maxf(t_llegada_m + 1.15, 2.10))
				if es_controlado:
					_transferir_control_a(comp_m)
			elif posicion_tactica == "PORTERO" and es_controlado:
				cambiar_a_mas_cercano_al_balon(false)


## Evalúa un abanico de Conos de Pase en el tercio ofensivo lanzando múltiples rayos PhysicsRayQueryParameters3D:
## 1) Proyecta delante del receptor combinando su carrera, la intención del joystick y la potencia.
## 2) Genera puntos candidatos calibrados a pista 40x20 m evitando entregar el balón al arquero rival.
## 3) Descarta trayectorias bloqueadas y compara tiempos de llegada frente a defensores y arquero.
func _calcular_mejor_punto_hueco_conos(origen: Vector3, companero: Jugador3D, t_trayectoria: float, dir_intencion: Vector3 = Vector3.ZERO, potencia_norm: float = 0.5) -> Vector3:
	var dir_ataque_x: float = 1.0 if equipo == Equipo.LOCAL else -1.0
	var avance_ofensivo: Vector3 = Vector3(dir_ataque_x, 0.0, 0.0)
	var pos_arco_rival: Vector3 = Vector3(18.5 * dir_ataque_x, 0.0, 0.0)
	var p_clamp: float = clampf(potencia_norm, 0.0, 1.0)
	
	# 1. Proyección cinemática del receptor combinada con intención del joystick y potencia
	var vel_sprint_comp: float = companero.obtener_velocidad_sprint_max()
	var v_comp_plana: Vector3 = Vector3(companero.velocity.x, 0.0, companero.velocity.z)
	var dir_carrera: Vector3 = avance_ofensivo
	if companero._t_desmarque_ofensivo > 0.0:
		var dm_vec: Vector3 = companero._objetivo_desmarque_ofensivo - companero.global_position
		dm_vec.y = 0.0
		if dm_vec.length_squared() > 0.09:
			dir_carrera = dm_vec.normalized()
	elif v_comp_plana.length() > 1.0:
		dir_carrera = (v_comp_plana.normalized() * 0.65 + avance_ofensivo * 0.35).normalized()

	var origen_xz: Vector3 = Vector3(origen.x, 0.0, origen.z)
	var comp_xz: Vector3 = Vector3(companero.global_position.x, 0.0, companero.global_position.z)
	var adelanto_base: float = lerpf(2.8, 6.8, p_clamp)
	var adelanto_cinematico: float = maxf(v_comp_plana.length(), vel_sprint_comp * 0.85) * t_trayectoria
	var avance_proy: float = lerpf(adelanto_base, clampf(adelanto_cinematico, 2.2, 7.2), 0.45)

	var dir_joy_limpia: Vector3 = Vector3(dir_intencion.x, 0.0, dir_intencion.z)
	var p_joy_directo: Vector3 = comp_xz + dir_carrera * avance_proy
	if dir_joy_limpia.length_squared() > 0.04:
		var u_joy: Vector3 = dir_joy_limpia.normalized()
		var proy_comp_rayo: float = (comp_xz - origen_xz).dot(u_joy)
		var dist_en_rayo: float = clampf(
			maxf(proy_comp_rayo + lerpf(1.8, 4.0, p_clamp), lerpf(4.8, 13.0, p_clamp)),
			2.5,
			17.5
		)
		var p_rayo_bruto: Vector3 = origen_xz + u_joy * dist_en_rayo
		p_rayo_bruto.x = clampf(p_rayo_bruto.x, -16.8, 16.8)
		p_rayo_bruto.z = clampf(p_rayo_bruto.z, -8.5, 8.5)
		var vec_comp_a_rayo: Vector3 = p_rayo_bruto - comp_xz
		vec_comp_a_rayo.y = 0.0
		if vec_comp_a_rayo.length_squared() > 0.16:
			var dir_hacia_rayo: Vector3 = vec_comp_a_rayo.normalized()
			if u_joy.dot(avance_ofensivo) > -0.25:
				dir_carrera = (dir_carrera * 0.55 + dir_hacia_rayo * 0.45).normalized()
			else:
				dir_carrera = dir_hacia_rayo
			p_joy_directo = comp_xz + dir_hacia_rayo * minf(vec_comp_a_rayo.length(), avance_proy * 1.15)

	var p_llegada: Vector3 = comp_xz + dir_carrera * avance_proy
	p_llegada.x = clampf(p_llegada.x, -16.8, 16.8)
	p_llegada.z = clampf(p_llegada.z, -8.5, 8.5)
	p_llegada.y = 0.0

	# 2. Abanico equilibrado de candidatos en cancha 40x20 m
	var hacia_arco_desde_llegada: Vector3 = pos_arco_rival - p_llegada
	hacia_arco_desde_llegada.y = 0.0
	var dir_1v1: Vector3 = hacia_arco_desde_llegada.normalized() if hacia_arco_desde_llegada.length() > 0.1 else avance_ofensivo
	var perp_carrera: Vector3 = Vector3(-dir_carrera.z, 0.0, dir_carrera.x).normalized()
	var p_opcion_corta: Vector3 = comp_xz + dir_carrera * (avance_proy * 0.72)
	
	var candidatos: Array[Vector3] = [
		p_llegada,
		p_opcion_corta,
		p_llegada + dir_1v1 * lerpf(0.9, 1.8, p_clamp),
		companero.global_position + dir_1v1.rotated(Vector3.UP, 0.34) * avance_proy,
		companero.global_position + dir_1v1.rotated(Vector3.UP, -0.34) * avance_proy,
		p_llegada + perp_carrera * 1.65,
		p_llegada - perp_carrera * 1.65,
		p_joy_directo
	]
	
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var grupo_rivales: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	var rivales: Array[Node] = get_tree().get_nodes_in_group(grupo_rivales)
	var rids_excluidos: Array[RID] = [get_rid(), companero.get_rid()]
	
	var mejor_candidato: Vector3 = p_llegada
	var mejor_puntaje: float = -9999.0
	
	for cand_raw: Vector3 in candidatos:
		var cand: Vector3 = Vector3(
			clampf(cand_raw.x, -16.8, 16.8),
			0.0,
			clampf(cand_raw.z, -8.5, 8.5)
		)
		var vec_trayectoria: Vector3 = cand - origen
		vec_trayectoria.y = 0.0
		var dist_tray: float = vec_trayectoria.length()
		if dist_tray < 1.2:
			continue
		
		var u_tray: Vector3 = vec_trayectoria / dist_tray
		var normal_lat: Vector3 = Vector3(-u_tray.z, 0.0, u_tray.x)
		var trayectoria_bloqueada: bool = false
		
		# A. Lanzar rayos de colisión (central + márgenes laterales del cono) con PhysicsRayQueryParameters3D
		if space_state != null:
			var offsets_cono: Array[float] = [0.0, -0.42, 0.42]
			for off_lat: float in offsets_cono:
				var despl: Vector3 = normal_lat * off_lat + Vector3(0.0, 0.5, 0.0)
				var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
					origen + despl,
					cand + despl,
					2 # Capa 2: Jugadores
				)
				query.exclude = rids_excluidos
				var hit: Dictionary = space_state.intersect_ray(query)
				if not hit.is_empty() and hit.get("collider") is Jugador3D:
					var col_jug: Jugador3D = hit.get("collider") as Jugador3D
					if col_jug.equipo != equipo and col_jug.posicion_tactica != "PORTERO":
						trayectoria_bloqueada = true
						break
		
		# B. Verificar intersección con carril de defensores rivales y comparar tiempos de llegada (incluyendo PORTERO)
		var dist_carrera_comp: float = companero.global_position.distance_to(cand)
		var t_comp: float = dist_carrera_comp / maxf(4.5, vel_sprint_comp)
		var min_holgura_defensor: float = 99.0
		var penalizacion_rival: float = 0.0
		for n: Node in rivales:
			var def_rival: Jugador3D = n as Jugador3D
			if def_rival == null or def_rival.esta_expulsado:
				continue
			if def_rival.posicion_tactica == "PORTERO":
				if absf(cand.x) > 13.6 and absf(cand.z) < 4.4:
					var t_gk: float = def_rival.global_position.distance_to(cand) / 6.2
					if t_gk < t_comp + 0.12:
						penalizacion_rival += 32.0
				continue
			var vec_def: Vector3 = def_rival.global_position - origen
			vec_def.y = 0.0
			var proyeccion_long: float = vec_def.dot(u_tray)
			if proyeccion_long > 0.2 and proyeccion_long < dist_tray + 1.2:
				var punto_mas_cercano: Vector3 = origen + u_tray * clampf(proyeccion_long, 0.0, dist_tray)
				var dist_a_linea: float = Vector2(def_rival.global_position.x - punto_mas_cercano.x, def_rival.global_position.z - punto_mas_cercano.z).length()
				if dist_a_linea < 1.35:
					trayectoria_bloqueada = true
				if dist_a_linea < min_holgura_defensor:
					min_holgura_defensor = dist_a_linea
			var t_rival: float = def_rival.global_position.distance_to(cand) / maxf(4.5, def_rival.obtener_velocidad_sprint_max())
			if t_rival < t_comp - 0.08:
				penalizacion_rival += clampf((t_comp - t_rival) * 18.0, 2.0, 14.0)
		
		# C. Puntuar el punto candidato equilibrando limpieza del carril, fidelidad y llegada antes que rivales
		var dist_al_arco_rival: float = cand.distance_to(pos_arco_rival)
		var penalizacion_bloqueo: float = -45.0 if trayectoria_bloqueada else 0.0
		var bonus_zona_1v1: float = clampf((16.0 - dist_al_arco_rival) * 0.45, 0.0, 6.5)
		var bonus_angulo_remate: float = clampf(3.5 - absf(cand.z) * 0.35, 0.0, 3.5)
		var fidelidad_llegada: float = -cand.distance_to(p_llegada) * 1.15
		var penalizacion_lejos_comp: float = -maxf(0.0, dist_carrera_comp - 7.5) * 2.0
		
		var puntaje: float = penalizacion_bloqueo - penalizacion_rival + minf(min_holgura_defensor, 5.0) * 2.4 + bonus_zona_1v1 + bonus_angulo_remate + fidelidad_llegada + penalizacion_lejos_comp
		if puntaje > mejor_puntaje:
			mejor_puntaje = puntaje
			mejor_candidato = cand
	
	return mejor_candidato


## Barrida defensiva deslizante para robar el balón
func ejecutar_barrida() -> void:
	var gestor_bloqueo: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor_bloqueo != null:
		if ("esperando_pitazo_arbitro" in gestor_bloqueo and gestor_bloqueo.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor_bloqueo and gestor_bloqueo._en_cinematica_falta):
			return

	if _congelado or _en_barrida or tiene_posesion or _t_aturdimiento > 0.0 or _en_posicion_saque:
		return
	
	_en_barrida = true
	_tiempo_barrida = 0.35
	_barrida_toco_balon = false
	var dir_barrida: Vector3 = _direccion_deseada if _direccion_deseada.length_squared() > 0.01 else -global_transform.basis.z.normalized()
	velocity = dir_barrida * 9.2
	
	_emitir_anuncio_hud("¡ENTRADA!")
	if _chequear_impacto_barrida():
		_barrida_toco_balon = true


func _chequear_impacto_barrida() -> bool:
	var balon: Balon3D = _obtener_balon_juego()
	if balon == null or not is_instance_valid(balon):
		return false
	
	var dist_balon: float = global_position.distance_to(balon.global_position)
	var radio_limpio: float = lerpf(0.65, 1.15, factor_stat(entrada))
	if tiene_rasgo("Entrada Limpia"):
		radio_limpio *= 1.12
	var radio_max_barrida: float = radio_limpio * 1.38
	
	if dist_balon < radio_max_barrida:
		if balon.esta_siendo_conducido() and balon.portador_actual != self:
			var portador: Jugador3D = balon.portador_actual as Jugador3D
			if portador and portador.equipo != equipo:
				if portador.puede_ser_robado() and puede_tomar_balon():
					portador.soltar_posesion()
					portador._t_bloqueo_recaptura = t_bloqueo_recaptura
					var prob_retencion: float = lerpf(0.55, 0.85, factor_stat(control_balon))
					if randf() < prob_retencion:
						tomar_posesion(balon)
					else:
						var dir_despeje: Vector3 = -global_transform.basis.z.normalized() * 9.0 + Vector3(0, 1.2, 0)
						balon.liberar(dir_despeje, int(equipo))
					return true
		elif not balon.esta_siendo_conducido():
			if puede_tomar_balon():
				tomar_posesion(balon)
				return true
			else:
				var dir_despeje: Vector3 = -global_transform.basis.z.normalized() * 9.0 + Vector3(0, 1.2, 0)
				balon.liberar(dir_despeje, int(equipo))
				return true
	return false


## Detecta si una barrida sin tocar balón impacta contra un rival (Falta acumulable de Futsal)
func _chequear_falta_barrida() -> bool:
	var grupo_rivales: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	var rivales: Array[Node] = get_tree().get_nodes_in_group(grupo_rivales)
	
	var prob_falta: float = lerpf(0.65, 0.12, factor_stat(entrada))
	if tiene_rasgo("Entrada Limpia"):
		prob_falta *= 0.70
	
	for n: Node in rivales:
		var rival: Jugador3D = n as Jugador3D
		if rival == null or rival.posicion_tactica == "PORTERO" or rival.esta_expulsado:
			continue
		var dist: float = global_position.distance_to(rival.global_position)
		if dist < 1.3:
			if randf() < prob_falta:
				_barrida_toco_balon = false
				_barrida_cometio_falta = true
				_en_barrida = false
				_tiempo_barrida = 0.0
				_t_aturdimiento = t_cooldown_barrida_fallida
				rival._t_aturdimiento = 0.5
				rival._cooldown_falta_contacto = 1.5
				if rival.tiene_posesion:
					rival.soltar_posesion()
				_notificar_falta_arbitro(self, rival.global_position, rival, true)
				return true
	return false


## Evalúa contacto físico de choque o carga a velocidad alta contra el portador del balón rival
func _chequear_contacto_fisico_falta() -> void:
	if esta_expulsado or tiene_posesion or _en_barrida or _cooldown_falta_contacto > 0.0 or _congelado or _t_aturdimiento > 0.0 or _t_bloqueo_recaptura > 0.0:
		return
	if velocity.length() < 2.8:
		return
	
	for i: int in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col == null:
			continue
		var collider: Object = col.get_collider()
		if collider is Jugador3D and collider != self:
			var rival: Jugador3D = collider as Jugador3D
			if rival and rival.equipo != equipo and not rival.esta_expulsado and not rival._en_barrida:
				# Si el rival es el portador del balón, nosotros (defensor en carrera agresiva) somos el infractor
				if rival.tiene_posesion:
					if rival.posicion_tactica == "PORTERO" and (rival.tiene_balon_en_manos or rival._estado == EstadoJugador.SAQUE_MANO):
						_cooldown_falta_contacto = 1.5
						rival._cooldown_falta_contacto = 1.5
						var gestor_obs: GestorPartido = get_tree().get_first_node_in_group("gestor_partido") as GestorPartido
						if gestor_obs != null:
							gestor_obs.registrar_falta_indirecta(int(equipo), global_position, "¡OBSTRUCCIÓN AL SAQUE DEL PORTERO! TIRO LIBRE INDIRECTO")
						break
					_cooldown_falta_contacto = 1.5
					rival._cooldown_falta_contacto = 1.5
					rival._t_aturdimiento = 0.35
					rival.soltar_posesion()
					_notificar_falta_arbitro(self, rival.global_position, rival, false)
					break


## Notifica al GestorPartido una falta cometida para evaluación de severidad, tarjetas y reanudación
func _notificar_falta_arbitro(infractor: Jugador3D, pos_falta: Vector3, poseedor: Jugador3D = null, es_barrida: bool = false) -> void:
	var gestor: GestorPartido = get_tree().get_first_node_in_group("gestor_partido") as GestorPartido
	if gestor == null and get_parent() != null:
		gestor = get_parent().get_node_or_null("GestorPartido") as GestorPartido
	if gestor != null and gestor.has_method("registrar_falta"):
		gestor.registrar_falta(int(infractor.equipo), pos_falta, infractor, poseedor, es_barrida)


## Ejecuta la sanción de expulsión de la pista (FIFA/IFAB Law 12):
## Retira al futbolista sancionado de la pista, oculta su modelo, anula físicas y colisiones,
## y transfiere inmediatamente el mando táctil a un compañero si era el jugador controlado.
func expulsar_jugador() -> void:
	esta_expulsado = true
	visible = false
	set_physics_process(false)
	set_process(false)
	
	if tiene_posesion:
		soltar_posesion()
	
	for child: Node in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true
	if control_balon_area != null:
		control_balon_area.monitoring = false
		control_balon_area.monitorable = false
	
	for hitbox: Area3D in [area_manos, area_pecho, area_piernas, area_cabeza]:
		if hitbox and is_instance_valid(hitbox):
			hitbox.monitoring = false
			hitbox.monitorable = false
	
	var pos_fuera: Vector3 = Vector3(-12.0 if equipo == Equipo.LOCAL else 12.0, 0.0, -11.5)
	global_position = pos_fuera
	velocity = Vector3.ZERO
	
	if is_in_group("jugadores_futsal"):
		remove_from_group("jugadores_futsal")
	var grupo_eq: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
	if is_in_group(grupo_eq):
		remove_from_group(grupo_eq)
	if is_in_group("jugador_activo"):
		remove_from_group("jugador_activo")
	
	if es_controlado:
		es_controlado = false
		_transferir_control_tras_expulsion()


func _transferir_control_tras_expulsion() -> void:
	var grupo_eq: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
	var companeros: Array[Node] = get_tree().get_nodes_in_group(grupo_eq)
	for n: Node in companeros:
		var comp: Jugador3D = n as Jugador3D
		if comp and comp != self and not comp.esta_expulsado and comp.posicion_tactica != "PORTERO":
			comp.es_controlado = true
			comp.add_to_group("jugador_activo")
			var hud: Node = get_tree().get_first_node_in_group("hud_partido")
			if hud and hud.has_method("_actualizar_ficha_jugador_activo"):
				hud.call("_actualizar_ficha_jugador_activo")
			return
	for n: Node in companeros:
		var comp_resto: Jugador3D = n as Jugador3D
		if comp_resto and comp_resto != self and not comp_resto.esta_expulsado:
			comp_resto.es_controlado = true
			comp_resto.add_to_group("jugador_activo")
			return


## Modifica el sesgo de LOD en todas las mallas del jugador para máximo detalle geométrico (LOD 0) en cinemáticas cortas
func establecer_lod_bias(bias: float) -> void:
	if visual == null:
		return
	var valor_bias: float = 128.0 if bias <= 0.05 else bias
	var mallas: Array[Node] = visual.find_children("*", "MeshInstance3D", true, false)
	for m: Node in mallas:
		var mi: MeshInstance3D = m as MeshInstance3D
		if mi and is_instance_valid(mi):
			mi.lod_bias = valor_bias


## Reacción procedural ante una amonestación (tarjeta amarilla o roja) encarando al árbitro
func reaccionar_amonestacion(_tipo_tarjeta: String, pos_arbitro: Vector3) -> void:
	velocity = Vector3.ZERO
	_en_barrida = false
	_tiempo_barrida = 0.0
	_t_aturdimiento = 0.0
	en_pose_barrera = false
	if visual:
		visual.rotation = Vector3.ZERO
		visual.position = Vector3.ZERO
	
	var dir_hacia_arbitro: Vector3 = pos_arbitro - global_position
	dir_hacia_arbitro.y = 0.0
	if dir_hacia_arbitro.length_squared() > 0.01:
		rotation.y = atan2(-dir_hacia_arbitro.x, -dir_hacia_arbitro.z)
	
	if esqueleto_humanoide != null:
		if _idx_head >= 0:
			_aplicar_rotacion_hueso(_idx_head, _rest_head, 0.18, 0.0, 0.0)
		if _idx_spine1 >= 0:
			_aplicar_rotacion_hueso(_idx_spine1, _rest_spine1, 0.10, 0.0, 0.0)


## Cambia al defensor más cercano al balón o mejor posicionado en la trayectoria de pase/avance rival
func cambiar_a_mas_cercano_al_balon(mostrar_anuncio: bool = true) -> void:
	if equipo != Equipo.LOCAL:
		return
	
	var balon: Balon3D = _obtener_balon_juego()
	var pos_ref: Vector3 = balon.global_position if balon else global_position
	if balon and not balon.esta_siendo_conducido() and balon.linear_velocity.length() > 2.5:
		# Si el balón viaja en un pase, proyectar hacia su trayectoria para elegir al receptor/interceptor ideal
		pos_ref += Vector3(balon.linear_velocity.x, 0.0, balon.linear_velocity.z) * 0.28
	
	var mas_cercano: Jugador3D = obtener_local_mas_cercano(pos_ref, self)
	
	if mas_cercano != null:
		_transferir_control_a(mas_cercano)
		if mostrar_anuncio:
			_emitir_anuncio_hud("CAMBIO DE JUGADOR")


## Ordena presión únicamente al compañero IA más cercano al balón (PRESIÓN 2° DEF)
func ordenar_presion_equipo() -> void:
	var balon: Balon3D = _obtener_balon_juego()
	var pos_ref: Vector3 = balon.global_position if balon else global_position
	var locales: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	var mas_cercano: Jugador3D = null
	var min_d: float = 999.0
	
	for n: Node in locales:
		var jug: Jugador3D = n as Jugador3D
		if jug and not jug.es_controlado and jug.posicion_tactica != "PORTERO":
			jug._orden_presion_equipo = false
			var d: float = jug.global_position.distance_to(pos_ref)
			if d < min_d:
				min_d = d
				mas_cercano = jug
	
	if mas_cercano != null:
		mas_cercano._orden_presion_equipo = true
	_emitir_anuncio_hud("¡PRESIÓN 2° DEFENSOR!")


## Cancela la orden de presión secundaria (Swipe Down en BotonSprint en defensa)
func cancelar_presion_equipo() -> void:
	var locales: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	for n: Node in locales:
		var jug: Jugador3D = n as Jugador3D
		if jug != null and is_instance_valid(jug):
			jug._orden_presion_equipo = false
	_emitir_anuncio_hud("PRESIÓN CANCELADA")


## Cambio manual direccional de jugador al deslizar el botón CAMBIAR hacia un compañero en pantalla
func cambiar_jugador_direccional(dir_pantalla: Vector2) -> void:
	if equipo != Equipo.LOCAL or dir_pantalla.length_squared() < 0.04:
		cambiar_a_mas_cercano_al_balon(true)
		return
	var dir_campo: Vector3 = Vector3(dir_pantalla.x, 0.0, dir_pantalla.y).normalized()
	var balon: Balon3D = _obtener_balon_juego()
	var pos_balon: Vector3 = balon.global_position if (balon != null and is_instance_valid(balon)) else global_position
	var mejor: Jugador3D = null
	var mejor_puntaje: float = -999.0
	for n: Node in get_tree().get_nodes_in_group("equipo_local"):
		var comp: Jugador3D = n as Jugador3D
		if comp == null or comp == self or comp.esta_expulsado or comp.posicion_tactica == "PORTERO":
			continue
		var v_comp: Vector3 = comp.global_position - global_position
		v_comp.y = 0.0
		var dist_comp: float = v_comp.length()
		if dist_comp < 0.45:
			continue
		var dot_dir: float = dir_campo.dot(v_comp / dist_comp)
		if dot_dir < 0.20:
			continue
		var dist_balon: float = comp.global_position.distance_to(pos_balon)
		var puntaje: float = dot_dir * 3.0 - dist_comp * 0.14 - dist_balon * 0.06
		if puntaje > mejor_puntaje:
			mejor_puntaje = puntaje
			mejor = comp
	if mejor != null:
		_transferir_control_a(mejor)
		_emitir_anuncio_hud("CAMBIO DIRECCIONAL")
	else:
		cambiar_a_mas_cercano_al_balon(true)


func calcular_presion_rival() -> float:
	var rivales_grupo: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	var rivales: Array[Node] = get_tree().get_nodes_in_group(rivales_grupo)
	var presion_acumulada: float = 0.0
	
	for n: Node in rivales:
		var rival: Jugador3D = n as Jugador3D
		if rival and rival.posicion_tactica != "PORTERO":
			var dist: float = global_position.distance_to(rival.global_position)
			if dist < 2.8:
				var vector_rival: Vector3 = (rival.global_position - global_position).normalized()
				var alineacion_presion: float = maxf(0.0, -global_transform.basis.z.dot(vector_rival))
				presion_acumulada += ((2.8 - dist) / 2.8) * (0.6 + alineacion_presion * 0.4)
	
	return clampf(presion_acumulada, 0.0, 1.0)


func _buscar_mejor_receptor(direccion: Vector3, potencia_norm: float = 0.5) -> Jugador3D:
	var grupo_amigos: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
	var companeros: Array[Node] = get_tree().get_nodes_in_group(grupo_amigos)
	
	var dir_norm_input: Vector3 = direccion.normalized() if direccion.length_squared() > 0.001 else Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var apunta_atras_al_arquero: bool = (equipo == Equipo.LOCAL and dir_norm_input.x < -0.45) or (equipo == Equipo.VISITANTE and dir_norm_input.x > 0.45)
	
	var mejor: Jugador3D = null
	var mejor_puntuacion: float = -999.0
	var fallback_campo: Jugador3D = null
	var mejor_puntaje_fallback: float = -999.0
	
	for nodo: Node in companeros:
		if nodo == self or not (nodo is Jugador3D):
			continue
		var jug: Jugador3D = nodo as Jugador3D
		if jug.esta_expulsado:
			continue
		
		var vector_hacia: Vector3 = (jug.global_position - global_position)
		vector_hacia.y = 0.0
		var dist: float = vector_hacia.length()
		if dist < 0.8 or dist > 34.0:
			continue
		
		var dir_normalizada: Vector3 = vector_hacia.normalized()
		var similitud_angulo: float = dir_norm_input.dot(dir_normalizada)
		
		# El portero solo es elegible si un jugador de campo apunta claramente hacia su propio arco
		if jug.posicion_tactica == "PORTERO":
			var bloquear_cesion_ia: bool = false
			if not es_controlado and _balon_referencia != null and is_instance_valid(_balon_referencia):
				var eq_gk_rec: int = int(jug.equipo)
				var gk_en_propia: bool = (eq_gk_rec == 0 and jug.global_position.x < 0.0) or (eq_gk_rec == 1 and jug.global_position.x > 0.0)
				if gk_en_propia and _balon_referencia.portero_ya_jugo_sin_rival[eq_gk_rec]:
					bloquear_cesion_ia = true
			if not bloquear_cesion_ia and posicion_tactica != "PORTERO" and apunta_atras_al_arquero and similitud_angulo > 0.55:
				var puntaje_arq: float = similitud_angulo * 2.2 - (dist * 0.025)
				if puntaje_arq > mejor_puntuacion:
					mejor_puntuacion = puntaje_arq
					mejor = jug
			continue
		
		var presion_comp: float = jug.calcular_presion_rival()
		var bonus_desmarque: float = (1.0 - presion_comp) * 0.45
		var es_corredor_pared: bool = (jug._t_desmarque_ofensivo > 0.0)
		var bonus_pasa_y_corre: float = 0.35 if es_corredor_pared else 0.0
		var dist_ideal: float = lerpf(4.5, 16.5, clampf(potencia_norm, 0.0, 1.0))
		var peso_distancia: float = -absf(dist - dist_ideal) * 0.085
		var puntaje: float = similitud_angulo * 3.0 + peso_distancia + bonus_desmarque + bonus_pasa_y_corre + (vision_pase * 0.004)
		
		if puntaje > mejor_puntaje_fallback:
			mejor_puntaje_fallback = puntaje
			fallback_campo = jug
		
		var umbral_cono: float = 0.25 if es_corredor_pared else 0.40
		if similitud_angulo >= umbral_cono and puntaje > mejor_puntuacion:
			mejor_puntuacion = puntaje
			mejor = jug
	
	if mejor != null:
		return mejor
	if es_controlado:
		return null
	return fallback_campo


## Selecciona el mejor compañero para un pase al hueco proyectando hacia el espacio apuntado
func _buscar_mejor_receptor_hueco(origen: Vector3, direccion: Vector3, potencia_norm: float = 0.5) -> Jugador3D:
	var grupo_amigos: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
	var companeros: Array[Node] = get_tree().get_nodes_in_group(grupo_amigos)
	var avance_ofensivo: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var dir_norm_input: Vector3 = Vector3(direccion.x, 0.0, direccion.z)
	dir_norm_input = dir_norm_input.normalized() if dir_norm_input.length_squared() > 0.001 else avance_ofensivo
	var p_clamp: float = clampf(potencia_norm, 0.0, 1.0)
	var punto_apuntado: Vector3 = Vector3(origen.x, 0.0, origen.z) + dir_norm_input * lerpf(5.5, 15.0, p_clamp)
	punto_apuntado.x = clampf(punto_apuntado.x, -17.2, 17.2)
	punto_apuntado.z = clampf(punto_apuntado.z, -8.8, 8.8)

	var mejor: Jugador3D = null
	var mejor_puntuacion: float = -9999.0
	var fallback_campo: Jugador3D = null
	var mejor_puntaje_fallback: float = -9999.0

	for nodo: Node in companeros:
		if nodo == self or not (nodo is Jugador3D):
			continue
		var jug: Jugador3D = nodo as Jugador3D
		if jug.esta_expulsado or jug.posicion_tactica == "PORTERO":
			continue

		var vector_hacia: Vector3 = jug.global_position - origen
		vector_hacia.y = 0.0
		var dist: float = vector_hacia.length()
		if dist < 0.8 or dist > 34.0:
			continue

		var dir_actual: Vector3 = vector_hacia / dist
		var sim_actual: float = dir_norm_input.dot(dir_actual)

		var vel_jug_xz: Vector3 = Vector3(jug.velocity.x, 0.0, jug.velocity.z)
		var dir_run_jug: Vector3 = vel_jug_xz.normalized() if vel_jug_xz.length() > 1.0 else avance_ofensivo
		if jug._t_desmarque_ofensivo > 0.0:
			var vec_dm: Vector3 = jug._objetivo_desmarque_ofensivo - jug.global_position
			vec_dm.y = 0.0
			if vec_dm.length_squared() > 0.25:
				dir_run_jug = vec_dm.normalized()
		var pos_proy: Vector3 = jug.global_position + dir_run_jug * lerpf(3.0, 6.4, p_clamp)
		pos_proy.x = clampf(pos_proy.x, -17.2, 17.2)
		pos_proy.z = clampf(pos_proy.z, -8.8, 8.8)
		pos_proy.y = 0.0
		var vec_proy: Vector3 = pos_proy - Vector3(origen.x, 0.0, origen.z)
		vec_proy.y = 0.0
		var sim_proy: float = dir_norm_input.dot(vec_proy.normalized()) if vec_proy.length_squared() > 0.01 else sim_actual
		var sim_mejor: float = maxf(sim_actual, sim_proy * 0.96)

		var dist_comp_a_espacio: float = minf(
			Vector3(jug.global_position.x, 0.0, jug.global_position.z).distance_to(punto_apuntado),
			pos_proy.distance_to(punto_apuntado)
		)
		var avance_norm: float = clampf(((jug.global_position.x - origen.x) * avance_ofensivo.x) / 14.0, 0.0, 1.0)
		var vec_jug_a_espacio: Vector3 = punto_apuntado - Vector3(jug.global_position.x, 0.0, jug.global_position.z)
		var bonus_espacio_delante: float = maxf(0.0, vec_jug_a_espacio.normalized().dot(avance_ofensivo)) * 0.25 if vec_jug_a_espacio.length_squared() > 0.04 else 0.0
		var bonus_profundidad: float = avance_norm * 0.30 + bonus_espacio_delante
		var presion_comp: float = jug.calcular_presion_rival()
		var bonus_desmarque: float = (1.0 - presion_comp) * 0.45
		var es_corredor_activo: bool = (jug._t_desmarque_ofensivo > 0.0)
		var bonus_pasa_y_corre: float = 0.55 if es_corredor_activo else 0.0
		var puntaje: float = sim_mejor * 3.4 - dist_comp_a_espacio * 0.14 + bonus_profundidad + bonus_desmarque + bonus_pasa_y_corre + (vision_pase * 0.004)

		if puntaje > mejor_puntaje_fallback:
			mejor_puntaje_fallback = puntaje
			fallback_campo = jug

		var umbral_cono: float = 0.22 if es_corredor_activo else 0.34
		if sim_mejor >= umbral_cono and (not es_controlado or dist_comp_a_espacio <= 16.5) and puntaje > mejor_puntuacion:
			mejor_puntuacion = puntaje
			mejor = jug

	if mejor != null:
		return mejor
	if es_controlado:
		return null
	return fallback_campo


func _transferir_control_a(nuevo_jugador: Jugador3D) -> void:
	if nuevo_jugador == null or nuevo_jugador == self:
		return
	nuevo_jugador._asignar_control_a_este_jugador()


# ==============================================================================
# INTELIGENCIA ARTIFICIAL TÁCTICA 5v5 (ZONAL 1-2-1 Y PORTERO DE FÚTSAL REAL)
# ==============================================================================

func _procesar_ia_tactica(delta: float) -> void:
	var nodo_balon: Balon3D = _obtener_balon_juego()
	if nodo_balon == null:
		_direccion_deseada = Vector3.ZERO
		return
	
	var pos_balon: Vector3 = nodo_balon.global_position
	
	# 0. Si este jugador está en pose de barrera, permanecer inmóvil
	if en_pose_barrera:
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false
		return
	
	# 0b. Si este jugador IA es el sacador autorizado en saque (banda, córner, meta, centro, doble penalti)
	if nodo_balon.sacador_autorizado == self or (_en_posicion_saque and tiene_posesion):
		_comportamiento_sacador_ia(pos_balon, nodo_balon)
		return
	
	# 1. IA PORTERO DE FÚTSAL
	if posicion_tactica == "PORTERO":
		_comportamiento_portero(delta, pos_balon, nodo_balon)
		return
	
	var portador: Jugador3D = nodo_balon.portador_actual as Jugador3D if nodo_balon.esta_siendo_conducido() else null
	var rival_tiene_balon: bool = portador != null and portador.equipo == Equipo.VISITANTE
	var local_tiene_balon: bool = portador != null and portador.equipo == Equipo.LOCAL
	
	var gestor_partido: Node = get_tree().get_first_node_in_group("gestor_partido")
	var en_entrenamiento: bool = (gestor_partido != null and ("modo_entrenamiento" in gestor_partido and gestor_partido.modo_entrenamiento))
	var es_ofensivo_cancha: bool = (GameManager != null and GameManager.modo_juego_actual == GameManager.ModoJuego.ENTRENAMIENTO_OFENSIVO)
	
	if en_entrenamiento or es_ofensivo_cancha:
		# En modo entrenamiento ofensivo, el equipo local NUNCA defiende ni repliega; conserva siempre la iniciativa de ataque
		local_tiene_balon = true
		rival_tiene_balon = false
	elif not rival_tiene_balon and not local_tiene_balon:
		if nodo_balon.sacador_autorizado != null:
			local_tiene_balon = (nodo_balon.sacador_autorizado.equipo == Equipo.LOCAL)
			rival_tiene_balon = (nodo_balon.sacador_autorizado.equipo == Equipo.VISITANTE)
		elif nodo_balon.ultimo_toque_equipo == 0:
			# Balón suelto (rebote, desvío, pase en vuelo): el equipo local conserva la iniciativa mientras
			# ningún rival lo controle (ataca el rechace, apoya y se desmarca en vez de replegar).
			local_tiene_balon = true
	
	if equipo == Equipo.VISITANTE:
		if portador == self or tiene_posesion:
			_comportamiento_portador_rival(delta, nodo_balon)
		elif rival_tiene_balon:
			_comportamiento_apoyo_ofensivo_rival(pos_balon, nodo_balon)
		else:
			_comportamiento_defensa_rival(delta, pos_balon, nodo_balon)
	else:
		if portador == self or tiene_posesion:
			# En caso de que un jugador local con balón aún no tenga control de usuario, transferir inmediatamente
			_asignar_control_a_este_jugador()
		elif local_tiene_balon:
			_comportamiento_ataque_local(pos_balon, nodo_balon)
		else:
			_comportamiento_defensa_local(delta, pos_balon, nodo_balon)


## Ejecución reglamentaria de saques por parte de la IA: plantado en su sitio sin huir, apunta a un compañero y pasa (o tira en Doble Penalti)
func _comportamiento_sacador_ia(_pos_balon: Vector3, balon: Balon3D) -> void:
	sprint_activo = false
	if not tiene_posesion and puede_tomar_balon():
		if posicion_tactica == "PORTERO" and _esta_en_area_propia(global_position):
			atrapar_con_manos(balon)
		else:
			tomar_posesion(balon)
		_cooldown_decision_ia = 0.55
	
	var dir_campo: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
	var gestor: Node = get_tree().get_first_node_in_group("gestor_partido")
	var es_doble_penalti: bool = (gestor != null and "estado" in gestor and int(gestor.estado) == 7) # EstadoPartido.DOBLE_PENALTI
	
	if es_doble_penalti:
		_direccion_deseada = dir_campo
		if tiene_posesion and _cooldown_decision_ia <= 0.0:
			ejecutar_tiro(0.78)
		return
	
	var mejor_comp: Jugador3D = _buscar_mejor_receptor(dir_campo)
	if mejor_comp != null:
		var hacia_comp: Vector3 = mejor_comp.global_position - global_position
		hacia_comp.y = 0.0
		if hacia_comp.length_squared() > 0.01:
			_direccion_deseada = hacia_comp.normalized()
		else:
			_direccion_deseada = dir_campo
	else:
		_direccion_deseada = dir_campo
	
	if tiene_posesion and _cooldown_decision_ia <= 0.0:
		ejecutar_pase(0.55)


## IA y Técnica Reglamentaria del Portero de Fútsal (sin vuelos de manos de Fútbol 11):
## - Bisectriz y Achique dinámico de 1.2 a 3.2 m del arco según distancia del balón.
## - 1vs1 Mano a Mano: "Aguantar y Achicar" en Guardia Baja (2.0 a 2.8 m) sin tirarse en falso;
##   despliega La Cruz (K-Block) solo ante inminencia de tiro o invasión a < 2.4 m.
## - Selección de técnica según trayectoria: Despliegue en L, Despeje con el Pie, Bloqueo de Pecho, Estirada Alta o Manos Seguras.
func _comportamiento_portero(delta: float, pos_balon: Vector3, balon: Balon3D) -> void:
	# Si el portero IA tiene el balón (ESTADO_PORTERO_MANOS), su traslación está bloqueada; rota hacia un compañero y distribuye con la mano
	if tiene_posesion or (balon != null and balon.portador_actual == self):
		_en_achique_cruz_k = false
		pose_arquero_actual = PoseArquero.MANOS_SEGURAS
		sprint_activo = false
		var dir_base_campo: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
		var receptor_gk: Jugador3D = _buscar_mejor_receptor(dir_base_campo)
		if receptor_gk != null:
			var hacia_rec: Vector3 = receptor_gk.global_position - global_position
			hacia_rec.y = 0.0
			_direccion_deseada = hacia_rec.normalized() if hacia_rec.length_squared() > 0.01 else dir_base_campo
		else:
			_direccion_deseada = dir_base_campo
		if _cooldown_decision_ia <= 0.0:
			_cooldown_decision_ia = 0.6
			ejecutar_pase(0.55)
		return
	
	# Si el arquero está bloqueado en el suelo recuperándose (Recovery Lock), no puede correr hacia el otro poste
	if _t_bloqueo_recuperacion_suelo > 0.0:
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		return
	
	if en_duelo_penal_arquero and _tiempo_dive_activo <= 0.0 and _t_anim_atajada <= 0.0 and _t_bloqueo_recuperacion_suelo <= 0.0:
		pose_arquero_actual = PoseArquero.GUARDIA_BAJA
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false
		return
	
	var linea_meta_x: float = -19.4 if equipo == Equipo.LOCAL else 19.4
	var dist_al_balon: float = global_position.distance_to(pos_balon)
	var vel_balon: Vector3 = balon.linear_velocity
	var rapidez_tiro: float = vel_balon.length()
	var es_pase_companero: bool = (balon.ultimo_toque_equipo == int(equipo))
	
	var es_tiro_peligroso: bool = false
	var z_proyectado_meta: float = 999.0
	if balon.receptor_destino == null and not balon.esta_siendo_conducido():
		if equipo == Equipo.LOCAL and vel_balon.x < -4.2 and pos_balon.x > -19.8:
			z_proyectado_meta = pos_balon.z + (vel_balon.z / absf(vel_balon.x)) * absf(linea_meta_x - pos_balon.x)
			es_tiro_peligroso = absf(z_proyectado_meta) <= 2.45
		elif equipo == Equipo.VISITANTE and vel_balon.x > 4.2 and pos_balon.x < 19.8:
			z_proyectado_meta = pos_balon.z + (vel_balon.z / absf(vel_balon.x)) * absf(linea_meta_x - pos_balon.x)
			es_tiro_peligroso = absf(z_proyectado_meta) <= 2.45
	
	# Detectar delantero rival encarando en 1vs1 dentro del área o cercanías
	var portador_rival: Jugador3D = balon.portador_actual as Jugador3D if balon.esta_siendo_conducido() else null
	var rival_en_area: bool = portador_rival != null and portador_rival.equipo != equipo and (_esta_en_area_propia(portador_rival.global_position) or abs(portador_rival.global_position.x - linea_meta_x) < 6.5)
	
	# 1. ACHIQUE Y MANO A MANO 1VS1 ("AGUANTAR Y ACHICAR")
	if rival_en_area and not es_tiro_peligroso:
		var pos_atacante: Vector3 = portador_rival.global_position
		_lado_pose_arquero = 1.0 if (pos_atacante.z >= global_position.z) else -1.0
		_lado_atajada = _lado_pose_arquero
		
		# Aguantar en Guardia Baja entre 2.0 y 2.8m respecto al atacante
		var disparo_inminente: bool = (portador_rival._t_anim_patada > 0.0 or portador_rival.velocity.length() < 0.8)
		var desplegar_cruz: bool = Portero.evaluar_lectura_mano_a_mano(dist_al_balon, disparo_inminente, _t_anim_atajada)
		
		if desplegar_cruz:
			_en_achique_cruz_k = true
			pose_arquero_actual = PoseArquero.LA_CRUZ
			if _t_anim_atajada <= 0.0:
				_t_anim_atajada = 0.55
		else:
			_en_achique_cruz_k = false
			if _t_anim_atajada <= 0.0:
				pose_arquero_actual = PoseArquero.GUARDIA_BAJA
		
		# Posicionamiento sobre la bisectriz cerrando el arco
		var pos_objetivo_achique: Vector3 = Portero.calcular_posicion_bisectriz(linea_meta_x, pos_atacante, gk_posicionamiento)
		# Mantener 2.0 a 2.8m de distancia del portador si aguanta en Guardia Baja
		if not desplegar_cruz and dist_al_balon < 2.0:
			var dir_alejarse: Vector3 = (global_position - pos_atacante).normalized()
			dir_alejarse.y = 0.0
			pos_objetivo_achique = pos_atacante + dir_alejarse * 2.2
			pos_objetivo_achique.z = clampf(pos_objetivo_achique.z, -1.65, 1.65)
			if linea_meta_x < 0.0:
				pos_objetivo_achique.x = clampf(pos_objetivo_achique.x, -19.4, -15.5)
			else:
				pos_objetivo_achique.x = clampf(pos_objetivo_achique.x, 15.5, 19.4)
		
		var delta_achique: Vector3 = pos_objetivo_achique - global_position
		delta_achique.y = 0.0
		_direccion_deseada = delta_achique.normalized() if delta_achique.length() > 0.15 else Vector3.ZERO
		sprint_activo = dist_al_balon > 3.0
		
		# Bloqueo o robo reactivo si el atacante intenta rebasar a menos de 1.15m
		if dist_al_balon < 1.15 and _tiempo_paradon_reciente <= 0.0 and portador_rival.puede_ser_robado():
			_tiempo_paradon_reciente = lerpf(0.55, 0.18, gk_reflejos / 99.0)
			var prob_achique: float = clampf((gk_reflejos * 0.50 + gk_alcance_achique * 0.50) / 99.0 * 0.78, 0.30, 0.85)
			if randf() < prob_achique:
				portador_rival.soltar_posesion()
				portador_rival._t_bloqueo_recaptura = 0.55
				var dir_rebote_k: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.20, _lado_pose_arquero * 0.85).normalized() * 7.5
				balon.patear(dir_rebote_k, int(equipo))
				_emitir_anuncio_hud("¡ACHIQUE EN CRUZ 'K' DE %s!" % nombre_jugador.to_upper())
		return
	
	# 2. DISPAROS PELIGROSOS A PUERTA (REACCIÓN Y TÉCNICA)
	if _tiempo_dive_activo > 0.0:
		_direccion_deseada = Vector3(0.0, 0.0, _lado_dive)
		sprint_activo = true
		return
	
	if es_tiro_peligroso and not es_pase_companero and dist_al_balon < 14.0:
		# Esperar el tiempo de reacción humano antes de lanzarse o moverse a interceptar
		if _reaccion_tiro_retardo > 0.0:
			_reaccion_tiro_retardo -= delta
			var pos_esp: Vector3 = Portero.calcular_posicion_bisectriz(linea_meta_x, pos_balon, gk_posicionamiento)
			var d_esp: Vector3 = pos_esp - global_position
			d_esp.y = 0.0
			_direccion_deseada = d_esp.normalized() if d_esp.length() > 0.18 else Vector3.ZERO
			return
		
		var intercept_z: float = clampf(z_proyectado_meta, -1.65, 1.65)
		_target_z_dive = intercept_z
		var pos_bloqueo: Vector3 = Vector3(linea_meta_x + (1.2 if equipo == Equipo.LOCAL else -1.2), 0.0, intercept_z)
		var delta_bloq: Vector3 = pos_bloqueo - global_position
		delta_bloq.y = 0.0
		_direccion_deseada = delta_bloq.normalized() if delta_bloq.length() > 0.12 else Vector3.ZERO
		sprint_activo = true
		
		var diff_z: float = intercept_z - global_position.z
		_lado_pose_arquero = 1.0 if diff_z >= 0.0 else -1.0
		_lado_atajada = _lado_pose_arquero
		
		# Solo activar la estirada/caída al suelo cuando el balón ya está cerca del arco (< 6.2 m)
		if dist_al_balon < 6.2 and _t_anim_atajada <= 0.0:
			if rapidez_tiro > 11.0 and absf(diff_z) > 0.22:
				var f_ach: float = factor_stat(gk_alcance_achique)
				var rapidez_dive: float = lerpf(4.2, 5.8, f_ach)
				_tiempo_dive_activo = minf(dist_al_balon / maxf(1.0, rapidez_tiro) + 0.12, 0.32)
				_velocidad_dive_actual = rapidez_dive
				_lado_dive = _lado_pose_arquero
				velocity.z = _lado_pose_arquero * rapidez_dive
			
			if pos_balon.y < 0.65 and absf(diff_z) <= 0.85:
				if dist_al_balon < 4.5:
					pose_arquero_actual = PoseArquero.LA_CRUZ
					_en_achique_cruz_k = true
					_tipo_atajada_actual = EstadoJugador.ACHIQUE_CRUZ_K
					_t_anim_atajada = 0.55
				elif absf(diff_z) > 0.15:
					pose_arquero_actual = PoseArquero.DESPLIEGUE_L
					_tipo_atajada_actual = EstadoJugador.ATAJADA_BAJA
					_t_anim_atajada = 0.58
					_t_bloqueo_recuperacion_suelo = randf_range(0.50, 0.65)
				else:
					pose_arquero_actual = PoseArquero.DESPEJE_PIE
					_tipo_atajada_actual = EstadoJugador.ATAJADA_BAJA
					_t_anim_atajada = 0.48
			elif (pos_balon.y < 0.65 and absf(diff_z) > 0.85) or (pos_balon.y >= 0.65 and pos_balon.y <= 1.20 and absf(diff_z) > 0.50):
				pose_arquero_actual = PoseArquero.CAIDA_LATERAL
				_tipo_atajada_actual = EstadoJugador.ATAJADA_BAJA
				_t_anim_atajada = 0.65
				_t_bloqueo_recuperacion_suelo = randf_range(0.55, 0.75)
			elif pos_balon.y > 1.20 or (pos_balon.y >= 0.65 and absf(diff_z) > 0.40):
				pose_arquero_actual = PoseArquero.ESTIRADA_ALTA
				_tipo_atajada_actual = EstadoJugador.ATAJADA_MEDIA
				_t_anim_atajada = 0.55
			elif pos_balon.y >= 0.65 and absf(diff_z) <= 0.40:
				pose_arquero_actual = PoseArquero.BLOQUEO_PECHO
				_tipo_atajada_actual = EstadoJugador.ATAJADA_MEDIA
				_t_anim_atajada = 0.50
			else:
				pose_arquero_actual = PoseArquero.DESPEJE_PIE
				_tipo_atajada_actual = EstadoJugador.ATAJADA_BAJA
				_t_anim_atajada = 0.48
		return
	
	# 3. BALÓN SUELTO O CESIÓN CON EL PIE EN EL ÁREA
	var dentro_area_propia: bool = _esta_en_area_propia(pos_balon)
	if not balon.esta_siendo_conducido() and balon.sacador_autorizado == null and (dentro_area_propia or (es_pase_companero and dist_al_balon < 6.0 and abs(pos_balon.x - linea_meta_x) < 8.0)):
		_direccion_deseada = (pos_balon - global_position).normalized()
		sprint_activo = dist_al_balon > 1.5
		if dist_al_balon < 1.05 and puede_tomar_balon():
			Portero.procesar_recepcion(self, balon)
		return
	
	# 4. POSICIONAMIENTO EN BISECTRIZ (ARCO 3x2 M) - GUARDIA BAJA
	sprint_activo = false
	_en_achique_cruz_k = false
	if _t_anim_atajada <= 0.0:
		pose_arquero_actual = PoseArquero.GUARDIA_BAJA
	
	var pos_bisectriz: Vector3 = Portero.calcular_posicion_bisectriz(linea_meta_x, pos_balon, gk_posicionamiento)
	var delta_pos: Vector3 = pos_bisectriz - global_position
	delta_pos.y = 0.0
	_direccion_deseada = delta_pos.normalized() if delta_pos.length() > 0.18 else Vector3.ZERO


var _x_guardia_penal_base: float = 19.72

## Posiciona y activa al arquero en duelo de tiro penal sobre la línea de meta
func configurar_guardia_penal_arquero(activo: bool, pos_guardia: Vector3 = Vector3.ZERO, pos_balon_penal: Vector3 = Vector3.ZERO) -> void:
	en_duelo_penal_arquero = activo
	if activo:
		_x_guardia_penal_base = pos_guardia.x
		_en_achique_cruz_k = false
		_tiempo_dive_activo = 0.0
		_velocidad_dive_actual = 0.0
		_lado_dive = 0.0
		_t_anim_atajada = 0.0
		_t_bloqueo_recuperacion_suelo = 0.0
		pose_arquero_actual = PoseArquero.GUARDIA_BAJA
		global_position = Vector3(pos_guardia.x, 0.0, pos_guardia.z)
		velocity = Vector3.ZERO
		_direccion_deseada = Vector3.ZERO
		var dir_m: Vector3 = Vector3(pos_balon_penal.x - global_position.x, 0.0, pos_balon_penal.z - global_position.z)
		if dir_m.length_squared() > 0.01:
			dir_m = dir_m.normalized()
			rotation.y = atan2(-dir_m.x, -dir_m.z)


## Dispara la estirada pre-comprometida o reactiva del arquero en duelo de penal (`nivel_altura`: 0=bajo, 1=medio, 2=escuadra)
func ejecutar_estirada_penal(dir_z_mundo: float, nivel_altura: int, potencia_alcance: float = 1.0, y_tiro_real: float = -1.0) -> void:
	if not (es_arquero or posicion_tactica == "PORTERO"):
		return
	if y_tiro_real >= 0.0:
		nivel_altura = 2 if y_tiro_real >= 1.28 else (1 if y_tiro_real >= 0.58 else 0)
	_en_achique_cruz_k = false
	var eje_izq_anat: Vector3 = -global_transform.basis.x
	eje_izq_anat.y = 0.0
	var proy_izq: float = Vector3(0.0, 0.0, dir_z_mundo).dot(eje_izq_anat)
	_lado_pose_arquero = 1.0 if proy_izq >= 0.0 else -1.0
	_lado_atajada = _lado_pose_arquero

	var signo_adelante_x: float = 1.0 if global_position.x < 0.0 else -1.0
	var f_ach: float = factor_stat(gk_alcance_achique)
	var vel_achique_x: float = lerpf(2.55, 3.25, f_ach)

	if absf(dir_z_mundo) < 0.15:
		_lado_dive = 0.0
		_velocidad_dive_actual = 0.0
		_tiempo_dive_activo = 0.30
		_target_z_dive = global_position.z
		velocity.x = signo_adelante_x * vel_achique_x
		velocity.z = 0.0
		if nivel_altura >= 2:
			pose_arquero_actual = PoseArquero.ESTIRADA_ALTA
			_tipo_atajada_actual = EstadoJugador.ATAJADA_MEDIA
			_t_anim_atajada = 0.60
			_t_bloqueo_recuperacion_suelo = 0.72
		else:
			pose_arquero_actual = PoseArquero.LA_CRUZ
			_en_achique_cruz_k = true
			_tipo_atajada_actual = EstadoJugador.ACHIQUE_CRUZ_K
			_t_anim_atajada = 0.62
			_t_bloqueo_recuperacion_suelo = 0.68
		return

	var signo_z: float = signf(dir_z_mundo)
	var alcance_z: float = clampf(potencia_alcance, 0.45, 1.0) * lerpf(1.24, 1.50, f_ach)
	_target_z_dive = clampf(global_position.z + signo_z * alcance_z, -1.32, 1.32)
	_lado_dive = signo_z
	_velocidad_dive_actual = lerpf(5.5, 7.3, f_ach) * clampf(potencia_alcance, 0.65, 1.0)
	_tiempo_dive_activo = 0.34
	velocity.z = signo_z * _velocidad_dive_actual
	velocity.x = signo_adelante_x * (vel_achique_x * 0.90)

	if nivel_altura >= 2:
		pose_arquero_actual = PoseArquero.ESTIRADA_ALTA
		_tipo_atajada_actual = EstadoJugador.ATAJADA_MEDIA
		_t_anim_atajada = 0.64
		_t_bloqueo_recuperacion_suelo = 0.78
		if is_on_floor():
			velocity.y = 2.25
	elif nivel_altura == 1:
		pose_arquero_actual = PoseArquero.LA_CRUZ
		_en_achique_cruz_k = true
		_tipo_atajada_actual = EstadoJugador.ACHIQUE_CRUZ_K
		_t_anim_atajada = 0.64
		_t_bloqueo_recuperacion_suelo = 0.75
	else:
		pose_arquero_actual = PoseArquero.DESPLIEGUE_L
		_tipo_atajada_actual = EstadoJugador.ATAJADA_BAJA
		_t_anim_atajada = 0.64
		_t_bloqueo_recuperacion_suelo = 0.78


## Notifica en tiempo real a los arqueros del equipo contrario un disparo a puerta
func _notificar_disparo_a_arquero_rival(pos_origen: Vector3, vel_disparo: Vector3) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var grupo_rivales: String = "equipo_visitante" if equipo == Equipo.LOCAL else "equipo_local"
	var rivales: Array[Node] = get_tree().get_nodes_in_group(grupo_rivales)
	for n: Node in rivales:
		var j_arq: Jugador3D = n as Jugador3D
		if j_arq and (j_arq.es_arquero or j_arq.posicion_tactica == "PORTERO"):
			j_arq._reaccionar_a_disparo_inmediato(pos_origen, vel_disparo)


## Comprueba si hay defensas o barrera entre el balón y el arquero que obstaculicen su línea de visión directa
func _hay_obstaculo_vision_arquero() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	var balon: Balon3D = _obtener_balon_juego()
	if balon == null or not is_instance_valid(balon):
		return false
	var pos_arq: Vector3 = global_position
	var pos_b: Vector3 = balon.global_position
	var dir_tiro: Vector3 = (pos_b - pos_arq)
	var dist_tiro: float = dir_tiro.length()
	if dist_tiro < 1.0:
		return false
	
	var dir_norm: Vector3 = dir_tiro.normalized()
	var jugadores: Array[Node] = get_tree().get_nodes_in_group("jugadores_futsal")
	for n: Node in jugadores:
		var j: Jugador3D = n as Jugador3D
		if j != null and j != self and is_instance_valid(j):
			if j.en_pose_barrera or j.is_in_group("barrera_defensiva"):
				var v: Vector3 = j.global_position - pos_arq
				var proy: float = v.dot(dir_norm)
				if proy > 0.5 and proy < dist_tiro - 0.5:
					var dist_perp: float = (v - dir_norm * proy).length()
					if dist_perp < 0.65:
						return true
	return false


## Reacción inmediata y split-step / dive lateral explosivo del arquero ante disparos potentes a puerta
func _reaccionar_a_disparo_inmediato(pos_origen: Vector3, vel_disparo: Vector3) -> void:
	if not (es_arquero or posicion_tactica == "PORTERO"):
		return
	if tiene_balon_en_manos or tiene_posesion or _congelado or _t_bloqueo_recuperacion_suelo > 0.0:
		return
	if en_duelo_penal_arquero or _tiempo_dive_activo > 0.0 or _t_anim_atajada > 0.0:
		return
	
	var obstaculo_vis: bool = _hay_obstaculo_vision_arquero()
	_reaccion_tiro_retardo = lerpf(0.19, 0.09, factor_stat(gk_reflejos)) + (0.06 if obstaculo_vis else 0.0)
	
	var dist_origen: float = global_position.distance_to(pos_origen)
	if dist_origen > 5.5:
		return
	
	var hacia_arco: bool = (equipo == Equipo.LOCAL and vel_disparo.x < -3.0) or (equipo == Equipo.VISITANTE and vel_disparo.x > 3.0)
	if not hacia_arco:
		return
	
	var dt_x: float = absf(vel_disparo.x)
	if dt_x < 0.2:
		return
	
	var t_inter: float = absf(global_position.x - pos_origen.x) / dt_x
	if t_inter <= 0.0 or t_inter > 1.8:
		return
	
	var z_inter: float = pos_origen.z + vel_disparo.z * t_inter
	var y_inter: float = pos_origen.y + vel_disparo.y * t_inter - 0.5 * 9.8 * t_inter * t_inter
	
	var z_bloqueo: float = clampf(z_inter, -1.42, 1.42)
	_target_z_dive = z_bloqueo
	var diff_z: float = z_bloqueo - global_position.z
	var dir_lat: float = signf(diff_z) if absf(diff_z) > 0.08 else 0.0
	
	_lado_pose_arquero = dir_lat if dir_lat != 0.0 else 1.0
	_lado_atajada = _lado_pose_arquero
	
	var rapidez: float = vel_disparo.length()
	if rapidez > 12.0 and absf(diff_z) > 0.12:
		var f_ach: float = factor_stat(gk_alcance_achique)
		var rapidez_dive: float = lerpf(4.8, 6.8, f_ach)
		_tiempo_dive_activo = minf(t_inter + 0.12, 0.30)
		_velocidad_dive_actual = rapidez_dive
		_lado_dive = _lado_pose_arquero
		velocity.z = _lado_pose_arquero * rapidez_dive
		velocity.x = 0.0
	
	# Transición instantánea a la pose de atajada según altura y desfase lateral
	if y_inter < 0.65 and absf(diff_z) <= 0.85:
		if dist_origen < 4.5:
			pose_arquero_actual = PoseArquero.LA_CRUZ
			_en_achique_cruz_k = true
			_t_anim_atajada = 0.55
		elif absf(diff_z) > 0.15:
			pose_arquero_actual = PoseArquero.DESPLIEGUE_L
			_t_anim_atajada = 0.55
			_t_bloqueo_recuperacion_suelo = randf_range(0.50, 0.65)
		else:
			pose_arquero_actual = PoseArquero.DESPEJE_PIE
			_t_anim_atajada = 0.48
	elif (y_inter < 0.65 and absf(diff_z) > 0.85) or (y_inter >= 0.65 and y_inter <= 1.20 and absf(diff_z) > 0.50):
		pose_arquero_actual = PoseArquero.CAIDA_LATERAL
		_t_anim_atajada = 0.60
		_t_bloqueo_recuperacion_suelo = randf_range(0.55, 0.75)
	elif y_inter > 1.20 or (y_inter >= 0.65 and absf(diff_z) > 0.40):
		pose_arquero_actual = PoseArquero.ESTIRADA_ALTA
		_t_anim_atajada = 0.55
	elif y_inter >= 0.65 and absf(diff_z) <= 0.40:
		pose_arquero_actual = PoseArquero.BLOQUEO_PECHO
		_t_anim_atajada = 0.50
	else:
		pose_arquero_actual = PoseArquero.DESPEJE_PIE
		_t_anim_atajada = 0.48


## Conducción ágil, evasión de rivales, pases y finalización del portador CPU (Visitante)
func _comportamiento_portador_rival(_delta: float, _balon: Balon3D) -> void:
	var pos_arco_local: Vector3 = Vector3(-20.0, 0.0, 0.0)
	var hacia_arco: Vector3 = pos_arco_local - global_position
	hacia_arco.y = 0.0
	var dist_arco: float = hacia_arco.length()
	var dir_arco: Vector3 = hacia_arco.normalized() if dist_arco > 0.01 else Vector3(-1.0, 0.0, 0.0)
	var presion: float = calcular_presion_rival()
	
	# 1. Decisión de tiro a puerta cuando está en rango ofensivo
	if dist_arco < 14.5 and _cooldown_decision_ia <= 0.0:
		var prob_tiro: float = 0.85 if dist_arco < 9.5 else 0.55
		if randf() < prob_tiro:
			_cooldown_decision_ia = 0.65
			var esquina_z: float = -0.35 if randf() > 0.5 else 0.35
			_direccion_deseada = (dir_arco + Vector3(0.0, 0.0, esquina_z)).normalized()
			ejecutar_tiro(randf_range(0.58, 0.88))
			return
	
	# 2. Decisión de pase o pase al hueco si hay presión o un compañero mejor ubicado en ataque
	if _cooldown_decision_ia <= 0.0:
		var companero_adelantado: Jugador3D = _buscar_mejor_receptor(Vector3(-1.0, 0.0, 0.0))
		var tiene_companero_en_ventaja: bool = companero_adelantado != null and (companero_adelantado.global_position.x < global_position.x - 2.5) and companero_adelantado.calcular_presion_rival() < 0.35
		
		if (presion > 0.38 and randf() < 0.75) or (tiene_companero_en_ventaja and randf() < 0.45):
			_cooldown_decision_ia = 0.55
			if tiene_companero_en_ventaja and randf() < 0.55:
				ejecutar_pase_hueco(randf_range(0.45, 0.75))
			else:
				ejecutar_pase(randf_range(0.45, 0.75))
			return
		else:
			_cooldown_decision_ia = 0.35
	
	# 3. Conducción ofensiva hacia el arco local esquivando defensores
	var vector_evasion: Vector3 = Vector3.ZERO
	var locales: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	for n: Node in locales:
		var def_local: Jugador3D = n as Jugador3D
		if def_local and def_local.posicion_tactica != "PORTERO":
			var diff_def: Vector3 = global_position - def_local.global_position
			diff_def.y = 0.0
			var d_def: float = diff_def.length()
			if d_def < 3.4 and d_def > 0.01:
				var dir_escape: Vector3 = diff_def.normalized()
				dir_escape.x = minf(dir_escape.x, -0.2)
				vector_evasion += dir_escape * ((3.4 - d_def) / 3.4) * 1.1
	
	var dir_conduccion: Vector3 = (dir_arco + vector_evasion).normalized()
	if abs(global_position.z) > 8.2:
		dir_conduccion.z = -signf(global_position.z) * 0.5
		dir_conduccion = dir_conduccion.normalized()
	
	_direccion_deseada = dir_conduccion
	sprint_activo = (presion < 0.55)


## Retorna el ancla posicional relativa del sistema táctico 1-2-1 de Futsal (1 Cierre, 2 Alas, 1 Pívot)
func _obtener_ancla_zonal_rol(pos_balon: Vector3, es_equipo_local: bool, en_ataque: bool) -> Vector3:
	var dir_ataque: float = 1.0 if es_equipo_local else -1.0
	var x_base_def: float = -11.5 if es_equipo_local else 11.5
	
	if en_ataque:
		var t_ciclo: float = sin(float(Time.get_ticks_msec()) * 0.00115 + float(dorsal))
		match posicion_tactica:
			"CIERRE":
				# 1 Cierre: equilibrio táctico detrás de la línea del balón ofreciendo pase de seguridad
				var x_cie: float = clampf(pos_balon.x - dir_ataque * 6.0, -14.5, 14.5)
				var z_cie: float = clampf(pos_balon.z * 0.30, -3.2, 3.2)
				return Vector3(x_cie, 0.0, z_cie)
			"ALA_IZQ":
				# Ala Izquierda: amplitud o desmarque cíclico al segundo palo con reciclaje hacia 11 m
				if pos_balon.z > 2.2 and (pos_balon.x * dir_ataque) > -2.5:
					var x_ai_sp: float = clampf(16.8 * dir_ataque if t_ciclo > -0.15 else 11.2 * dir_ataque, -17.2, 17.2)
					return Vector3(x_ai_sp, 0.0, -2.85 if t_ciclo > -0.15 else -5.4)
				var x_ai: float = clampf(pos_balon.x + dir_ataque * 3.8, -15.5, 15.8)
				var z_ai: float = -6.5 if abs(pos_balon.x) < 11.5 else -4.8
				return Vector3(x_ai, 0.0, z_ai)
			"ALA_DER":
				# Ala Derecha: amplitud o desmarque cíclico al segundo palo con reciclaje hacia 11 m
				if pos_balon.z < -2.2 and (pos_balon.x * dir_ataque) > -2.5:
					var x_ad_sp: float = clampf(16.8 * dir_ataque if t_ciclo > -0.15 else 11.2 * dir_ataque, -17.2, 17.2)
					return Vector3(x_ad_sp, 0.0, 2.85 if t_ciclo > -0.15 else 5.4)
				var x_ad: float = clampf(pos_balon.x + dir_ataque * 3.8, -15.5, 15.8)
				var z_ad: float = 6.5 if abs(pos_balon.x) < 11.5 else 4.8
				return Vector3(x_ad, 0.0, z_ad)
			"PIVOT":
				# 1 Pívot: referencia ofensiva profunda con movilidad lateral y ataque temporal al segundo palo
				var x_piv: float = clampf(pos_balon.x + dir_ataque * 7.2, -16.2, 16.2)
				if t_ciclo > 0.35 and (pos_balon.x * dir_ataque) > 0.0:
					x_piv = clampf(16.8 * dir_ataque, -17.2, 17.2)
				var z_piv: float = clampf(-pos_balon.z * 0.45, -3.6, 3.6)
				return Vector3(x_piv, 0.0, z_piv)
	else:
		# Bloque defensivo compacto (7.5-9.0m) con cierre hacia el centro del lado débil
		var despl_x: float = clampf(pos_balon.x * 0.38, -5.5, 5.5)
		match posicion_tactica:
			"CIERRE":
				var x_c_def: float = clampf(x_base_def + despl_x - dir_ataque * 2.2, -16.2, 16.2)
				var z_c_def: float = clampf(pos_balon.z * 0.35, -2.8, 2.8)
				return Vector3(x_c_def, 0.0, z_c_def)
			"ALA_IZQ":
				var x_ai_def: float = clampf(x_base_def + despl_x + dir_ataque * 2.0, -14.5, 14.5)
				var z_ai_def: float
				if pos_balon.z > 2.8:
					z_ai_def = clampf(-1.4 + pos_balon.z * 0.15, -2.8, 0.8)
				else:
					z_ai_def = clampf(-4.3 + minf(0.0, pos_balon.z * 0.22), -5.6, -2.0)
				return Vector3(x_ai_def, 0.0, z_ai_def)
			"ALA_DER":
				var x_ad_def: float = clampf(x_base_def + despl_x + dir_ataque * 2.0, -14.5, 14.5)
				var z_ad_def: float
				if pos_balon.z < -2.8:
					z_ad_def = clampf(1.4 + pos_balon.z * 0.15, -0.8, 2.8)
				else:
					z_ad_def = clampf(4.3 + maxf(0.0, pos_balon.z * 0.22), 2.0, 5.6)
				return Vector3(x_ad_def, 0.0, z_ad_def)
			"PIVOT":
				var x_p_def: float = clampf(pos_balon.x - dir_ataque * 2.5, -8.5, 8.5)
				var z_p_def: float = clampf(pos_balon.z * 0.25, -2.8, 2.8)
				return Vector3(x_p_def, 0.0, z_p_def)
	
	return _posicion_tactica_inicial


## Aplica un radio de dispersión mínimo obligatorio (>= 2.5m) respecto a todos los compañeros de equipo
func _aplicar_dispersion_companeros(pos_objetivo: Vector3) -> Vector3:
	var grupo_propio: String = "equipo_local" if equipo == Equipo.LOCAL else "equipo_visitante"
	var companeros: Array[Node] = get_tree().get_nodes_in_group(grupo_propio)
	var pos_ajustada: Vector3 = pos_objetivo
	var radio_min_comp: float = maxf(2.65, radio_dispersion_companeros)
	
	for n: Node in companeros:
		var comp: Jugador3D = n as Jugador3D
		if comp == null or comp == self or comp.posicion_tactica == "PORTERO":
			continue
		var diff: Vector3 = pos_ajustada - comp.global_position
		diff.y = 0.0
		var dist: float = diff.length()
		if dist < radio_min_comp:
			var dir_alejamiento: Vector3 = diff.normalized() if dist > 0.05 else (_posicion_tactica_inicial - comp.global_position).normalized()
			if dir_alejamiento.length_squared() < 0.01:
				dir_alejamiento = Vector3(0.0, 0.0, -1.0 if posicion_tactica == "ALA_IZQ" else 1.0)
			pos_ajustada = comp.global_position + dir_alejamiento * radio_min_comp
	
	pos_ajustada.x = clampf(pos_ajustada.x, -17.5, 17.5)
	pos_ajustada.z = clampf(pos_ajustada.z, -8.6, 8.6)
	pos_ajustada.y = 0.0
	return pos_ajustada


## Calcula la posición de desmarque dinámico en estructura 1-2-1 respetando radio de dispersión >= 2.5m,
## desmarques a la espalda de la barrera y apertura de líneas de pase en tiros libres
func _calcular_posicion_desmarque_ofensivo(pos_balon: Vector3, es_equipo_local: bool) -> Vector3:
	var pos_objetivo: Vector3 = _obtener_ancla_zonal_rol(pos_balon, es_equipo_local, true)
	var grupo_rivales: String = "equipo_visitante" if es_equipo_local else "equipo_local"
	var rivales: Array[Node] = get_tree().get_nodes_in_group(grupo_rivales)
	
	# Detectar si hay barrera defensiva activa (Tiro Libre / Falta)
	var defensores_barrera: Array[Jugador3D] = []
	for n: Node in rivales:
		var def_r: Jugador3D = n as Jugador3D
		if def_r and def_r.en_pose_barrera:
			defensores_barrera.append(def_r)
	
	if not defensores_barrera.is_empty():
		var pos_centro_barrera: Vector3 = Vector3.ZERO
		for db: Jugador3D in defensores_barrera:
			pos_centro_barrera += db.global_position
		pos_centro_barrera /= float(defensores_barrera.size())
		pos_centro_barrera.y = 0.0
		
		var t_futsal: float = float(Time.get_ticks_msec()) * 0.001
		
		# A. Companero_Frontal (ALA_IZQ / PIVOT): Desmarque a la espalda de la barrera / segundo palo
		if posicion_tactica == "ALA_IZQ" or posicion_tactica == "PIVOT":
			var osc_x: float = sin(t_futsal * 1.8) * 1.4
			var osc_z: float = cos(t_futsal * 1.5) * 1.2
			var x_tras_barrera: float = clampf(pos_centro_barrera.x + 1.6 + osc_x, pos_centro_barrera.x + 0.6, 17.6)
			var z_segundo_palo: float = clampf(-signf(pos_balon.z if abs(pos_balon.z) > 0.2 else 1.0) * 4.2 + osc_z, -6.5, 6.5)
			pos_objetivo = Vector3(x_tras_barrera, 0.0, z_segundo_palo)
		
		# B. Companero_Banda (ALA_DER): Amplitud, basculación y desdoble por la banda abierta
		elif posicion_tactica == "ALA_DER":
			var osc_x_b: float = sin(t_futsal * 1.5 + 0.6) * 1.6
			var osc_z_b: float = cos(t_futsal * 1.2) * 0.8
			var z_abierta: float = 6.4 if pos_balon.z < 0.0 else -6.4
			var x_abierta: float = clampf(pos_balon.x + 3.8 + osc_x_b, pos_balon.x + 1.8, 16.8)
			pos_objetivo = Vector3(x_abierta, 0.0, clampf(z_abierta + osc_z_b, -8.4, 8.4))
		
		# C. Desdoble para mantener la línea de pase limpia hacia el lanzador
		var vec_trayectoria: Vector3 = pos_objetivo - pos_balon
		vec_trayectoria.y = 0.0
		var dist_tray: float = vec_trayectoria.length()
		if dist_tray > 0.5:
			var dir_tray: Vector3 = vec_trayectoria / dist_tray
			for db: Jugador3D in defensores_barrera:
				var v_def: Vector3 = db.global_position - pos_balon
				v_def.y = 0.0
				var proy: float = v_def.dot(dir_tray)
				if proy > 0.5 and proy < dist_tray:
					var p_cercano: Vector3 = pos_balon + dir_tray * proy
					var dist_bloqueo: float = (db.global_position - p_cercano).length()
					if dist_bloqueo < 1.4:
						var perp_out: float = 1.6 if pos_objetivo.z >= pos_centro_barrera.z else -1.6
						pos_objetivo.z = clampf(pos_objetivo.z + perp_out, -8.6, 8.6)
						break
	else:
		# Apoyo bajo presión (triángulos 4.6-6.5m) + apertura anti-sombra de pase + separación de marca
		var grupo_propio_dm: String = "equipo_local" if es_equipo_local else "equipo_visitante"
		var portador_eq: Jugador3D = null
		for n_p: Node in get_tree().get_nodes_in_group(grupo_propio_dm):
			var comp_p: Jugador3D = n_p as Jugador3D
			if comp_p != null and is_instance_valid(comp_p) and comp_p.tiene_posesion:
				portador_eq = comp_p
				break
		if portador_eq != null and portador_eq != self and portador_eq.calcular_presion_rival() > 0.45:
			if posicion_tactica in ["ALA_IZQ", "ALA_DER"]:
				var mismo_lado: bool = (signf(pos_objetivo.z) == signf(pos_balon.z)) or absf(pos_balon.z) < 2.2
				if mismo_lado:
					var dir_atq_dm: float = 1.0 if es_equipo_local else -1.0
					var signo_lat_apoyo: float = -signf(pos_balon.z) if absf(pos_balon.z) >= 1.8 else (-1.0 if posicion_tactica == "ALA_IZQ" else 1.0)
					var apoyo_cerca: Vector3 = pos_balon + Vector3(-dir_atq_dm * 1.2, 0.0, signo_lat_apoyo * 4.8)
					apoyo_cerca.x = clampf(apoyo_cerca.x, -17.0, 17.0)
					apoyo_cerca.z = clampf(apoyo_cerca.z, -8.5, 8.5)
					pos_objetivo = pos_objetivo.lerp(apoyo_cerca, 0.65)

		# Evitar esconderse detrás de un rival en la línea de pase
		var dir_linea_d: Vector3 = pos_objetivo - pos_balon
		dir_linea_d.y = 0.0
		var dist_linea_d: float = dir_linea_d.length()
		if dist_linea_d > 0.6:
			var u_linea_d: Vector3 = dir_linea_d / dist_linea_d
			for n_b: Node in rivales:
				var def_b: Jugador3D = n_b as Jugador3D
				if def_b != null and def_b.posicion_tactica != "PORTERO":
					var v_b: Vector3 = def_b.global_position - pos_balon
					v_b.y = 0.0
					var proy_b: float = v_b.dot(u_linea_d)
					if proy_b > 0.4 and proy_b < dist_linea_d:
						var dist_perp_b: float = (def_b.global_position - (pos_balon + u_linea_d * proy_b)).length()
						if dist_perp_b < 1.25:
							var emp_z: float = 1.95 if pos_objetivo.z >= def_b.global_position.z else -1.95
							pos_objetivo.z = clampf(pos_objetivo.z + emp_z, -8.6, 8.6)
							break

		var offset_desmarque: Vector3 = Vector3.ZERO
		for n: Node in rivales:
			var def_rival: Jugador3D = n as Jugador3D
			if def_rival and def_rival.posicion_tactica != "PORTERO":
				var diff_r: Vector3 = pos_objetivo - def_rival.global_position
				diff_r.y = 0.0
				var d_r: float = diff_r.length()
				if d_r < 3.0 and d_r > 0.01:
					offset_desmarque += diff_r.normalized() * ((3.0 - d_r) / 3.0) * 1.85
		pos_objetivo += offset_desmarque

	return _aplicar_dispersion_companeros(pos_objetivo)


## Apoyo ofensivo y desmarque del equipo visitante (CPU en ataque)
func _direccion_carrera_desmarque(delta_run: Vector3) -> Vector3:
	var dir_run: Vector3 = delta_run.normalized()
	if _es_desmarque_quiebre_curvo and _duracion_desmarque_total > 0.1:
		var prog_q: float = 1.0 - clampf(_t_desmarque_ofensivo / _duracion_desmarque_total, 0.0, 1.0)
		var perp_q: Vector3 = Vector3(-dir_run.z, 0.0, dir_run.x) * _signo_curva_desmarque
		dir_run = (dir_run + perp_q * sin(prog_q * PI) * 0.46).normalized()
	return dir_run


func _comportamiento_apoyo_ofensivo_rival(pos_balon: Vector3, _balon: Balon3D) -> void:
	if _t_desmarque_ofensivo > 0.0:
		_estado_ia = EstadoIA.DESMARQUE_OFENSIVO
		es_opcion_de_pase = true
		var delta_run: Vector3 = _objetivo_desmarque_ofensivo - global_position
		delta_run.y = 0.0
		if delta_run.length() > 0.35:
			_direccion_deseada = _direccion_carrera_desmarque(delta_run)
			sprint_activo = true
		else:
			_direccion_deseada = Vector3(-1.0, 0.0, 0.0)
			sprint_activo = false
		return
	
	_estado_ia = EstadoIA.DESMARQUE_APOYO
	var pos_objetivo: Vector3 = _objetivo_carrera_hueco if _t_carrera_hueco > 0.0 else _calcular_posicion_desmarque_ofensivo(pos_balon, false)
	
	var delta_pos: Vector3 = pos_objetivo - global_position
	delta_pos.y = 0.0
	if delta_pos.length() > 0.45:
		_direccion_deseada = delta_pos.normalized()
		sprint_activo = (_t_carrera_hueco > 0.0) or (delta_pos.length() > 2.4)
	else:
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false


## Retorna true si este jugador local IA es el más cercano de todo el equipo a un balón suelto sin sacador
## (excluye al arquero y respeta al jugador humano: si el usuario está más cerca, la IA no le roba el rechace)
func _debe_perseguir_balon_suelto_local(pos_balon: Vector3, balon: Balon3D) -> bool:
	if balon == null or balon.esta_siendo_conducido() or balon.sacador_autorizado != null:
		return false
	if es_controlado or posicion_tactica == "PORTERO" or en_pose_barrera or _en_posicion_saque:
		return false
	var mas_cercano: Jugador3D = obtener_local_mas_cercano(pos_balon)
	return mas_cercano == self


## Retorna el jugador local de campo (sin arquero ni expulsados) más cercano a una posición del mundo
func obtener_local_mas_cercano(pos: Vector3, excluir: Jugador3D = null) -> Jugador3D:
	var mejor: Jugador3D = null
	var min_d: float = INF
	for n: Node in get_tree().get_nodes_in_group("equipo_local"):
		var j: Jugador3D = n as Jugador3D
		if j == null or j == excluir or j.posicion_tactica == "PORTERO" or j.esta_expulsado:
			continue
		var d: float = j.global_position.distance_to(pos)
		if d < min_d:
			min_d = d
			mejor = j
	return mejor


## Ataque y desmarque inteligente de compañeros del equipo local (incluyendo Mecánica "Pasa y Corre" / Give-and-Go)
func _comportamiento_ataque_local(pos_balon: Vector3, _balon: Balon3D) -> void:
	# Mecánica "Pasa y Corre" (DESMARQUE_OFENSIVO durante 2.0 a 3.0 segundos tras soltar un pase):
	# El pasador no frena ni vuelve a su ancla pasiva; rompe la línea defensiva hacia el espacio libre
	# manteniendo es_opcion_de_pase = true con prioridad alta para cámara y asistencia de pase.
	if _t_desmarque_ofensivo > 0.0:
		_estado_ia = EstadoIA.DESMARQUE_OFENSIVO
		es_opcion_de_pase = true
		var pos_meta_run: Vector3 = _objetivo_carrera_hueco if _t_carrera_hueco > 0.0 else _objetivo_desmarque_ofensivo
		var delta_run: Vector3 = pos_meta_run - global_position
		delta_run.y = 0.0
		if delta_run.length() > 0.38:
			_direccion_deseada = _direccion_carrera_desmarque(delta_run)
			sprint_activo = true
		else:
			# Si alcanza el primer punto antes de que termine el temporizador, perfilarse hacia el arco rival sin regresar al ancla
			var hacia_arco_rival: Vector3 = Vector3(17.2, 0.0, clampf(global_position.z * 0.7, -5.5, 5.5)) - global_position
			hacia_arco_rival.y = 0.0
			_direccion_deseada = hacia_arco_rival.normalized() if hacia_arco_rival.length() > 0.6 else Vector3.ZERO
			sprint_activo = hacia_arco_rival.length() > 0.6
		return
	
	_estado_ia = EstadoIA.DESMARQUE_APOYO
	es_opcion_de_pase = false
	
	# Balón suelto propio (rebote tras tiro/pase): el jugador local IA más cercano persigue el rechace
	# (mismo criterio que la defensa local: solo si ningún humano controlado está más cerca)
	if _debe_perseguir_balon_suelto_local(pos_balon, _balon):
		_estado_ia = EstadoIA.PRESIÓN
		var hacia_rechace: Vector3 = pos_balon - global_position
		hacia_rechace.y = 0.0
		_direccion_deseada = hacia_rechace.normalized() if hacia_rechace.length_squared() > 0.01 else Vector3.ZERO
		sprint_activo = true
		return
	
	var pos_desmarque: Vector3 = _objetivo_carrera_hueco if _t_carrera_hueco > 0.0 else _calcular_posicion_desmarque_ofensivo(pos_balon, true)
	
	var gestor_atq: Node = get_tree().get_first_node_in_group("gestor_partido")
	var es_entrenamiento_atq: bool = (gestor_atq != null and ("modo_entrenamiento" in gestor_atq and gestor_atq.modo_entrenamiento))
	var es_ofensivo_cancha: bool = (GameManager != null and GameManager.modo_juego_actual == GameManager.ModoJuego.ENTRENAMIENTO_OFENSIVO)
	if es_entrenamiento_atq:
		# En modo entrenamiento de tiro libre, mantener a los compañeros siempre en tres cuartos y área rival (> 3.5m)
		pos_desmarque.x = clampf(pos_desmarque.x, 3.5, 17.5)
	elif es_ofensivo_cancha:
		# En Entrenamiento Ofensivo en cancha completa, conservar bloque alto manteniendo apoyo de cierre
		pos_desmarque.x = clampf(pos_desmarque.x, -4.5, 17.5)
	
	var delta_desmarque: Vector3 = pos_desmarque - global_position
	delta_desmarque.y = 0.0
	var dist_desmarque: float = delta_desmarque.length()
	if dist_desmarque > 0.45:
		_direccion_deseada = delta_desmarque.normalized()
		sprint_activo = (_t_carrera_hueco > 0.0) or (dist_desmarque > 2.4)
	else:
		_direccion_deseada = delta_desmarque.normalized() * 0.35 if dist_desmarque > 0.08 else Vector3.ZERO
		sprint_activo = false


## Calcula la posición de cobertura defensiva combinando el ancla zonal 1-2-1, vigilancia de línea de pase y dispersión >= 2.5m
func _calcular_posicion_marcaje_defensivo(pos_balon: Vector3, es_equipo_local: bool) -> Vector3:
	var ancla_zonal: Vector3 = _obtener_ancla_zonal_rol(pos_balon, es_equipo_local, false)
	var grupo_atacantes: String = "equipo_visitante" if es_equipo_local else "equipo_local"
	var atacantes: Array[Node] = get_tree().get_nodes_in_group(grupo_atacantes)
	var arco_propio: Vector3 = Vector3(-20.0 if es_equipo_local else 20.0, 0.0, 0.0)
	
	var rol_objetivo: String = posicion_tactica
	if posicion_tactica == "ALA_IZQ":
		rol_objetivo = "ALA_DER"
	elif posicion_tactica == "ALA_DER":
		rol_objetivo = "ALA_IZQ"
	elif posicion_tactica == "CIERRE":
		rol_objetivo = "PIVOT"
	elif posicion_tactica == "PIVOT":
		rol_objetivo = "CIERRE"
	
	var atacante_asignado: Jugador3D = null
	for n: Node in atacantes:
		var atq: Jugador3D = n as Jugador3D
		if atq == null or atq.posicion_tactica == "PORTERO" or atq.tiene_posesion:
			continue
		if atq.posicion_tactica == rol_objetivo:
			atacante_asignado = atq
			break
	
	var pos_objetivo: Vector3 = ancla_zonal
	if atacante_asignado != null:
		var pos_atq: Vector3 = atacante_asignado.global_position
		var dir_arco: Vector3 = (arco_propio - pos_atq).normalized()
		# Sombra de Pase: sombrear carril de pase (52%) protegiendo lado interior hacia arco
		var sombra_pase: Vector3 = pos_balon.lerp(pos_atq, 0.52) + dir_arco * 0.85
		pos_objetivo = ancla_zonal.lerp(sombra_pase, 0.52)
	
	return _aplicar_dispersion_companeros(pos_objetivo)


## Defensa táctica 1-2-1 del equipo visitante:
## Permuta automática ante jugador superado, jockey interior y entrada paciente según distancia al arco
func _comportamiento_defensa_rival(_delta: float, pos_balon: Vector3, balon: Balon3D) -> void:
	if _t_desmarque_ofensivo > 0.0:
		_t_desmarque_ofensivo = 0.0
		es_opcion_de_pase = false
	var rivales_campo: Array[Node] = get_tree().get_nodes_in_group("equipo_visitante")
	var mas_cercano: Jugador3D = null
	var min_dist: float = 999.0
	
	for nodo: Node in rivales_campo:
		var jug: Jugador3D = nodo as Jugador3D
		if jug and jug.posicion_tactica != "PORTERO":
			var d: float = jug.global_position.distance_to(pos_balon)
			if (jug.global_position.x - pos_balon.x) < -0.55:
				d += 3.2
			if d < min_dist:
				min_dist = d
				mas_cercano = jug
	
	# CASO A: Balón libre en juego -> ÚNICAMENTE el jugador más cercano va por el balón; el resto mantiene su zona
	if not balon.esta_siendo_conducido():
		if mas_cercano == self and balon.sacador_autorizado == null:
			_estado_ia = EstadoIA.PRESIÓN
			var hacia_balon: Vector3 = pos_balon - global_position
			hacia_balon.y = 0.0
			_direccion_deseada = hacia_balon.normalized() if hacia_balon.length_squared() > 0.01 else Vector3.ZERO
			sprint_activo = true
			return
		else:
			_estado_ia = EstadoIA.COBERTURA
			var pos_marca_libre: Vector3 = _calcular_posicion_marcaje_defensivo(pos_balon, false)
			if (global_position.x - pos_balon.x) < -0.55:
				pos_marca_libre.z *= 0.55
			var delta_l: Vector3 = pos_marca_libre - global_position
			delta_l.y = 0.0
			_direccion_deseada = delta_l.normalized() if delta_l.length() > 0.45 else Vector3.ZERO
			sprint_activo = delta_l.length() > 3.0 or ((global_position.x - pos_balon.x) < -0.55)
			return
	
	# CASO B: El equipo local conduce el balón -> si el portador está en saque reglamentario, mantener distancia y zona
	var portador: Jugador3D = balon.portador_actual as Jugador3D
	if portador != null and (portador._en_posicion_saque or balon.sacador_autorizado == portador):
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false
		return
	
	if mas_cercano == self:
		_estado_ia = EstadoIA.PRESIÓN
		var P: Vector3 = portador.global_position if portador != null else pos_balon
		var G: Vector3 = Vector3(20.0, 0.0, 0.0)
		var vec_GP: Vector3 = G - P
		vec_GP.y = 0.0
		var dist_arco_def: float = vec_GP.length()
		var dir_GP: Vector3 = vec_GP.normalized() if dist_arco_def > 0.05 else Vector3(1.0, 0.0, 0.0)
		
		var dist_objetivo: float = 0.92
		var portador_frenado: bool = (portador != null and portador.velocity.length() < 1.1 and portador.puede_ser_robado())
		if dist_arco_def > 12.5 and not portador_frenado:
			# Contención jockey en mediocampo: amortigua el avance sin lanzarse al vacío
			dist_objetivo = lerpf(1.42, 1.95, clampf((dist_arco_def - 12.5) / 14.0, 0.0, 1.0))
		elif portador == null or not portador.puede_ser_robado() or _cooldown_intento_robo > 0.0:
			dist_objetivo = 1.35
		var T: Vector3 = P + dir_GP * dist_objetivo
		T.z = lerpf(T.z, T.z * 0.84, 0.5)
		if absf(P.z) > 1.2:
			T.z = clampf(T.z - signf(P.z) * 0.45, -8.8, 8.8)
		
		var hacia_T: Vector3 = T - global_position
		hacia_T.y = 0.0
		var dist_self_T: float = hacia_T.length()
		
		if dist_self_T > 0.28:
			_direccion_deseada = hacia_T.normalized()
		else:
			_direccion_deseada = Vector3.ZERO
		
		var dist_self_P: float = global_position.distance_to(P)
		if dist_self_P < dist_objetivo:
			var hacia_P: Vector3 = P - global_position
			hacia_P.y = 0.0
			if hacia_P.length_squared() > 0.001:
				var dir_P: Vector3 = hacia_P.normalized()
				var comp_radial: float = _direccion_deseada.dot(dir_P)
				if comp_radial > 0.0:
					_direccion_deseada -= dir_P * comp_radial
		
		sprint_activo = (dist_self_T > 1.8)
		
		if dist_self_P < 1.08 and _cooldown_intento_robo <= 0.0 and (portador_frenado or dist_arco_def < 9.5 or absf(P.z) > 7.8):
			if portador and portador.equipo == Equipo.LOCAL:
				_intentar_robo(portador, balon)
	else:
		_estado_ia = EstadoIA.COBERTURA
		var pos_objetivo: Vector3 = _calcular_posicion_marcaje_defensivo(pos_balon, false)
		if (global_position.x - pos_balon.x) < -0.55:
			pos_objetivo.z *= 0.55
		var delta_pos: Vector3 = pos_objetivo - global_position
		delta_pos.y = 0.0
		_direccion_deseada = delta_pos.normalized() if delta_pos.length() > 0.45 else Vector3.ZERO
		sprint_activo = delta_pos.length() > 2.8 or ((global_position.x - pos_balon.x) < -0.55)


## Defensa táctica 1-2-1 de compañeros del equipo local:
## Permuta automática ante jugador superado y recuperación por embudo central.
func _comportamiento_defensa_local(_delta: float, pos_balon: Vector3, balon: Balon3D) -> void:
	if _t_desmarque_ofensivo > 0.0:
		_t_desmarque_ofensivo = 0.0
		es_opcion_de_pase = false
	var dist_balon: float = global_position.distance_to(pos_balon)
	
	# Si el rival está ejecutando un saque reglamentario, no invadir ni perseguir hasta que el balón se juegue
	var portador_actual: Jugador3D = balon.portador_actual as Jugador3D if balon.esta_siendo_conducido() else null
	var rival_es_sacador: bool = (balon.sacador_autorizado != null and balon.sacador_autorizado.equipo == Equipo.VISITANTE) or (portador_actual != null and portador_actual.equipo == Equipo.VISITANTE and portador_actual._en_posicion_saque)
	if rival_es_sacador:
		_direccion_deseada = Vector3.ZERO
		sprint_activo = false
		return
	
	var locales: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	var absoluto_mas_cercano: Jugador3D = null
	var min_d_abs: float = 999.0
	for n: Node in locales:
		var j_loc: Jugador3D = n as Jugador3D
		if j_loc and j_loc.posicion_tactica != "PORTERO":
			var d: float = j_loc.global_position.distance_to(pos_balon)
			if (j_loc.global_position.x - pos_balon.x) * -1.0 < -0.55:
				d += 3.2
			if d < min_d_abs:
				min_d_abs = d
				absoluto_mas_cercano = j_loc
	
	# Solo presiona directamente si este compañero IA es el jugador más cercano de todo el equipo al balón suelto,
	# o si recibió la orden explícita de presión secundaria
	var debe_ir_al_balon: bool = _orden_presion_equipo or (not balon.esta_siendo_conducido() and balon.sacador_autorizado == null and absoluto_mas_cercano == self)
	
	if debe_ir_al_balon:
		_estado_ia = EstadoIA.PRESIÓN
		var hacia_b: Vector3 = pos_balon - global_position
		hacia_b.y = 0.0
		_direccion_deseada = hacia_b.normalized() if hacia_b.length_squared() > 0.01 else Vector3.ZERO
		sprint_activo = true
		if dist_balon < 1.25:
			_orden_presion_equipo = false
			if balon.esta_siendo_conducido() and _cooldown_intento_robo <= 0.0:
				var portador_vis: Jugador3D = balon.portador_actual as Jugador3D
				if portador_vis and portador_vis.equipo == Equipo.VISITANTE:
					_intentar_robo(portador_vis, balon)
	else:
		_estado_ia = EstadoIA.COBERTURA
		var pos_marca: Vector3 = _calcular_posicion_marcaje_defensivo(pos_balon, true)
		if (global_position.x - pos_balon.x) * -1.0 < -0.55:
			pos_marca.z *= 0.55
		var delta_pos: Vector3 = pos_marca - global_position
		delta_pos.y = 0.0
		_direccion_deseada = delta_pos.normalized() if delta_pos.length() > 0.45 else Vector3.ZERO
		sprint_activo = delta_pos.length() > 2.8 or ((global_position.x - pos_balon.x) * -1.0 < -0.55)


func _obtener_balon_juego() -> Balon3D:
	if _balon_referencia != null and is_instance_valid(_balon_referencia):
		return _balon_referencia
	if is_inside_tree() and get_tree() != null:
		var balones: Array[Node] = get_tree().get_nodes_in_group("balon")
		if not balones.is_empty():
			return balones[0] as Balon3D
	return null


## Calcula la repulsión antipenetración y mantiene el radio de dispersión mínimo de 2.5m entre compañeros
func _calcular_separacion() -> Vector3:
	if es_controlado or _en_posicion_saque or tiene_balon_en_manos or not is_inside_tree() or get_tree() == null:
		return Vector3.ZERO
	
	var empuje: Vector3 = Vector3.ZERO
	var todos_jugadores: Array[Node] = get_tree().get_nodes_in_group("jugadores_futsal")
	
	for nodo: Node in todos_jugadores:
		if nodo == self or not (nodo is Jugador3D):
			continue
		var otro: Jugador3D = nodo as Jugador3D
		if otro.posicion_tactica == "PORTERO":
			continue
		var diff: Vector3 = global_position - otro.global_position
		diff.y = 0.0
		var d: float = diff.length()
		if d <= 0.0001:
			continue
		
		# Entre compañeros del mismo equipo aplicamos el radio de dispersión táctico (>= 2.5 metros)
		var es_companero: bool = (otro.equipo == equipo)
		var radio_objetivo: float = radio_dispersion_companeros if es_companero else radio_separacion
		
		if d < radio_objetivo:
			var peso: float = 1.15 if (es_companero or otro.es_controlado) else 0.55
			var magnitud: float = ((radio_objetivo - d) / radio_objetivo) * fuerza_separacion * peso
			empuje += diff.normalized() * magnitud
	
	return empuje


func _aplicar_movimiento(delta: float) -> void:
	# 1. BLOQUEO TOTAL DE TRASLACIÓN DEL PORTERO CON BALÓN EN MANOS (SOLUCIÓN AL AUTOGOL ILÓGICO):
	# Cuando el arquero tiene el balón en manos, velocity = Vector3.ZERO y el joystick SOLO rota su orientación visual.
	if tiene_balon_en_manos or _estado == EstadoJugador.ESTADO_PORTERO_MANOS:
		velocity = Vector3.ZERO
		var dir_campo_x: float = 1.0 if equipo == Equipo.LOCAL else -1.0
		var angulo_base_campo: float = atan2(-dir_campo_x, 0.0)
		if _direccion_deseada.length_squared() > 0.01:
			# Permitir rotar a izquierda/derecha hacia la cancha sin girar nunca hacia adentro de su propio arco
			var dir_apuntado: Vector3 = _direccion_deseada
			if equipo == Equipo.LOCAL:
				dir_apuntado.x = maxf(0.25, dir_apuntado.x)
			else:
				dir_apuntado.x = minf(-0.25, dir_apuntado.x)
			dir_apuntado = dir_apuntado.normalized()
			var angulo_apuntado_gk: float = atan2(-dir_apuntado.x, -dir_apuntado.z)
			rotation.y = lerp_angle(rotation.y, angulo_apuntado_gk, clampf(velocidad_giro * delta, 0.0, 1.0))
		else:
			rotation.y = lerp_angle(rotation.y, angulo_base_campo, clampf(8.0 * delta, 0.0, 1.0))
		return
	
	# Bloqueo total de movimiento y orientación cuando el arquero está en compromiso de suelo o estrella
	if (posicion_tactica == "PORTERO" or es_arquero) and _arquero_en_compromiso_suelo() and _tiempo_dive_activo <= 0.0:
		if pose_arquero_actual in [PoseArquero.CAIDA_LATERAL, PoseArquero.DESPLIEGUE_L, PoseArquero.LA_CRUZ, PoseArquero.INCORPORACION_SUELO]:
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			global_position.z = clampf(global_position.z, -1.48, 1.48)
		else:
			velocity = Vector3.ZERO
		return
	
	# 2. BLOQUEO DE TRASLACIÓN EN SAQUE DE CENTRO Y REANUDACIONES DETENIDAS:
	# El sacador no puede caminar ni conducir; el joystick solo rota al jugador para apuntar el pase obligatorio.
	if _en_posicion_saque:
		global_position = _pos_anclaje_saque
		velocity = Vector3.ZERO
		var gestor_saque: Node = get_tree().get_first_node_in_group("gestor_partido")
		var es_entrenamiento_saque: bool = (gestor_saque != null and ("modo_entrenamiento" in gestor_saque and gestor_saque.modo_entrenamiento))
		if not es_entrenamiento_saque and _direccion_deseada.length_squared() > 0.01:
			var angulo_apuntado: float = atan2(-_direccion_deseada.x, -_direccion_deseada.z)
			rotation.y = lerp_angle(rotation.y, angulo_apuntado, clampf(velocidad_giro * delta, 0.0, 1.0))
		return
	
	# Velocidad y aceleración calibradas con factores normalizados de sub-atributos (velocidad y aceleración)
	var f_vel: float = factor_stat(velocidad)
	var f_acel: float = factor_stat(aceleracion)
	var vel_trote: float = lerpf(3.4, 4.8, f_vel)
	var vel_sprint: float = lerpf(5.2, 7.3, f_vel)
	if estamina_actual < 50.0:
		vel_sprint *= lerpf(0.84, 1.0, clampf(estamina_actual / 50.0, 0.0, 1.0))
	var vel_max_efectiva: float = vel_sprint if sprint_activo else vel_trote
	var acel_base: float = lerpf(9.0, 18.0, f_acel)
	if _t_windup_accion > 0.0 and tiene_posesion:
		vel_max_efectiva *= 0.42
	elif _t_parada_rapida > 0.0 and tiene_posesion:
		vel_max_efectiva = 0.45
	elif _t_impulso_toque_certero > 0.0 and tiene_posesion:
		vel_max_efectiva = maxf(vel_max_efectiva, vel_sprint * 1.22)
		acel_base *= 1.40
	elif _apretar_defensivo_activo and es_controlado and not tiene_posesion:
		vel_max_efectiva = lerpf(vel_trote * 0.92, vel_sprint * 0.82, f_vel)
		acel_base *= 1.32
	
	# Solo reducir velocidad si el jugador está aturdido tras fallar una barrida
	if _t_aturdimiento > 0.0:
		vel_max_efectiva *= 0.35
	
	# Impulso lateral explosivo de parada/achique (Dive / Split-step) del portero
	if posicion_tactica == "PORTERO" and _tiempo_dive_activo > 0.0:
		_tiempo_dive_activo -= delta
		vel_max_efectiva = maxf(vel_max_efectiva, _velocidad_dive_actual)
		
		# Cancelar estirada al alcanzar target_z, rebasar 1.48m o si el balón rebotó/pasó
		var paso_target: bool = (_lado_dive > 0.0 and global_position.z >= _target_z_dive) or (_lado_dive < 0.0 and global_position.z <= _target_z_dive)
		var excedio_limite: bool = absf(global_position.z) >= 1.48
		var balon_paso_o_reboto: bool = false
		var b_chk: Balon3D = _obtener_balon_juego()
		if b_chk != null and is_instance_valid(b_chk):
			if equipo == Equipo.LOCAL and b_chk.linear_velocity.x > 0.5:
				balon_paso_o_reboto = true
			elif equipo == Equipo.VISITANTE and b_chk.linear_velocity.x < -0.5:
				balon_paso_o_reboto = true
			if equipo == Equipo.LOCAL and b_chk.global_position.x < global_position.x - 0.2:
				balon_paso_o_reboto = true
			elif equipo == Equipo.VISITANTE and b_chk.global_position.x > global_position.x + 0.2:
				balon_paso_o_reboto = true
		
		if paso_target or excedio_limite or balon_paso_o_reboto:
			if pose_arquero_actual in [PoseArquero.CAIDA_LATERAL, PoseArquero.DESPLIEGUE_L, PoseArquero.LA_CRUZ, PoseArquero.INCORPORACION_SUELO]:
				velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
				global_position.z = clampf(global_position.z, -1.48, 1.48)
			else:
				velocity.z = 0.0
			_velocidad_dive_actual = 0.0
			_tiempo_dive_activo = 0.0
	
	var vel_horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	
	if posicion_tactica == "PORTERO" and _tiempo_dive_activo > 0.0:
		vel_horizontal.z = lerpf(vel_horizontal.z, _velocidad_dive_actual * _lado_dive, clampf(18.0 * delta, 0.0, 1.0))
		if en_duelo_penal_arquero:
			if absf(global_position.x - _x_guardia_penal_base) >= 1.08:
				velocity.x = 0.0
				vel_horizontal.x = 0.0
			else:
				vel_horizontal.x = velocity.x
		else:
			vel_horizontal.x = vel_horizontal.x * 0.35
		if absf(global_position.z) >= 1.48 or (_lado_dive != 0.0 and ((_lado_dive > 0.0 and global_position.z >= _target_z_dive) or (_lado_dive < 0.0 and global_position.z <= _target_z_dive))):
			if pose_arquero_actual in [PoseArquero.CAIDA_LATERAL, PoseArquero.DESPLIEGUE_L, PoseArquero.LA_CRUZ, PoseArquero.INCORPORACION_SUELO]:
				vel_horizontal.z = move_toward(vel_horizontal.z, 0.0, 14.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
				global_position.z = clampf(global_position.z, -1.48, 1.48)
			else:
				vel_horizontal.z = 0.0
				velocity.z = 0.0
			_tiempo_dive_activo = 0.0
	elif _direccion_deseada.length_squared() > 0.01:
		var dir_mov_efectiva: Vector3 = _direccion_deseada
		if _apretar_defensivo_activo and es_controlado and not tiene_posesion:
			var nodo_b_match: Balon3D = _obtener_balon_juego()
			if nodo_b_match != null and is_instance_valid(nodo_b_match) and global_position.distance_to(nodo_b_match.global_position) > 1.65:
				var arco_propio: Vector3 = Vector3(-19.2 if equipo == Equipo.LOCAL else 19.2, 0.0, 0.0)
				var linea_sombra: Vector3 = nodo_b_match.global_position.lerp(arco_propio, 0.24) - global_position
				linea_sombra.y = 0.0
				if linea_sombra.length_squared() > 0.16:
					dir_mov_efectiva = (_direccion_deseada * 0.84 + linea_sombra.normalized() * 0.16).normalized()
		var vel_objetivo: Vector3 = dir_mov_efectiva * vel_max_efectiva
		vel_horizontal = vel_horizontal.move_toward(vel_objetivo, acel_base * delta)
		
		if posicion_tactica != "PORTERO":
			var angulo_objetivo: float = atan2(-_direccion_deseada.x, -_direccion_deseada.z)
			if _estado == EstadoJugador.CONTENIENDO and (not sprint_activo or _apretar_defensivo_activo) and vel_horizontal.length() < 4.4:
				var nodo_b_jockey: Balon3D = _obtener_balon_juego()
				if nodo_b_jockey != null and is_instance_valid(nodo_b_jockey):
					var dir_bj: Vector3 = nodo_b_jockey.global_position - global_position
					dir_bj.y = 0.0
					if dir_bj.length_squared() > 0.04:
						angulo_objetivo = atan2(-dir_bj.x, -dir_bj.z)
			var giro_efectivo: float = lerpf(12.0, 22.0, factor_stat(drible)) if tiene_posesion else (velocidad_giro * 1.25 if _apretar_defensivo_activo else velocidad_giro)
			if tiene_posesion and not sprint_activo and not _en_posicion_saque:
				giro_efectivo *= 1.38
			rotation.y = lerp_angle(rotation.y, angulo_objetivo, clampf(giro_efectivo * delta, 0.0, 1.0))
	else:
		vel_horizontal = vel_horizontal.move_toward(Vector3.ZERO, 30.0 * delta)
		if (es_opcion_de_pase or _estado_ia == EstadoIA.DESMARQUE_APOYO or _estado_ia == EstadoIA.COBERTURA or _estado == EstadoJugador.CONTENIENDO) and not es_controlado:
			var nodo_b: Balon3D = _obtener_balon_juego()
			if nodo_b != null and is_instance_valid(nodo_b):
				var dir_b: Vector3 = nodo_b.global_position - global_position
				dir_b.y = 0.0
				if dir_b.length_squared() > 0.04:
					var ang_b: float = atan2(-dir_b.x, -dir_b.z)
					rotation.y = lerp_angle(rotation.y, ang_b, clampf(velocidad_giro * delta, 0.0, 1.0))
	
	var empuje_sep: Vector3 = _calcular_separacion()
	vel_horizontal += empuje_sep
	
	var vel_max_clamp: float = vel_max_efectiva * (1.20 if (posicion_tactica == "PORTERO" and _tiempo_dive_activo > 0.0) else 1.08)
	if vel_horizontal.length() > vel_max_clamp:
		vel_horizontal = vel_horizontal.normalized() * vel_max_clamp
	
	velocity.x = vel_horizontal.x
	velocity.z = vel_horizontal.z


## Animación procedural de extremidades con técnica real de Portero de Fútsal:
## - ACHIQUE_CRUZ_K: Posición de Cruz / "K" (Técnica Canaria) en 1vs1 (pierna extendida lateral, rodilla opuesta en tierra bloqueando caño, torso erguido y brazos abiertos).
## - ATAJADA_BAJA: Atajada con pies y piernas estilo Hockey (abanico/espagat proyectando el pie hacia el poste, sin vuelo de manos).
## - ATAJADA_MEDIA: Bloqueo de pecho / rostro con torso rígido sin recepción de manos.
## - ESTADO_PORTERO_MANOS / SAQUE_MANO: Posesión fija en manos con rotación de apuntado y lanzamiento manual.
func _animar_extremidades(delta: float) -> void:
	# Barrera de tiro libre: postura protectora compacta (0 T-pose)
	if en_pose_barrera:
		if esqueleto_humanoide != null:
			_actualizar_pose_esqueleto_barrera(delta)
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.0, delta * 14.0)
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.0, delta * 14.0)
		_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.42, delta * 14.0)
		_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.42, delta * 14.0)
		_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, -0.24, delta * 14.0)
		_ang_brazo_der_z = lerpf(_ang_brazo_der_z, 0.24, delta * 14.0)
		_sincronizar_articulaciones_actuales(pivote_pierna_izq != null)
		return

	var tiene_pivotes_legacy: bool = (
		pivote_pierna_izq != null
		and pivote_pierna_der != null
		and pivote_brazo_izq != null
		and pivote_brazo_der != null
	)
	if not tiene_pivotes_legacy and esqueleto_humanoide == null:
		return

	var vel_plana: float = Vector2(velocity.x, velocity.z).length()

	# ==========================================================================
	# A. ANIMACIONES REGLAMENTARIAS DEL PORTERO DE FÚTSAL
	# ==========================================================================
	if posicion_tactica == "PORTERO" and _estado != EstadoJugador.ENTRADA:
		# Si NO tiene el balón en las manos, orientar siempre el cuerpo hacia el balón;
		# si tiene el balón en las manos (ESTADO_PORTERO_MANOS), respetar la rotación del joystick calculada en _aplicar_movimiento
		if not tiene_balon_en_manos and _estado != EstadoJugador.ESTADO_PORTERO_MANOS:
			var b_mira: Balon3D = _obtener_balon_juego()
			var dir_mira_gk: Vector3 = Vector3(1.0 if equipo == Equipo.LOCAL else -1.0, 0.0, 0.0)
			if b_mira != null and is_instance_valid(b_mira):
				var hacia_b: Vector3 = b_mira.global_position - global_position
				hacia_b.y = 0.0
				if hacia_b.length_squared() > 0.04:
					dir_mira_gk = hacia_b.normalized()
			if not _arquero_en_compromiso_suelo():
				rotation.y = lerp_angle(rotation.y, atan2(-dir_mira_gk.x, -dir_mira_gk.z), clampf(18.0 * delta, 0.0, 1.0))

		# Actualizar esqueleto procedural humanoide Mixamo
		if esqueleto_humanoide != null:
			_actualizar_pose_esqueleto_arquero(delta)

		# 1. Estado SAQUE_MANO (lanzamiento manual con el brazo para saques de meta y distribución rápida)
		if _estado == EstadoJugador.SAQUE_MANO or _t_anim_saque_mano > 0.0:
			var progreso_saque: float = 1.0 - clampf(_t_anim_saque_mano / 0.38, 0.0, 1.0)
			var arco_brazo: float = sin(progreso_saque * PI)
			_ang_brazo_der_x = lerpf(-0.95, 1.65, progreso_saque)
			_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.25, delta * 15.0)
			_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.45 - arco_brazo * 0.5, delta * 15.0)
			_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.25, delta * 15.0)
			_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.48 * arco_brazo, delta * 15.0)
			_ang_pierna_der_x = lerpf(_ang_pierna_der_x, -0.38 * arco_brazo, delta * 15.0)
			_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.0, delta * 15.0)
			_ang_pierna_der_z = lerpf(_ang_pierna_der_z, 0.0, delta * 15.0)
			_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.25 * arco_brazo, delta * 15.0)
			_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.35 * arco_brazo, delta * 15.0)
			if visual:
				visual.rotation.x = lerpf(visual.rotation.x, -0.18 * arco_brazo, delta * 15.0)
				visual.rotation.z = lerpf(visual.rotation.z, 0.0, delta * 15.0)
				visual.position.y = lerpf(visual.position.y, 0.0, delta * 15.0)
			_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
			return

		# 2. Estado ACHIQUE_CRUZ_K: Posición de Cruz / "K" (Técnica Canaria) en 1vs1 (< 5m en el área)
		if _estado == EstadoJugador.ACHIQUE_CRUZ_K or _en_achique_cruz_k:
			var extiende_izq: bool = (_lado_atajada >= 0.0)
			if extiende_izq:
				# Pierna izquierda extendida hacia el costado y rodilla derecha en el suelo bloqueando el túnel entrepiernas
				_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.18, delta * 18.0)
				_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 1.08, delta * 18.0)
				_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.96, delta * 18.0)
				_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.22, delta * 18.0)
				_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.10, delta * 18.0)
				_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -1.15, delta * 18.0)
			else:
				# Pierna derecha extendida hacia el costado y rodilla izquierda en el suelo bloqueando el túnel entrepiernas
				_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.18, delta * 18.0)
				_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -1.08, delta * 18.0)
				_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.96, delta * 18.0)
				_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.22, delta * 18.0)
				_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.10, delta * 18.0)
				_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -1.15, delta * 18.0)

			# Torso recto erguido y brazos abiertos en cruz cubriendo ángulos altos y medios
			_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.35, delta * 18.0)
			_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.35, delta * 18.0)
			_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.96, delta * 18.0)
			_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.96, delta * 18.0)
			if visual:
				visual.rotation.x = lerpf(visual.rotation.x, -0.03, delta * 18.0)
				visual.rotation.z = lerpf(visual.rotation.z, 0.0, delta * 18.0)
				visual.position.y = lerpf(visual.position.y, -0.32, delta * 18.0)
			_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
			return

		# 3. Estados ATAJADA_BAJA (Pies/Piernas Estilo Hockey - Abanico/Espagat) y ATAJADA_MEDIA (Bloqueo Pecho/Rostro)
		if _estado == EstadoJugador.ATAJADA_BAJA or _estado == EstadoJugador.ATAJADA_MEDIA or _t_anim_atajada > 0.0 or _t_bloqueo_recuperacion_suelo > 0.0:
			if _estado == EstadoJugador.ATAJADA_MEDIA or _tipo_atajada_actual == EstadoJugador.ATAJADA_MEDIA:
				# Bloqueo con Pecho / Rostro: torso rígido frontal, brazos abiertos/atrás protegiendo sin recepción de manos
				_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.18, delta * 18.0)
				_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.18, delta * 18.0)
				_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.68, delta * 18.0)
				_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.68, delta * 18.0)
				_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.28, delta * 18.0)
				_ang_pierna_der_x = lerpf(_ang_pierna_der_x, -0.22, delta * 18.0)
				_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.32, delta * 18.0)
				_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.32, delta * 18.0)
				_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.25, delta * 18.0)
				_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.25, delta * 18.0)
				if visual:
					visual.rotation.x = lerpf(visual.rotation.x, -0.05, delta * 18.0)
					visual.rotation.z = lerpf(visual.rotation.z, 0.0, delta * 18.0)
					visual.position.y = lerpf(visual.position.y, -0.06, delta * 18.0)
			else:
				# Atajada con Pies y Piernas (Estilo Hockey / Espagat proyectando el pie hacia el poste, sin lanzarse de manos)
				var proyecta_izq: bool = (_lado_atajada >= 0.0)
				if proyecta_izq:
					_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.42, delta * 20.0)
					_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 1.25, delta * 20.0)
					_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.72, delta * 20.0)
					_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.38, delta * 20.0)
					_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.08, delta * 20.0)
					_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.85, delta * 20.0)
				else:
					_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.42, delta * 20.0)
					_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -1.25, delta * 20.0)
					_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.72, delta * 20.0)
					_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.38, delta * 20.0)
					_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.08, delta * 20.0)
					_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.85, delta * 20.0)

				# Brazos equilibrando a media altura (sin estirarse hacia el suelo como en Fútbol 11)
				_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.40, delta * 18.0)
				_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.40, delta * 18.0)
				_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.78, delta * 18.0)
				_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.78, delta * 18.0)
				if visual:
					var en_suelo: bool = (pose_arquero_actual in [PoseArquero.CAIDA_LATERAL, PoseArquero.DESPLIEGUE_L, PoseArquero.INCORPORACION_SUELO] or _t_bloqueo_recuperacion_suelo > 0.0)
					var pos_y_suelo: float = -0.22 if pose_arquero_actual == PoseArquero.INCORPORACION_SUELO else (-0.42 if en_suelo else -0.28)
					var rot_z_suelo: float = (_lado_atajada * 0.18) if pose_arquero_actual == PoseArquero.INCORPORACION_SUELO else (_lado_atajada * 0.42 if en_suelo else 0.0)
					visual.rotation.x = lerpf(visual.rotation.x, -0.08, delta * 16.0)
					visual.rotation.z = lerpf(visual.rotation.z, rot_z_suelo, delta * 18.0)
					visual.position.y = lerpf(visual.position.y, pos_y_suelo, delta * 18.0)
			_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
			return

		# 4. Estado IDLE_ARQUERO y ESTADO_PORTERO_MANOS
		_fase_carrera = fmod(_fase_carrera + delta * (4.2 + vel_plana * 1.8), TAU)
		var balanceo_lat: float = sin(_fase_carrera) if not tiene_balon_en_manos else 0.0
		var balon_actual: Balon3D = _obtener_balon_juego()
		var seg_balon_z: float = clampf((balon_actual.global_position.z - global_position.z) * 0.08, -0.14, 0.14) if (balon_actual and not tiene_balon_en_manos) else 0.0

		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.26 + balanceo_lat * 0.12, delta * 12.0)
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, -0.26 - balanceo_lat * 0.12, delta * 12.0)
		_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.15, delta * 12.0)
		_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.15, delta * 12.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.32, delta * 12.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.32, delta * 12.0)

		if tiene_balon_en_manos or _estado == EstadoJugador.ESTADO_PORTERO_MANOS:
			_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 1.05, delta * 12.0)
			_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 1.05, delta * 12.0)
			_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.12, delta * 12.0)
			_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.12, delta * 12.0)
			_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.65, delta * 12.0)
			_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.65, delta * 12.0)
			if visual:
				visual.rotation.x = lerpf(visual.rotation.x, -0.04, delta * 12.0)
				visual.rotation.z = lerpf(visual.rotation.z, 0.0, delta * 12.0)
				visual.position.y = lerpf(visual.position.y, 0.0, delta * 12.0)
		else:
			_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.52 + balanceo_lat * 0.08, delta * 12.0)
			_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.52 - balanceo_lat * 0.08, delta * 12.0)
			_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.44, delta * 12.0)
			_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.44, delta * 12.0)
			_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.48, delta * 12.0)
			_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.48, delta * 12.0)
			if visual:
				visual.rotation.x = lerpf(visual.rotation.x, -0.14, delta * 10.0)
				visual.rotation.z = lerpf(visual.rotation.z, balanceo_lat * 0.06 + seg_balon_z, delta * 10.0)
				visual.position.y = lerpf(visual.position.y, abs(cos(_fase_carrera)) * 0.025, delta * 12.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# Resetear rotaciones Z laterales para jugadores de campo o durante ENTRADA
	_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.0, delta * 12.0)
	_ang_pierna_der_z = lerpf(_ang_pierna_der_z, 0.0, delta * 12.0)
	_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.0, delta * 12.0)
	_ang_brazo_der_z = lerpf(_ang_brazo_der_z, 0.0, delta * 12.0)
	inclinacion_golpeo_tl = move_toward(inclinacion_golpeo_tl, 0.0, delta * 1.65)
	if visual:
		visual.rotation.z = lerpf(visual.rotation.z, inclinacion_golpeo_tl, clampf(delta * 16.0, 0.0, 1.0))

	# ==========================================================================
	# B. ANIMACIONES DE JUGADORES DE CAMPO (Y TROTE DE ENTRADA)
	# ==========================================================================
	# 1. Pose de barrida deslizante
	if _en_barrida:
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 1.15, delta * 18.0)
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, -0.55, delta * 18.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.10, delta * 18.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.95, delta * 18.0)
		_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, -0.7, delta * 18.0)
		_ang_brazo_der_x = lerpf(_ang_brazo_der_x, -0.7, delta * 18.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, 0.42, delta * 16.0)
			visual.position.y = lerpf(visual.position.y, -0.18, delta * 16.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 1b. Pose compacta de Barrera de Tiro Libre (hombro con hombro protegiendo zona media/baja + salto reactivo)
	if en_pose_barrera:
		var offset_y_barrera: float = 0.0
		var flex_rodilla_barrera: float = -0.22
		if _t_salto_barrera >= 0.0:
			_t_salto_barrera += delta
			if _t_salto_barrera < _retraso_salto_barrera:
				offset_y_barrera = -0.05
				flex_rodilla_barrera = -0.42
			else:
				var t_aire: float = _t_salto_barrera - _retraso_salto_barrera
				if t_aire <= _duracion_salto_barrera:
					var fase_s: float = clampf(t_aire / _duracion_salto_barrera, 0.0, 1.0)
					offset_y_barrera = sin(fase_s * PI) * _altura_max_salto_barrera
					flex_rodilla_barrera = -0.12
				else:
					_t_salto_barrera = -1.0
		if area_torso_piernas_cabeza != null:
			area_torso_piernas_cabeza.position.y = maxf(0.0, offset_y_barrera)
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.14, delta * 14.0)
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.14, delta * 14.0)
		_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.04, delta * 14.0)
		_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.04, delta * 14.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, flex_rodilla_barrera, delta * 14.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, flex_rodilla_barrera, delta * 14.0)
		_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.36, delta * 14.0)
		_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.36, delta * 14.0)
		_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, -0.22, delta * 14.0)
		_ang_brazo_der_z = lerpf(_ang_brazo_der_z, 0.22, delta * 14.0)
		_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.85, delta * 14.0)
		_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.85, delta * 14.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, -0.05, delta * 14.0)
			visual.position.y = lerpf(visual.position.y, offset_y_barrera, delta * 20.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 1c. Carrera previa de Tiro Libre (zancada rítmica acelerada hacia el balón)
	if _en_carrera_tiro_libre:
		_fase_carrera = fmod(_fase_carrera + delta * 17.5, TAU)
		var onda_tl: float = sin(_fase_carrera)
		_ang_pierna_izq_x = onda_tl * 0.82
		_ang_pierna_der_x = -onda_tl * 0.82
		_ang_rodilla_izq_x = -clampf(0.24 + maxf(0.0, -onda_tl) * 0.82, 0.16, 1.05)
		_ang_rodilla_der_x = -clampf(0.24 + maxf(0.0, onda_tl) * 0.82, 0.16, 1.05)
		_ang_brazo_izq_x = -onda_tl * 0.68
		_ang_brazo_der_x = onda_tl * 0.68
		_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.65, delta * 16.0)
		_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.65, delta * 16.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, -0.11, delta * 16.0)
			visual.position.y = abs(cos(_fase_carrera)) * 0.042
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 1d. Wind-up técnico previo al golpeo (Impresionante / Tiro preparado con pierna armada)
	if _t_windup_accion > 0.0 and _duracion_windup_accion > 0.001:
		var progreso_wu: float = 1.0 - clampf(_t_windup_accion / _duracion_windup_accion, 0.0, 1.0)
		var factor_arco_wu: float = clampf(progreso_wu * 1.35, 0.0, 1.0) * (1.28 if _windup_es_impresionante else 0.92)
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, -0.92 * factor_arco_wu, delta * 18.0)
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.34 * factor_arco_wu, delta * 18.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.78 * factor_arco_wu, delta * 18.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.22, delta * 18.0)
		_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.56 * factor_arco_wu, delta * 18.0)
		_ang_brazo_der_x = lerpf(_ang_brazo_der_x, -0.44 * factor_arco_wu, delta * 18.0)
		_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.36 if _windup_es_impresionante else 0.18, delta * 18.0)
		_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.36 if _windup_es_impresionante else -0.18, delta * 18.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, -0.10 if _windup_es_impresionante else -0.04, delta * 16.0)
			visual.position.y = lerpf(visual.position.y, -0.02, delta * 16.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 2. Animación de patada (tiro / pase / saque de banda con el pie)
	if _t_anim_patada > 0.0:
		var fase_patada: float = sin((_t_anim_patada / 0.28) * PI)
		_ang_pierna_der_x = fase_patada * 1.25
		_ang_pierna_izq_x = -fase_patada * 0.35
		_ang_rodilla_der_x = -maxf(0.0, -fase_patada) * 0.65
		_ang_rodilla_izq_x = -0.22 * absf(fase_patada)
		_ang_brazo_izq_x = fase_patada * 0.75
		_ang_brazo_der_x = -fase_patada * 0.55
		if absf(inclinacion_golpeo_tl) > 0.08:
			_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.88, delta * 22.0)
			_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.82, delta * 22.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, 0.08 * fase_patada, delta * 15.0)
			visual.position.y = lerpf(visual.position.y, 0.0, delta * 15.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 2a-1. Pose procedural de Pisada de balón con la suela (control o recorte de futsal)
	if _t_pose_pisada_suela > 0.0:
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.56, delta * 22.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.68, delta * 22.0)
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, -0.14, delta * 20.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.24, delta * 20.0)
		_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.28, delta * 18.0)
		_ang_brazo_der_x = lerpf(_ang_brazo_der_x, -0.20, delta * 18.0)
		_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.34, delta * 18.0)
		_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.34, delta * 18.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, -0.12, delta * 18.0)
			visual.position.y = lerpf(visual.position.y, -0.04, delta * 18.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 2a-2. Pose procedural de Quiebre / La Croqueta (toque rápido de interior a interior)
	if _t_pose_croqueta > 0.0:
		var prog_cr: float = 1.0 - clampf(_t_pose_croqueta / 0.28, 0.0, 1.0)
		var onda_cr: float = sin(prog_cr * TAU) * _lado_croqueta
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.22 + onda_cr * 0.14, delta * 24.0)
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.22 - onda_cr * 0.14, delta * 24.0)
		_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.32 * onda_cr, delta * 24.0)
		_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.32 * onda_cr, delta * 24.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.34, delta * 22.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.34, delta * 22.0)
		_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.44, delta * 18.0)
		_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.44, delta * 18.0)
		if visual:
			visual.rotation.z = lerpf(visual.rotation.z, -_lado_croqueta * 0.18, delta * 20.0)
			visual.position.y = lerpf(visual.position.y, -0.05, delta * 18.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 2b. Postura defensiva Jockey (rodillas flexionadas, centro de gravedad bajo, balanceo lateral)
	if _estado == EstadoJugador.CONTENIENDO and (not sprint_activo or _apretar_defensivo_activo) and not _en_posicion_saque and vel_plana < 4.4:
		if vel_plana > 0.25:
			_fase_carrera = fmod(_fase_carrera + delta * (5.2 + vel_plana * 2.2), TAU)
		var onda_jk: float = sin(_fase_carrera) if vel_plana > 0.25 else 0.0
		_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.18 + onda_jk * 0.22, delta * 12.0)
		_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.18 - onda_jk * 0.22, delta * 12.0)
		_ang_pierna_izq_z = lerpf(_ang_pierna_izq_z, 0.16, delta * 12.0)
		_ang_pierna_der_z = lerpf(_ang_pierna_der_z, -0.16, delta * 12.0)
		_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.36 - maxf(0.0, onda_jk) * 0.08, delta * 12.0)
		_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.36 - maxf(0.0, -onda_jk) * 0.08, delta * 12.0)
		_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.34, delta * 12.0)
		_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.34, delta * 12.0)
		_ang_brazo_izq_z = lerpf(_ang_brazo_izq_z, 0.28, delta * 12.0)
		_ang_brazo_der_z = lerpf(_ang_brazo_der_z, -0.28, delta * 12.0)
		_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.62, delta * 12.0)
		_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.62, delta * 12.0)
		if visual:
			visual.rotation.x = lerpf(visual.rotation.x, -0.14, delta * 12.0)
			visual.position.y = lerpf(visual.position.y, -0.07 + absf(onda_jk) * 0.02, delta * 12.0)
		_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)
		return

	# 3. Ciclo de carrera / trote de ENTRADA / conducción vs reposo
	if vel_plana > 0.2 and not _en_posicion_saque:
		var frec_zancada: float = 5.5 + vel_plana * 2.1
		_fase_carrera = fmod(_fase_carrera + delta * frec_zancada, TAU)
		var onda: float = sin(_fase_carrera)
		var amp_pierna: float = clampf(0.25 + vel_plana * 0.11, 0.25, 0.92)
		var amp_brazo: float = amp_pierna * 0.78

		_ang_pierna_izq_x = onda * amp_pierna
		_ang_pierna_der_x = -onda * amp_pierna
		_ang_rodilla_izq_x = -clampf(0.18 + maxf(0.0, -onda) * 0.75, 0.12, 0.95)
		_ang_rodilla_der_x = -clampf(0.18 + maxf(0.0, onda) * 0.75, 0.12, 0.95)
		_ang_brazo_izq_x = -onda * amp_brazo
		_ang_brazo_der_x = onda * amp_brazo
		_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.58, delta * 10.0)
		_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.58, delta * 10.0)

		if visual:
			var inclinacion_carrera: float = -0.09 if sprint_activo else -0.05
			visual.rotation.x = lerpf(visual.rotation.x, inclinacion_carrera, delta * 10.0)
			visual.position.y = abs(cos(_fase_carrera)) * 0.038
	else:
		if _en_posicion_saque:
			_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.08, delta * 10.0)
			_ang_pierna_der_x = lerpf(_ang_pierna_der_x, -0.10, delta * 10.0)
			_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, -0.12, delta * 10.0)
			_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, -0.12, delta * 10.0)
			_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.14, delta * 10.0)
			_ang_brazo_der_x = lerpf(_ang_brazo_der_x, -0.10, delta * 10.0)
			_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.36, delta * 10.0)
			_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.36, delta * 10.0)
			if visual:
				visual.rotation.x = lerpf(visual.rotation.x, -0.05, delta * 10.0)
				visual.position.y = lerpf(visual.position.y, 0.0, delta * 10.0)
		else:
			_ang_pierna_izq_x = lerpf(_ang_pierna_izq_x, 0.0, delta * 12.0)
			_ang_pierna_der_x = lerpf(_ang_pierna_der_x, 0.0, delta * 12.0)
			_ang_rodilla_izq_x = lerpf(_ang_rodilla_izq_x, 0.0, delta * 12.0)
			_ang_rodilla_der_x = lerpf(_ang_rodilla_der_x, 0.0, delta * 12.0)
			_ang_brazo_izq_x = lerpf(_ang_brazo_izq_x, 0.0, delta * 12.0)
			_ang_brazo_der_x = lerpf(_ang_brazo_der_x, 0.0, delta * 12.0)
			_ang_codo_izq_z = lerpf(_ang_codo_izq_z, 0.28, delta * 12.0)
			_ang_codo_der_z = lerpf(_ang_codo_der_z, -0.28, delta * 12.0)

			if visual:
				visual.rotation.x = lerpf(visual.rotation.x, 0.0, delta * 12.0)
				visual.position.y = lerpf(visual.position.y, 0.0, delta * 12.0)

	_sincronizar_articulaciones_actuales(tiene_pivotes_legacy)


func _sincronizar_articulaciones_actuales(tiene_pivotes_legacy: bool) -> void:
	if esqueleto_humanoide != null and posicion_tactica != "PORTERO":
		_aplicar_pose_esqueleto_actual()
	if tiene_pivotes_legacy:
		pivote_pierna_izq.rotation.x = _ang_pierna_izq_x
		pivote_pierna_der.rotation.x = _ang_pierna_der_x
		pivote_pierna_izq.rotation.z = _ang_pierna_izq_z
		pivote_pierna_der.rotation.z = _ang_pierna_der_z
		pivote_brazo_izq.rotation.x = _ang_brazo_izq_x
		pivote_brazo_der.rotation.x = _ang_brazo_der_x
		pivote_brazo_izq.rotation.z = _ang_brazo_izq_z
		pivote_brazo_der.rotation.z = _ang_brazo_der_z


func get_media_ovr() -> int:
	if posicion_tactica == "PORTERO":
		var media_gk: float = (
			gk_reflejos * 0.28 +
			gk_posicionamiento * 0.24 +
			gk_alcance_achique * 0.22 +
			gk_bloqueo_control * 0.14 +
			gk_juego_pies * 0.07 +
			gk_saque * 0.05
		)
		return int(round(media_gk))
	
	match posicion_tactica:
		"CIERRE":
			var ovr_cierre: float = (
				defensa * 0.35 +
				fisico * 0.20 +
				pase * 0.20 +
				ritmo * 0.15 +
				regate * 0.05 +
				tiro * 0.05
			)
			return int(round(ovr_cierre))
		"ALA_IZQ", "ALA_DER":
			var ovr_ala: float = (
				ritmo * 0.28 +
				regate * 0.27 +
				pase * 0.20 +
				tiro * 0.15 +
				defensa * 0.05 +
				fisico * 0.05
			)
			return int(round(ovr_ala))
		"PIVOT":
			var ovr_pivot: float = (
				tiro * 0.35 +
				fisico * 0.25 +
				regate * 0.20 +
				pase * 0.10 +
				ritmo * 0.05 +
				defensa * 0.05
			)
			return int(round(ovr_pivot))
		_:
			var ovr_gen: float = (ritmo + tiro + pase + regate + defensa + fisico) / 6.0
			return int(round(ovr_gen))


## Retorna la velocidad máxima de sprint reglamentaria según el factor normalizado del sub-atributo de velocidad
func obtener_velocidad_sprint_max() -> float:
	return lerpf(5.2, 7.3, factor_stat(velocidad))


func establecer_sprint(activo: bool) -> void:
	var cambio: bool = (_sprint_tactil_mantenido != activo or sprint_activo != activo)
	_sprint_tactil_mantenido = activo
	sprint_activo = activo
	if not activo:
		_presion_sprint_defensivo = false
	if cambio:
		_actualizar_indicador_control_visual()


func establecer_sprint_y_presion(activo: bool, modo_defensa: bool = false) -> void:
	var cambio: bool = (_sprint_tactil_mantenido != activo or sprint_activo != activo)
	_sprint_tactil_mantenido = activo
	sprint_activo = activo
	_presion_sprint_defensivo = activo and modo_defensa
	if cambio:
		_actualizar_indicador_control_visual()


func establecer_direccion_virtual(dir: Vector2) -> void:
	direccion_virtual = dir


func _emitir_anuncio_hud(texto: String) -> void:
	var hud: HUDPartido = get_tree().get_first_node_in_group("hud_partido") as HUDPartido
	if hud and is_instance_valid(hud):
		hud.mostrar_anuncio(texto)


func _actualizar_colores_uniforme() -> void:
	aplicar_atlas_y_dorsal_compartido()


## Configura el sombreado suave (Smooth Shading) en mallas ArrayMesh y optimiza la proyección de sombras:
## - Desactiva emisión de sombras secundarias complejas en accesorios pequeños (escudo, manos, medias, botines, etiquetas).
## - Mantiene sombra direccional limpia únicamente en la silueta principal y proyecta sombra de contacto en el parquet.
func _configurar_geometria_y_sombras_midpoly() -> void:
	var mallas_silueta_principal: Array[MeshInstance3D] = [
		malla_cuerpo_glb, malla_camiseta_glb, malla_short_glb,
		torso_mesh, cabeza_mesh, pantalones_mesh,
		manga_izq_mesh, brazo_izq_mesh, manga_der_mesh, brazo_der_mesh,
		muslo_izq_mesh, pierna_izq_mesh, muslo_der_mesh, pierna_der_mesh
	]
	for m: MeshInstance3D in mallas_silueta_principal:
		if m != null:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var mallas_sin_sombra_secundaria: Array[MeshInstance3D] = [
		malla_pelo_glb, malla_pestanas_glb, malla_medias_glb, malla_botines_glb,
		escudo_pecho, cuello_mesh, pelo_mesh,
		mano_izq_mesh, mano_der_mesh,
		media_izq_mesh, media_der_mesh,
		botin_izq_mesh, botin_der_mesh,
		indicador_control, cuerpo_flecha_mesh, punta_flecha_mesh,
		sombra_contacto_piso
	]
	for m_sec: MeshInstance3D in mallas_sin_sombra_secundaria:
		if m_sec != null:
			m_sec.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if label_dorsal:
		label_dorsal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if label_nombre:
		label_nombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Si existe una malla unificada Mid-Poly importada (.glb / ArrayMesh), activar sombra limpia en ella
	# y recalcular normales suaves (Smooth Shading) + tangentes para el Normal Map.
	if malla_unificada_midpoly != null:
		malla_unificada_midpoly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if forzar_smooth_shading and malla_unificada_midpoly.mesh is ArrayMesh:
			_recalcular_smooth_normals_array_mesh(malla_unificada_midpoly.mesh as ArrayMesh)


## Fuerza Smooth Shading (grupo de suavizado continuo 0) y regenera tangentes MIKKT para Normal Map en un ArrayMesh
func _recalcular_smooth_shading_array_mesh(malla: ArrayMesh) -> void:
	_recalcular_smooth_normals_array_mesh(malla)


func _recalcular_smooth_normals_array_mesh(malla: ArrayMesh) -> void:
	if malla == null or malla.get_surface_count() == 0:
		return
	var nueva_malla: ArrayMesh = ArrayMesh.new()
	for idx_surf: int in range(malla.get_surface_count()):
		var st: SurfaceTool = SurfaceTool.new()
		st.create_from(malla, idx_surf)
		st.set_smooth_group(0)
		st.generate_normals()
		st.generate_tangents()
		st.commit(nueva_malla)
	if malla_unificada_midpoly:
		malla_unificada_midpoly.mesh = nueva_malla


## Obtiene o crea el único ShaderMaterial compartido por el lote del equipo (`LOCAL_CAMPO`, `LOCAL_PORTERO`,
## `VISITANTE_CAMPO`, `VISITANTE_PORTERO`). Garantiza que los jugadores del mismo equipo compartan la misma
## instancia de recurso Material para ejecutarse en un solo lote (Draw Call Batching) sin `.duplicate()`.
func _obtener_material_lote_equipo(clave_lote: String) -> ShaderMaterial:
	if _pool_materiales_atlas.has(clave_lote):
		var mat_existente: ShaderMaterial = _pool_materiales_atlas[clave_lote] as ShaderMaterial
		if mat_existente != null and is_instance_valid(mat_existente):
			return mat_existente

	var nuevo_mat: ShaderMaterial = ShaderMaterial.new()
	nuevo_mat.shader = SHADER_JUGADOR_MIDPOLY
	_pool_materiales_atlas[clave_lote] = nuevo_mat
	return nuevo_mat


## Aplica el Texture Atlas compartido por equipo (`jugador_midpoly.gdshader`) y diferencia el dorsal,
## variante de piel/cabello y zona UV de cada jugador mediante `set_instance_shader_parameter()`
## SIN duplicar el recurso Material (preservando el Draw Call Batching en móviles).
func aplicar_atlas_y_dorsal_compartido() -> void:
	if (
		malla_cuerpo_glb == null
		and malla_camiseta_glb == null
		and torso_mesh == null
		and malla_unificada_midpoly == null
	):
		return

	var es_loc: bool = (equipo == Equipo.LOCAL)
	var es_portero: bool = (posicion_tactica == "PORTERO")
	var info_eq: Dictionary = Futsal_3D.obtener_info_equipo(es_loc)

	# 1. Paleta base diferenciada por equipo: RFC (Rojo/Negro) vs ASF (Amarillo/Azul Marino)
	var col_camiseta: Color = Color(0.85, 0.15, 0.15) if es_loc else Color(0.95, 0.85, 0.10)
	var col_escudo: Color = Color(0.95, 0.80, 0.20) if es_loc else Color(0.12, 0.30, 0.65)
	var col_short: Color = Color(0.10, 0.12, 0.18) if es_loc else Color(0.08, 0.14, 0.28)
	var col_medias: Color = col_camiseta
	var col_botines: Color = Color(0.12, 0.14, 0.18)

	if not info_eq.is_empty():
		col_camiseta = Color.from_string(str(info_eq.get("color_primario", "")), col_camiseta)
		col_escudo = Color.from_string(str(info_eq.get("color_secundario", "")), col_escudo)
		col_short = Color.from_string(str(info_eq.get("color_short", "")), col_short)
		col_medias = col_camiseta

	# Arqueros con equipación alternativa contrastante
	if es_portero:
		var hex_gk: String = str(info_eq.get("color_arquero", ""))
		if es_loc:
			col_camiseta = Color.from_string(hex_gk, Color(0.10, 0.78, 0.28))
			col_short = Color(0.06, 0.20, 0.12)
		else:
			col_camiseta = Color.from_string(hex_gk, Color(0.96, 0.42, 0.08))
			col_short = Color(0.12, 0.14, 0.22)
		col_medias = col_camiseta

	# 2. Recuperar el ShaderMaterial único compartido por el lote del equipo (0 duplicaciones por jugador)
	var prefijo_eq: String = "LOCAL" if es_loc else "VISITANTE"
	var sufijo_rol: String = "PORTERO" if es_portero else "CAMPO"
	var clave_lote: String = "%s_%s" % [prefijo_eq, sufijo_rol]
	var mat_compartido: ShaderMaterial = _obtener_material_lote_equipo(clave_lote)

	mat_compartido.set_shader_parameter("color_camiseta", col_camiseta)
	mat_compartido.set_shader_parameter("color_secundario", col_escudo)
	mat_compartido.set_shader_parameter("color_short", col_short)
	mat_compartido.set_shader_parameter("color_medias", col_medias)
	mat_compartido.set_shader_parameter("color_botines", col_botines)

	var tex_albedo_efectiva: Texture2D = (
		textura_atlas_albedo
		if textura_atlas_albedo != null
		else _textura_glb_albedo_cache
	)
	if tex_albedo_efectiva != null:
		mat_compartido.set_shader_parameter("textura_atlas_albedo", tex_albedo_efectiva)
		mat_compartido.set_shader_parameter("mezcla_textura_atlas", 1.0)
	else:
		mat_compartido.set_shader_parameter("mezcla_textura_atlas", 0.0)

	var tex_normal_efectiva: Texture2D = (
		textura_atlas_normal
		if textura_atlas_normal != null
		else _textura_glb_normal_cache
	)
	if tex_normal_efectiva != null:
		mat_compartido.set_shader_parameter("textura_atlas_normal", tex_normal_efectiva)
	if textura_atlas_orm != null:
		mat_compartido.set_shader_parameter("textura_atlas_orm", textura_atlas_orm)

	# 3. Variante de piel/pelo y dorsal por instancia (vía Instance Uniforms sin clonar el Material)
	var var_aspecto: int = variante_aspecto_facial if variante_aspecto_facial >= 0 else (absi(dorsal) % 4)

	# A. Caso Malla Unificada Mid-Poly con UVs empaquetadas en los 4 cuadrantes del Atlas (id_zona_malla = 0)
	if malla_unificada_midpoly != null:
		malla_unificada_midpoly.material_override = mat_compartido
		malla_unificada_midpoly.set_instance_shader_parameter("id_zona_malla", 0)
		malla_unificada_midpoly.set_instance_shader_parameter("dorsal_jugador", dorsal)
		malla_unificada_midpoly.set_instance_shader_parameter("variante_aspecto", var_aspecto)

	# B. Caso Modelo Humanoide Importado (`Jugador_Futsal.glb`):
	#    Conectar el shader `jugador_midpoly.gdshader` compartido a todas las mallas `Ch38_*`
	#    (1:Piel/Rostro, 2:Pelo/Pestañas, 3:Camiseta, 5:Shorts, 6:Medias, 7:Botines)
	_asignar_zona_instancia_malla(malla_cuerpo_glb, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(malla_pelo_glb, mat_compartido, 2, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(malla_pestanas_glb, mat_compartido, 2, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(malla_camiseta_glb, mat_compartido, 3, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(malla_short_glb, mat_compartido, 5, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(malla_medias_glb, mat_compartido, 6, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(malla_botines_glb, mat_compartido, 7, dorsal, var_aspecto)

	# C. Fallback compatible para nodos modulares antiguos si estuvieran presentes
	_asignar_zona_instancia_malla(torso_mesh, mat_compartido, 3, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(manga_izq_mesh, mat_compartido, 3, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(manga_der_mesh, mat_compartido, 3, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(escudo_pecho, mat_compartido, 4, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(pantalones_mesh, mat_compartido, 5, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(muslo_izq_mesh, mat_compartido, 5, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(muslo_der_mesh, mat_compartido, 5, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(media_izq_mesh, mat_compartido, 6, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(media_der_mesh, mat_compartido, 6, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(botin_izq_mesh, mat_compartido, 7, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(botin_der_mesh, mat_compartido, 7, dorsal, var_aspecto)

	_asignar_zona_instancia_malla(cuello_mesh, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(cabeza_mesh, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(brazo_izq_mesh, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(brazo_der_mesh, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(pierna_izq_mesh, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(pierna_der_mesh, mat_compartido, 1, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(pelo_mesh, mat_compartido, 2, dorsal, var_aspecto)

	# En porteros, las manos utilizan la zona 4/7 (guantes) en lugar de piel
	var zona_manos: int = 4 if es_portero else 1
	_asignar_zona_instancia_malla(mano_izq_mesh, mat_compartido, zona_manos, dorsal, var_aspecto)
	_asignar_zona_instancia_malla(mano_der_mesh, mat_compartido, zona_manos, dorsal, var_aspecto)

	if label_dorsal:
		label_dorsal.text = str(dorsal)


func _asignar_zona_instancia_malla(
	malla: MeshInstance3D,
	mat_lote: ShaderMaterial,
	id_zona: int,
	num_dorsal: int,
	var_aspecto: int
) -> void:
	if malla == null:
		return
	malla.material_override = mat_lote
	malla.set_instance_shader_parameter("id_zona_malla", id_zona)
	malla.set_instance_shader_parameter("dorsal_jugador", num_dorsal)
	malla.set_instance_shader_parameter("variante_aspecto", var_aspecto)


# ==============================================================================
# HITBOXES Y DETECCIÓN ANATÓMICA DE ATAJADAS DEL ARQUERO (FIFA / EFOOTBALL)
# ==============================================================================

## Configura las zonas anatómicas de contacto del arquero (Manos, Antebrazos, Pecho, Piernas, Cabeza)
func _configurar_hitboxes_anatomicas_portero() -> void:
	if not (es_arquero or posicion_tactica == "PORTERO"):
		return
	
	if esqueleto_humanoide != null:
		# 1. Manos (SphereShape3D r=0.15 en _idx_left_hand y _idx_right_hand)
		if _idx_left_hand >= 0:
			var s_mano_i: SphereShape3D = SphereShape3D.new()
			s_mano_i.radius = 0.15
			area_manos = _crear_bone_hitbox(_idx_left_hand, "ManoIzq", "manos", s_mano_i)
		if _idx_right_hand >= 0:
			var s_mano_d: SphereShape3D = SphereShape3D.new()
			s_mano_d.radius = 0.15
			_crear_bone_hitbox(_idx_right_hand, "ManoDer", "manos", s_mano_d)

		# 2. Antebrazos (CapsuleShape3D r=0.11, h=0.34 en _idx_left_forearm y _idx_right_forearm)
		if _idx_left_forearm >= 0:
			var c_ant_i: CapsuleShape3D = CapsuleShape3D.new()
			c_ant_i.radius = 0.11
			c_ant_i.height = 0.34
			area_antebrazos = _crear_bone_hitbox(_idx_left_forearm, "AntebrazoIzq", "antebrazos", c_ant_i)
		if _idx_right_forearm >= 0:
			var c_ant_d: CapsuleShape3D = CapsuleShape3D.new()
			c_ant_d.radius = 0.11
			c_ant_d.height = 0.34
			_crear_bone_hitbox(_idx_right_forearm, "AntebrazoDer", "antebrazos", c_ant_d)

		# 3. Pecho y Cabeza (BoxShape3D 0.38 x 0.42 x 0.24 en _idx_spine1 y SphereShape3D r=0.15 en _idx_head)
		var idx_torso: int = _idx_spine1 if _idx_spine1 >= 0 else _idx_spine
		if idx_torso >= 0:
			var b_pecho: BoxShape3D = BoxShape3D.new()
			b_pecho.size = Vector3(0.38, 0.42, 0.24)
			area_pecho = _crear_bone_hitbox(idx_torso, "Pecho", "pecho", b_pecho)
		if _idx_head >= 0:
			var s_cabeza: SphereShape3D = SphereShape3D.new()
			s_cabeza.radius = 0.15
			area_cabeza = _crear_bone_hitbox(_idx_head, "Cabeza", "cabeza", s_cabeza)

		# 4. Piernas y Pies (CapsuleShape3D r=0.12, h=0.42 en legs y feet)
		if _idx_left_leg >= 0:
			var c_leg_i: CapsuleShape3D = CapsuleShape3D.new()
			c_leg_i.radius = 0.12
			c_leg_i.height = 0.42
			area_piernas = _crear_bone_hitbox(_idx_left_leg, "PiernaIzq", "piernas", c_leg_i)
		if _idx_right_leg >= 0:
			var c_leg_d: CapsuleShape3D = CapsuleShape3D.new()
			c_leg_d.radius = 0.12
			c_leg_d.height = 0.42
			_crear_bone_hitbox(_idx_right_leg, "PiernaDer", "piernas", c_leg_d)
		if _idx_left_foot >= 0:
			var c_foot_i: CapsuleShape3D = CapsuleShape3D.new()
			c_foot_i.radius = 0.12
			c_foot_i.height = 0.42
			_crear_bone_hitbox(_idx_left_foot, "PieIzq", "piernas", c_foot_i)
		if _idx_right_foot >= 0:
			var c_foot_d: CapsuleShape3D = CapsuleShape3D.new()
			c_foot_d.radius = 0.12
			c_foot_d.height = 0.42
			_crear_bone_hitbox(_idx_right_foot, "PieDer", "piernas", c_foot_d)
		return

	# Fallback cuando no existe rig esquelético humanoide
	# 1. AreaManos: Cubriendo las manos y muñecas
	area_manos = get_node_or_null("AreaManos") as Area3D
	if area_manos == null and visual != null:
		area_manos = visual.get_node_or_null("AreaManos") as Area3D
	if area_manos == null:
		area_manos = Area3D.new()
		area_manos.name = "AreaManos"
		var col_manos: CollisionShape3D = CollisionShape3D.new()
		col_manos.name = "ShapeManos"
		var box_manos: BoxShape3D = BoxShape3D.new()
		box_manos.size = Vector3(0.55, 0.32, 0.28)
		col_manos.shape = box_manos
		col_manos.position = Vector3(0.0, 1.20, -0.38)
		area_manos.add_child(col_manos)
		add_child(area_manos)
	_configurar_propiedades_hitbox(area_manos, "manos")
	
	# 2. AreaPecho: Cubriendo el torso superior
	area_pecho = get_node_or_null("AreaPecho") as Area3D
	if area_pecho == null and visual != null:
		area_pecho = visual.get_node_or_null("AreaPecho") as Area3D
	if area_pecho == null:
		area_pecho = Area3D.new()
		area_pecho.name = "AreaPecho"
		var col_pecho: CollisionShape3D = CollisionShape3D.new()
		col_pecho.name = "ShapePecho"
		var box_pecho: BoxShape3D = BoxShape3D.new()
		box_pecho.size = Vector3(0.44, 0.44, 0.28)
		col_pecho.shape = box_pecho
		col_pecho.position = Vector3(0.0, 1.25, -0.04)
		area_pecho.add_child(col_pecho)
		add_child(area_pecho)
	_configurar_propiedades_hitbox(area_pecho, "pecho")
	
	# 3. AreaPiernas: Cubriendo espinillas y botines
	area_piernas = get_node_or_null("AreaPiernas") as Area3D
	if area_piernas == null and visual != null:
		area_piernas = visual.get_node_or_null("AreaPiernas") as Area3D
	if area_piernas == null:
		area_piernas = Area3D.new()
		area_piernas.name = "AreaPiernas"
		var col_piernas: CollisionShape3D = CollisionShape3D.new()
		col_piernas.name = "ShapePiernas"
		var box_piernas: BoxShape3D = BoxShape3D.new()
		box_piernas.size = Vector3(0.50, 0.65, 0.30)
		col_piernas.shape = box_piernas
		col_piernas.position = Vector3(0.0, 0.40, -0.05)
		area_piernas.add_child(col_piernas)
		add_child(area_piernas)
	_configurar_propiedades_hitbox(area_piernas, "piernas")
	
	# 4. AreaCabeza: Cubriendo la cabeza
	area_cabeza = get_node_or_null("AreaCabeza") as Area3D
	if area_cabeza == null and visual != null:
		area_cabeza = visual.get_node_or_null("AreaCabeza") as Area3D
	if area_cabeza == null:
		area_cabeza = Area3D.new()
		area_cabeza.name = "AreaCabeza"
		var col_cabeza: CollisionShape3D = CollisionShape3D.new()
		col_cabeza.name = "ShapeCabeza"
		var sphere_cabeza: SphereShape3D = SphereShape3D.new()
		sphere_cabeza.radius = 0.16
		col_cabeza.shape = sphere_cabeza
		col_cabeza.position = Vector3(0.0, 1.68, 0.0)
		area_cabeza.add_child(col_cabeza)
		add_child(area_cabeza)
	_configurar_propiedades_hitbox(area_cabeza, "cabeza")


func _crear_bone_hitbox(bone_idx: int, nombre_sub: String, zona: String, shape: Shape3D, offset_pos: Vector3 = Vector3.ZERO) -> Area3D:
	if esqueleto_humanoide == null or bone_idx < 0 or bone_idx >= esqueleto_humanoide.get_bone_count():
		return null
	
	var bone_name: String = esqueleto_humanoide.get_bone_name(bone_idx)
	var attach_name: String = "BoneAttach_" + nombre_sub
	var attachment: BoneAttachment3D = esqueleto_humanoide.get_node_or_null(attach_name) as BoneAttachment3D
	if attachment == null:
		attachment = BoneAttachment3D.new()
		attachment.name = attach_name
		attachment.bone_name = bone_name
		esqueleto_humanoide.add_child(attachment)
	
	var area_name: String = "Area_" + nombre_sub
	var area: Area3D = attachment.get_node_or_null(area_name) as Area3D
	if area == null:
		area = Area3D.new()
		area.name = area_name
		var col: CollisionShape3D = CollisionShape3D.new()
		col.name = "Shape_" + nombre_sub
		col.shape = shape
		col.position = offset_pos
		area.add_child(col)
		attachment.add_child(area)
	
	_configurar_propiedades_hitbox(area, zona)
	return area


func _configurar_propiedades_hitbox(area: Area3D, zona: String) -> void:
	if area == null:
		return
	area.set_meta("zona_cuerpo", zona)
	area.set_meta("arquero", self)
	if not area.is_in_group("hitbox_arquero"):
		area.add_to_group("hitbox_arquero")
	var grupo_zona: String = "zona_" + zona
	if not area.is_in_group(grupo_zona):
		area.add_to_group(grupo_zona)
	
	area.collision_layer = 0
	area.collision_mask = 1 # Capa 1: Balon3D RigidBody3D
	area.monitoring = true
	area.monitorable = true
	
	var cb: Callable = Callable(self, "_on_hitbox_arquero_body_entered").bind(zona)
	if not area.body_entered.is_connected(cb):
		area.body_entered.connect(cb)


func _on_hitbox_arquero_body_entered(body: Node3D, zona: String) -> void:
	if not (body is Balon3D):
		return
	var balon_obj: Balon3D = body as Balon3D
	if balon_obj == null or not is_instance_valid(balon_obj):
		return
	
	var gestor: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor != null:
		if "estado" in gestor and int(gestor.estado) != 2 and not ("modo_entrenamiento" in gestor and gestor.modo_entrenamiento):
			return
		if ("esperando_pitazo_arbitro" in gestor and gestor.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor and gestor._en_cinematica_falta):
			return
	
	if balon_obj.esta_fuera_de_juego or balon_obj.sacador_autorizado != null or balon_obj.esta_siendo_conducido():
		return
	if tiene_posesion or tiene_balon_en_manos or _tiempo_paradon_reciente > 0.0:
		return
	
	var ya_en_pose: bool = (_t_anim_atajada > 0.0 or _en_achique_cruz_k)
	match zona:
		"piernas":
			_tipo_atajada_actual = EstadoJugador.ATAJADA_BAJA
			_t_anim_atajada = 0.50
			_lado_atajada = 1.0 if body.global_position.z >= global_position.z else -1.0
			if not ya_en_pose:
				var diff_lat: float = absf(body.global_position.z - global_position.z)
				if diff_lat > 0.55:
					pose_arquero_actual = PoseArquero.DESPLIEGUE_L
					_t_bloqueo_recuperacion_suelo = randf_range(0.45, 0.65)
				elif diff_lat > 0.22:
					pose_arquero_actual = PoseArquero.CAIDA_LATERAL
					_t_bloqueo_recuperacion_suelo = randf_range(0.50, 0.75)
				else:
					pose_arquero_actual = PoseArquero.DESPEJE_PIE
		"pecho", "cabeza":
			_tipo_atajada_actual = EstadoJugador.ATAJADA_MEDIA
			_t_anim_atajada = 0.46
			if not ya_en_pose:
				pose_arquero_actual = PoseArquero.BLOQUEO_PECHO
		"antebrazos":
			_t_anim_atajada = 0.40
			if not ya_en_pose:
				pose_arquero_actual = PoseArquero.ESTIRADA_ALTA if body.global_position.y > 1.1 else PoseArquero.GUARDIA_BAJA
		"manos":
			_t_anim_atajada = 0.35
			if not ya_en_pose:
				pose_arquero_actual = PoseArquero.ESTIRADA_ALTA if body.global_position.y > 1.1 else PoseArquero.GUARDIA_BAJA
	
	balon_obj.procesar_impacto_arquero(zona, self)


## Sincroniza la posición de las hitboxes anatómicas ante cambios dinámicos de pose del arquero
func _actualizar_hitboxes_portero() -> void:
	if not (es_arquero or posicion_tactica == "PORTERO"):
		return
	if esqueleto_humanoide != null:
		return
	if area_piernas == null or area_pecho == null:
		return
	
	if _estado == EstadoJugador.ACHIQUE_CRUZ_K or _en_achique_cruz_k:
		area_pecho.position = Vector3(0.0, 0.98, -0.12)
		area_piernas.position = Vector3(0.0, 0.28, _lado_atajada * 0.25)
		if area_manos:
			area_manos.position = Vector3(0.0, 0.95, -0.42)
	elif _estado == EstadoJugador.ATAJADA_BAJA or (_t_anim_atajada > 0.0 and _tipo_atajada_actual == EstadoJugador.ATAJADA_BAJA):
		area_piernas.position = Vector3(0.0, 0.30, _lado_atajada * 0.38)
		area_pecho.position = Vector3(0.0, 1.25, -0.04)
		if area_manos:
			area_manos.position = Vector3(0.0, 1.15, -0.32)
	else:
		area_pecho.position = Vector3(0.0, 1.25, -0.04)
		area_piernas.position = Vector3(0.0, 0.40, -0.05)
		if area_manos:
			area_manos.position = Vector3(0.0, 1.20, -0.38)
		if area_cabeza:
			area_cabeza.position = Vector3(0.0, 1.68, 0.0)


## Evalúa las colisiones continuas entre el vector de desplazamiento del balón
## (pos_previa -> pos_actual) y los segmentos esqueléticos del rig de arquero (Mixamo),
## garantizando CERO efecto túnel incluso ante remates a gran velocidad a quemarropa.
func _evaluar_colisiones_esqueleto_arquero(_delta: float) -> void:
	if not (es_arquero or posicion_tactica == "PORTERO"):
		return
	if esqueleto_humanoide == null:
		return
	if tiene_posesion or tiene_balon_en_manos or _tiempo_paradon_reciente > 0.0:
		return
	
	var balon: Balon3D = _obtener_balon_juego()
	if balon == null or not is_instance_valid(balon) or balon.esta_fuera_de_juego:
		return
	
	var gestor: Node = get_tree().get_first_node_in_group("gestor_partido")
	if gestor != null:
		if "estado" in gestor and int(gestor.estado) != 2 and not ("modo_entrenamiento" in gestor and gestor.modo_entrenamiento):
			return
		if ("esperando_pitazo_arbitro" in gestor and gestor.esperando_pitazo_arbitro) or ("_en_cinematica_falta" in gestor and gestor._en_cinematica_falta):
			return
	
	if balon.esta_fuera_de_juego or balon.sacador_autorizado != null or balon.esta_siendo_conducido():
		return
	if balon.esta_siendo_conducido() and balon.portador_actual == self:
		return
	
	var p_act: Vector3 = balon.global_position
	var p_ant: Vector3 = balon.pos_previa if balon.pos_previa.length_squared() > 0.01 else p_act
	
	# Filtro de distancia máxima (3.5m)
	if p_act.distance_squared_to(global_position) > 12.25 and p_ant.distance_squared_to(global_position) > 12.25:
		return
	
	var pos_hips: Vector3 = _obtener_pos_global_hueso(_idx_hips)
	var pos_spine1: Vector3 = _obtener_pos_global_hueso(_idx_spine1 if _idx_spine1 >= 0 else _idx_spine)
	var pos_head: Vector3 = _obtener_pos_global_hueso(_idx_head if _idx_head >= 0 else _idx_neck)
	
	var pos_l_upleg: Vector3 = _obtener_pos_global_hueso(_idx_left_upleg)
	var pos_l_leg: Vector3 = _obtener_pos_global_hueso(_idx_left_leg)
	var pos_l_foot: Vector3 = _obtener_pos_global_hueso(_idx_left_foot)
	
	var pos_r_upleg: Vector3 = _obtener_pos_global_hueso(_idx_right_upleg)
	var pos_r_leg: Vector3 = _obtener_pos_global_hueso(_idx_right_leg)
	var pos_r_foot: Vector3 = _obtener_pos_global_hueso(_idx_right_foot)
	
	var pos_l_arm: Vector3 = _obtener_pos_global_hueso(_idx_left_arm if _idx_left_arm >= 0 else _idx_left_shoulder)
	var pos_l_forearm: Vector3 = _obtener_pos_global_hueso(_idx_left_forearm)
	var pos_l_hand: Vector3 = _obtener_pos_global_hueso(_idx_left_hand)
	
	var pos_r_arm: Vector3 = _obtener_pos_global_hueso(_idx_right_arm if _idx_right_arm >= 0 else _idx_right_shoulder)
	var pos_r_forearm: Vector3 = _obtener_pos_global_hueso(_idx_right_forearm)
	var pos_r_hand: Vector3 = _obtener_pos_global_hueso(_idx_right_hand)
	
	var ventana_activa: bool = (_t_anim_atajada > 0.0 or _en_achique_cruz_k or _tiempo_dive_activo > 0.0)
	var f_alc: float = factor_stat(gk_alcance_achique)
	var bonus_penal: float = 0.07 if (en_duelo_penal_arquero and ventana_activa) else 0.0
	var radio_pierna: float = (lerpf(Portero.RADIO_PIERNA, 0.16, f_alc) if ventana_activa else Portero.RADIO_PIERNA) + bonus_penal
	var radio_torso: float = (lerpf(Portero.RADIO_TORSO, 0.25, f_alc) if ventana_activa else Portero.RADIO_TORSO) + bonus_penal
	var radio_brazo: float = (lerpf(Portero.RADIO_BRAZO, 0.16, f_alc) if ventana_activa else Portero.RADIO_BRAZO) + bonus_penal

	var segmentos: Array = [
		[pos_l_upleg, pos_l_leg, radio_pierna, "piernas"],
		[pos_l_leg, pos_l_foot, radio_pierna, "piernas"],
		[pos_r_upleg, pos_r_leg, radio_pierna, "piernas"],
		[pos_r_leg, pos_r_foot, radio_pierna, "piernas"],
		[pos_hips, pos_spine1, radio_torso, "pecho"],
		[pos_spine1, pos_head, radio_torso, "cabeza"],
		[pos_l_arm, pos_l_forearm, radio_brazo, "antebrazos"],
		[pos_l_forearm, pos_l_hand, radio_brazo, "manos"],
		[pos_r_arm, pos_r_forearm, radio_brazo, "antebrazos"],
		[pos_r_forearm, pos_r_hand, radio_brazo, "manos"]
	]
	
	const RADIO_BALON: float = 0.10
	var colision_detectada: bool = false
	var menor_dist: float = 999.0
	var mejor_punto_balon: Vector3 = Vector3.ZERO
	var mejor_punto_hueso: Vector3 = Vector3.ZERO
	var mejor_zona: String = ""
	
	for seg in segmentos:
		var s_inicio: Vector3 = seg[0]
		var s_fin: Vector3 = seg[1]
		var s_radio: float = seg[2]
		var s_zona: String = seg[3]
		
		var puntos: PackedVector3Array = Geometry3D.get_closest_points_between_segments(p_ant, p_act, s_inicio, s_fin)
		var pt_b: Vector3 = puntos[0]
		var pt_h: Vector3 = puntos[1]
		var dist: float = pt_b.distance_to(pt_h)
		var umbral: float = s_radio + RADIO_BALON
		
		if dist <= umbral and dist < menor_dist:
			menor_dist = dist
			mejor_punto_balon = pt_b
			mejor_punto_hueso = pt_h
			mejor_zona = s_zona
			colision_detectada = true
	
	if colision_detectada:
		_procesar_impacto_hueso_arquero(balon, mejor_zona, mejor_punto_balon, mejor_punto_hueso)


func _procesar_impacto_hueso_arquero(balon: Balon3D, zona: String, punto_balon: Vector3, punto_hueso: Vector3) -> void:
	if balon == null or _tiempo_paradon_reciente > 0.0:
		return
	
	_tiempo_paradon_reciente = lerpf(0.55, 0.18, factor_stat(gk_reflejos))
	_doble_atajada_activa = true
	_lado_pose_arquero = 1.0 if (punto_balon.z >= global_position.z) else -1.0
	_lado_atajada = _lado_pose_arquero
	
	# Normal de contacto desde el hueso hacia el centro del balón
	var normal_contacto: Vector3 = (punto_balon - punto_hueso).normalized()
	if normal_contacto.length_squared() < 0.01:
		normal_contacto = (punto_balon - global_position).normalized()
	
	# Reposicionar el balón en la superficie para impedir atravesar el cuerpo o rebasar la línea de gol
	balon.global_position = punto_hueso + normal_contacto * 0.22
	balon.pos_previa = balon.global_position
	
	var ya_en_pose: bool = (_t_anim_atajada > 0.0 or _en_achique_cruz_k)
	match zona:
		"manos":
			var vel_tiro: float = balon.linear_velocity.length()
			var puede_embolsar: bool = (vel_tiro < 12.0 or randf() < factor_stat(gk_bloqueo_control) * 0.80)
			if puede_embolsar and Portero.puede_usar_manos(self, balon):
				atrapar_con_manos(balon)
				pose_arquero_actual = PoseArquero.MANOS_SEGURAS
				_t_anim_atajada = 0.55
				var nombre_arq: String = nombre_jugador if nombre_jugador != "" else ("#%d" % dorsal)
				balon.atajada_realizada.emit("atrapada", nombre_arq)
			else:
				if not ya_en_pose:
					pose_arquero_actual = PoseArquero.ESTIRADA_ALTA if punto_balon.y > 1.1 else PoseArquero.GUARDIA_BAJA
				_t_anim_atajada = 0.45
				balon.procesar_impacto_arquero("manos", self)
		"antebrazos":
			if not ya_en_pose:
				pose_arquero_actual = PoseArquero.ESTIRADA_ALTA if punto_balon.y > 1.1 else PoseArquero.GUARDIA_BAJA
			_t_anim_atajada = 0.40
			balon.procesar_impacto_arquero("antebrazos", self)
		"pecho", "cabeza":
			if not ya_en_pose:
				pose_arquero_actual = PoseArquero.BLOQUEO_PECHO
			_t_anim_atajada = 0.48
			balon.procesar_impacto_arquero("pecho", self)
		"piernas":
			if not ya_en_pose:
				var diff_lat: float = absf(punto_balon.z - global_position.z)
				if diff_lat > 0.55:
					pose_arquero_actual = PoseArquero.DESPLIEGUE_L
					_t_bloqueo_recuperacion_suelo = randf_range(0.45, 0.65)
				elif diff_lat > 0.22:
					pose_arquero_actual = PoseArquero.CAIDA_LATERAL
					_t_bloqueo_recuperacion_suelo = randf_range(0.50, 0.75)
				else:
					pose_arquero_actual = PoseArquero.DESPEJE_PIE
			_t_anim_atajada = 0.50
			balon.procesar_impacto_arquero("piernas", self)


func _obtener_pos_global_hueso(idx: int) -> Vector3:
	if esqueleto_humanoide == null or idx < 0:
		return global_position
	return (esqueleto_humanoide.global_transform * esqueleto_humanoide.get_bone_global_pose(idx)).origin


## Configura el sistema de colisiones segmentado de la barrera defensiva:
## a) Grupo "Torso_Legs_Head": cabeza, tronco, muslos y piernas (bloqueo reglamentario).
## b) Grupo "Arms_Hands": antebrazos, brazos y manos sobresalientes en T-Pose (infracción de mano).
func _configurar_hitboxes_barrera() -> void:
	if area_torso_piernas_cabeza != null and area_brazos_manos != null:
		return

	# 1. AreaTorsoLegsHead (Bloqueo legal: cabeza, tronco, muslos y piernas)
	area_torso_piernas_cabeza = get_node_or_null("AreaTorsoLegsHead") as Area3D
	if area_torso_piernas_cabeza == null and visual != null:
		area_torso_piernas_cabeza = visual.get_node_or_null("AreaTorsoLegsHead") as Area3D
	if area_torso_piernas_cabeza == null:
		area_torso_piernas_cabeza = Area3D.new()
		area_torso_piernas_cabeza.name = "AreaTorsoLegsHead"
		var col_torso: CollisionShape3D = CollisionShape3D.new()
		col_torso.name = "ShapeTorsoLegsHead"
		var capsule_torso: CapsuleShape3D = CapsuleShape3D.new()
		capsule_torso.radius = 0.28
		capsule_torso.height = 1.82
		col_torso.shape = capsule_torso
		col_torso.position = Vector3(0.0, 0.91, 0.0)
		area_torso_piernas_cabeza.add_child(col_torso)
		add_child(area_torso_piernas_cabeza)

	area_torso_piernas_cabeza.set_meta("zona_cuerpo", "Torso_Legs_Head")
	area_torso_piernas_cabeza.set_meta("defensor", self)
	if not area_torso_piernas_cabeza.is_in_group("Torso_Legs_Head"):
		area_torso_piernas_cabeza.add_to_group("Torso_Legs_Head")
	if not area_torso_piernas_cabeza.is_in_group("hitbox_defensor"):
		area_torso_piernas_cabeza.add_to_group("hitbox_defensor")
	if not area_torso_piernas_cabeza.is_in_group("barrera_bloqueo"):
		area_torso_piernas_cabeza.add_to_group("barrera_bloqueo")

	area_torso_piernas_cabeza.collision_layer = 2
	area_torso_piernas_cabeza.collision_mask = 1
	area_torso_piernas_cabeza.monitoring = en_pose_barrera
	area_torso_piernas_cabeza.monitorable = en_pose_barrera

	var cb_torso: Callable = Callable(self, "_on_hitbox_barrera_body_entered").bind("Torso_Legs_Head")
	if not area_torso_piernas_cabeza.body_entered.is_connected(cb_torso):
		area_torso_piernas_cabeza.body_entered.connect(cb_torso)

	# 2. AreaArmsHands (Infracción de mano en T-Pose: brazos, antebrazos y manos sobresalientes)
	area_brazos_manos = get_node_or_null("AreaArmsHands") as Area3D
	if area_brazos_manos == null and visual != null:
		area_brazos_manos = visual.get_node_or_null("AreaArmsHands") as Area3D
	if area_brazos_manos == null:
		area_brazos_manos = Area3D.new()
		area_brazos_manos.name = "AreaArmsHands"

		# Brazo / mano izquierda sobresaliente
		var col_brazo_izq: CollisionShape3D = CollisionShape3D.new()
		col_brazo_izq.name = "ShapeBrazoIzq"
		var box_izq: BoxShape3D = BoxShape3D.new()
		box_izq.size = Vector3(0.56, 0.24, 0.26)
		col_brazo_izq.shape = box_izq
		col_brazo_izq.position = Vector3(-0.56, 1.35, 0.0)
		area_brazos_manos.add_child(col_brazo_izq)

		# Brazo / mano derecha sobresaliente
		var col_brazo_der: CollisionShape3D = CollisionShape3D.new()
		col_brazo_der.name = "ShapeBrazoDer"
		var box_der: BoxShape3D = BoxShape3D.new()
		box_der.size = Vector3(0.56, 0.24, 0.26)
		col_brazo_der.shape = box_der
		col_brazo_der.position = Vector3(0.56, 1.35, 0.0)
		area_brazos_manos.add_child(col_brazo_der)

		add_child(area_brazos_manos)

	area_brazos_manos.set_meta("zona_cuerpo", "Arms_Hands")
	area_brazos_manos.set_meta("defensor", self)
	if not area_brazos_manos.is_in_group("Arms_Hands"):
		area_brazos_manos.add_to_group("Arms_Hands")
	if not area_brazos_manos.is_in_group("hitbox_defensor"):
		area_brazos_manos.add_to_group("hitbox_defensor")
	if not area_brazos_manos.is_in_group("barrera_mano"):
		area_brazos_manos.add_to_group("barrera_mano")

	establecer_sancion_manos_barrera(sancionar_manos_barrera)

	var cb_brazos: Callable = Callable(self, "_on_hitbox_barrera_body_entered").bind("Arms_Hands")
	if not area_brazos_manos.body_entered.is_connected(cb_brazos):
		area_brazos_manos.body_entered.connect(cb_brazos)


## Inhabilita o habilita la capa de colisión de los brazos/manos.
## Al desactivarse, el tiro solo responde a la silueta del torso y piernas cerradas
## (emulando la postura real de barrera con manos pegadas a la espalda).
func establecer_sancion_manos_barrera(habilitar: bool) -> void:
	if area_brazos_manos == null:
		return
	if habilitar and en_pose_barrera:
		area_brazos_manos.collision_layer = 2
		area_brazos_manos.collision_mask = 1
		area_brazos_manos.monitoring = true
		area_brazos_manos.monitorable = true
	else:
		area_brazos_manos.collision_layer = 0
		area_brazos_manos.collision_mask = 0
		area_brazos_manos.monitoring = false
		area_brazos_manos.monitorable = false


func _on_hitbox_barrera_body_entered(body: Node3D, zona: String) -> void:
	if body is Balon3D:
		var balon_obj: Balon3D = body as Balon3D
		if balon_obj and not balon_obj.esta_fuera_de_juego:
			balon_obj.procesar_impacto_barrera(zona, self, balon_obj.global_position)


