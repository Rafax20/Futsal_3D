# Especificación Técnica: Cumplimiento FIFA Ley 8 (Saque de Centro y Línea Media)

**Proyecto:** Futsal 3D  
**Motor objetivo:** Godot 4.3 (Compatibility / GLES3)  
**Lenguaje:** GDScript 2.0 con tipado estático estricto  
**Archivos afectados:** `GestorPartido.gd`, `Jugador3D.gd`

---

## 1. Objetivo

Asegurar que durante el estado `SAQUE_CENTRO`:
1. Ningún jugador de campo (compañero o rival), salvo el ejecutor autorizado (`_sacador_actual`), cruce la línea central de la pista (`X = 0.0`).
2. El equipo local permanezca estrictamente en su mitad ($X \le -0.25\text{ m}$).
3. El equipo visitante permanezca estrictamente en su mitad ($X \ge 0.25\text{ m}$).
4. Los compañeros del sacador mantengan anclas de apoyo dentro de su propio campo sin desmarcarse al campo rival hasta que se ejecute el pase inicial (`balon_liberado`).

---

## 2. Modificaciones en `GestorPartido.gd`

### 2.1. Sustituir `_aplicar_regla_circulo_central()`
Renombrar conceptualmente o ampliar la función para que verifique simultáneamente el círculo central y la mitad de la cancha para **ambos equipos**:

```gdscript
## Aplica las restricciones reglamentarias de FIFA Ley 8 en Saque de Centro:
## 1. Rivales fuera del círculo central (radio >= 3.0 m).
## 2. Todos los jugadores (excepto el sacador) detrás de la línea media en su propio campo.
func _aplicar_regla_circulo_central() -> void:
	var todos: Array[Node] = get_tree().get_nodes_in_group("jugadores_futsal")
	var radio_min_rival: float = radio_circulo_central + 0.35
	var pos_centro: Vector3 = Vector3(0.0, 0.0, 0.0)

	for nodo: Node in todos:
		var j: Jugador3D = nodo as Jugador3D
		if j == null or not is_instance_valid(j) or j == _sacador_actual or j.esta_expulsado:
			continue

		var es_local: bool = (int(j.equipo) == 0)

		# Restricción 1: Mitad de cancha estricta (Línea media X = 0.0)
		if es_local:
			if j.global_position.x > -0.25:
				j.global_position.x = -0.25
				if j.velocity.x > 0.0:
					j.velocity.x = 0.0
		else:
			if j.global_position.x < 0.25:
				j.global_position.x = 0.25
				if j.velocity.x < 0.0:
					j.velocity.x = 0.0

		# Restricción 2: Rivales fuera del círculo central (3.0 m)
		var es_rival_sacador: bool = (int(j.equipo) != _equipo_sacador)
		if es_rival_sacador and j.posicion_tactica != "PORTERO":
			var pos_plana: Vector3 = Vector3(j.global_position.x, 0.0, j.global_position.z)
			var d_centro: float = pos_plana.length()
			if d_centro < radio_min_rival:
				var signo_defensa: float = 1.0 if int(j.equipo) == 1 else -1.0
				var dir_empuje: Vector3 = pos_plana.normalized() if d_centro > 0.05 else Vector3(signo_defensa, 0.0, 0.0)
				# Asegurar que el empuje no lo mande a campo rival
				if es_local and dir_empuje.x > -0.1:
					dir_empuje.x = -0.3
				elif not es_local and dir_empuje.x < 0.1:
					dir_empuje.x = 0.3
				dir_empuje = dir_empuje.normalized()

				var nueva_pos: Vector3 = dir_empuje * radio_min_rival
				j.global_position = Vector3(nueva_pos.x, 0.0, nueva_pos.z)
				j.velocity = Vector3.ZERO