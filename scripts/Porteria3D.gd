class_name Porteria3D
extends Node3D

## Controlador de la portería 3D de fútsal.
## Gestiona la estructura física del marco (postes y travesaño cilíndricos con alto rebote),
## la red amortiguadora (alta fricción, bajo rebote) y el detector reglamentario de gol.

signal gol_detectado(balon: Balon3D)

const ANCHO_INTERIOR_ARCO: float = 3.00
const SEMIANCHO_INTERIOR_ARCO: float = 1.50
const ALTO_INTERIOR_ARCO: float = 2.00
const GROSOR_POSTE: float = 0.08
const Z_CENTRO_POSTE: float = 1.54
const Y_CENTRO_TRAVESANO: float = 2.04
const TOLERANCIA_Z_GOL: float = 1.52
const TOLERANCIA_Y_GOL: float = 2.02

@export var es_porteria_derecha: bool = true

static func esta_dentro_marco_gol(pos_y: float, pos_z: float) -> bool:
	return absf(pos_z) <= TOLERANCIA_Z_GOL and pos_y <= TOLERANCIA_Y_GOL and pos_y >= -0.05

@onready var marco_postes: StaticBody3D = $MarcoPostes as StaticBody3D
@onready var red_colision: StaticBody3D = $RedColision as StaticBody3D
@onready var goal_trigger: Area3D = $GoalTrigger as Area3D
@onready var red_fondo_mesh: MeshInstance3D = get_node_or_null("Visual/RedFondo") as MeshInstance3D
@onready var red_techo_mesh: MeshInstance3D = get_node_or_null("Visual/RedTecho") as MeshInstance3D
@onready var red_lat_izq_mesh: MeshInstance3D = get_node_or_null("Visual/RedLatIzq") as MeshInstance3D
@onready var red_lat_der_mesh: MeshInstance3D = get_node_or_null("Visual/RedLatDer") as MeshInstance3D

var _materiales_red: Array[ShaderMaterial] = []
var _animando_red: bool = false
var _tiempo_onda_red: float = 99.0
var _t_cooldown_impacto_red: float = 0.0


func _ready() -> void:
	add_to_group("porteria")
	if marco_postes:
		marco_postes.add_to_group("postes_arco")
	if red_colision:
		red_colision.add_to_group("red_porteria")
	if goal_trigger:
		goal_trigger.add_to_group("detector_gol")
		if not goal_trigger.body_entered.is_connected(_on_goal_trigger_body_entered):
			goal_trigger.body_entered.connect(_on_goal_trigger_body_entered)
	_inicializar_materiales_red_instancia()


func _inicializar_materiales_red_instancia() -> void:
	_materiales_red.clear()
	var mat_lat_inst: ShaderMaterial = null
	for m_node: MeshInstance3D in [red_fondo_mesh, red_techo_mesh, red_lat_izq_mesh, red_lat_der_mesh]:
		if m_node == null or m_node.mesh == null or m_node.mesh.get_surface_count() == 0:
			continue
		var es_lateral: bool = (m_node == red_lat_izq_mesh or m_node == red_lat_der_mesh)
		if es_lateral and mat_lat_inst != null:
			m_node.material_override = mat_lat_inst
			continue
		var base_mat: Material = m_node.mesh.surface_get_material(0)
		var sh_mat: ShaderMaterial = base_mat as ShaderMaterial
		if sh_mat != null:
			var dup: ShaderMaterial = sh_mat.duplicate(false) as ShaderMaterial
			if dup != null:
				dup.set_shader_parameter("impacto_intensidad", 0.0)
				dup.set_shader_parameter("impacto_tiempo", 99.0)
				dup.set_shader_parameter("porteria_world", global_transform)
				dup.set_shader_parameter("inv_porteria_world", global_transform.affine_inverse())
				m_node.material_override = dup
				_materiales_red.append(dup)
				if es_lateral:
					mat_lat_inst = dup


func _process(delta: float) -> void:
	if _t_cooldown_impacto_red > 0.0:
		_t_cooldown_impacto_red = maxf(0.0, _t_cooldown_impacto_red - delta)
	if not _animando_red:
		return
	_tiempo_onda_red += delta
	for mat: ShaderMaterial in _materiales_red:
		if mat != null:
			mat.set_shader_parameter("impacto_tiempo", _tiempo_onda_red)
	if _tiempo_onda_red >= 1.25:
		_animando_red = false
		for mat: ShaderMaterial in _materiales_red:
			if mat != null:
				mat.set_shader_parameter("impacto_intensidad", 0.0)
				mat.set_shader_parameter("impacto_tiempo", 99.0)


## Activa la deformación localizada en cono y onda amortiguada de la red al impactar el balón
func registrar_impacto_red(pos_mundo: Vector3, vel_mundo: Vector3) -> void:
	if _t_cooldown_impacto_red > 0.0 or _materiales_red.is_empty():
		return
	_t_cooldown_impacto_red = 0.22
	var xf: Transform3D = global_transform
	var inv_xf: Transform3D = xf.affine_inverse()
	var pos_local: Vector3 = to_local(pos_mundo)
	pos_local.x = clampf(pos_local.x, 0.20, 1.05)
	pos_local.y = clampf(pos_local.y, 0.16, 2.02)
	pos_local.z = clampf(pos_local.z, -1.52, 1.52)

	var dir_local: Vector3 = xf.basis.inverse() * vel_mundo
	if dir_local.length_squared() < 0.04:
		dir_local = Vector3(1.0, 0.05, 0.0)
	else:
		dir_local = dir_local.normalized()
	dir_local.x = maxf(dir_local.x, 0.72)
	dir_local = dir_local.normalized()

	var intensidad: float = clampf(vel_mundo.length() / 20.0, 0.28, 1.35)
	_tiempo_onda_red = 0.0
	_animando_red = true
	for mat: ShaderMaterial in _materiales_red:
		if mat != null:
			mat.set_shader_parameter("porteria_world", xf)
			mat.set_shader_parameter("inv_porteria_world", inv_xf)
			mat.set_shader_parameter("impacto_pos_local", pos_local)
			mat.set_shader_parameter("impacto_dir_local", dir_local)
			mat.set_shader_parameter("impacto_intensidad", intensidad)
			mat.set_shader_parameter("impacto_tiempo", 0.0)


func _on_goal_trigger_body_entered(body: Node3D) -> void:
	var balon: Balon3D = body as Balon3D
	if balon == null and body != null and body.is_in_group("balon"):
		balon = body as Balon3D
	
	if balon != null:
		if balon.has_method("es_gol_valido_posicional") and not balon.es_gol_valido_posicional(es_porteria_derecha):
			return
		gol_detectado.emit(balon)
