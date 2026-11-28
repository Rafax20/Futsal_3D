# Especificación técnica: física del balón, pase al hueco y barrera defensiva

**Proyecto:** Futsal 3D  
**Motor objetivo:** Godot 4.3  
**Lenguaje:** GDScript 2.0, tipado estático  
**Agente ejecutor:** Antigravity  
**Archivos afectados:** `Balon3D.gd`, `Jugador3D.gd`, `EntrenamientoTiroLibre.gd`

---

## 0. Objetivo y reglas de implementación

Corregir tres comportamientos sin introducir un sistema paralelo ni romper la recepción normal de pases al pie:

1. El balón debe conservar velocidad de rodadura en parqué de futsal.
2. El receptor de un pase al hueco debe atacar `p_destino` mediante sprint, sin que la asistencia de recepción lo redirija hacia el balón.
3. La barrera debe conservar su comportamiento de bloqueo durante una ventana suficiente y liberarse cuando el balón haya superado la zona, evitando que todos los jugadores defensores y locales converjan simultáneamente sobre el balón.

### Reglas para Antigravity

- Trabajar sobre los archivos existentes; no reemplazar scripts completos por versiones simplificadas.
- Mantener nombres públicos, señales, enums y contratos ya utilizados por otras escenas.
- Mantener tipado explícito en variables locales y parámetros/retornos de las funciones modificadas.
- No modificar la física de los pases elevados, tiros con Magnus, atajadas ni reglas de doble toque.
- No eliminar la recepción asistida de los pases al pie.
- No añadir `await`, temporizadores nuevos ni nodos auxiliares.
- Tras aplicar los cambios, ejecutar el análisis/compilación de scripts de Godot 4.3 y corregir cualquier warning de tipado que se convierta en error.

---

## 1. `Balon3D.gd`: rodadura rápida y deslizamiento en parqué

### 1.1. Valores de las variables exportadas

En el grupo `Física de Futsal 3D`, cambiar los valores por defecto:

| Variable | Valor actual | Nuevo valor | Motivo |
|---|---:|---:|---|
| `friccion_suelo` | `0.45` | `0.08` | Reduce la fricción del material en contactos con la pista y otros cuerpos. |
| `amortiguacion_lineal` | `0.12` | `0.035` | Reduce la pérdida exponencial de velocidad aplicada por el motor. |
| `desaceleracion_rodadura` | `0.85` | `0.18` | Reduce la desaceleración adicional aplicada por script sobre XZ. |
| `amortiguacion_giro` | `1.3` | `0.8` | Evita matar demasiado pronto el giro visual del balón. |

Sustituir las declaraciones correspondientes por:

```gdscript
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
```

**No cambiar** `rebote_amortiguado`, `masa_balon`, `radio_balon`, `velocidad_maxima` ni `umbral_detencion` como parte de esta corrección.

> Nota: `PhysicsMaterial.friction` es fricción de contacto, no una segunda implementación de `linear_damp`. El valor `0.08` se elige para el comportamiento de deslizamiento solicitado. Si el proyecto necesita contactos con paredes más adherentes que los contactos con suelo, eso requerirá materiales por superficie; no debe compensarse volviendo a subir globalmente `friccion_suelo`.

### 1.2. Sustituir `calcular_impulso_rodado()`

La fórmula anterior estimaba la velocidad inicial sumando términos lineales. Sustituirla por una inversión iterativa del modelo de desaceleración:

\[
\frac{dv}{dt} = -d\,v-a
\]

Donde:
- `d` es `amortiguacion_lineal` (s⁻¹).
- `a` es `desaceleracion_rodadura` (m/s²).
- `vel_llegada` es la velocidad deseada al alcanzar el punto objetivo.
- El resultado es el módulo del impulso, en N·s, que debe multiplicarse por la dirección de lanzamiento.

```gdscript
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
```

**Criterio importante:** la fórmula devuelve un módulo de impulso. La llamada existente en `Jugador3D.gd` debe seguir multiplicándolo por `dir_hueco`. No multiplicar por la masa una segunda vez en el punto de llamada.

### 1.3. Sustituir `_controlar_rodadura_y_velocidad()`

La función conserva la lógica de limpieza de `receptor_destino`, el seguimiento temporal del pase al hueco, la amortiguación de micro-botes y los límites de velocidad. La desaceleración horizontal utiliza el nuevo valor `0.18`.

```gdscript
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
			var nueva_rapidez_xz: float = move_toward(
				rapidez_xz,
				0.0,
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
```

### 1.4. Coherencia de amortiguación al liberar el balón

En el archivo actual, `liberar_al_hueco()` y `liberar_pase_raso()` asignan `linear_damp = 0.08` y `angular_damp = 0.8`. Mantener esos valores de liberación por ahora: son explícitos y compatibles con el objetivo de rodadura rápida.

No cambiar el orden de `liberar()` y las asignaciones posteriores sin comprobar primero cómo `liberar()` restablece el estado físico. La propiedad `amortiguacion_lineal` queda como valor general; los métodos de liberación conservan su ajuste específico de pase.

---

## 2. `Jugador3D.gd`: prioridad de carrera en el pase al hueco

### 2.1. Causa confirmada

En `ejecutar_pase_hueco()` se asigna `receptor_destino = companero`. En `_physics_process()`, la condición `es_mi_recepcion` se evalúa antes que `_corriendo_al_espacio`. Por tanto, el receptor entra en `_procesar_recepcion_asistida()` y esa rutina puede reemplazar la dirección de carrera por una dirección hacia el balón.

La solución tiene dos partes complementarias:

1. Un pase al hueco no debe registrar al receptor como objetivo de recepción asistida al pie (`receptor_destino`).
2. `_physics_process()` debe dar prioridad a `_corriendo_al_espacio` frente a `es_mi_recepcion`.

La recepción asistida permanece activa para los pases que sí tengan `receptor_destino`.

### 2.2. Modificación de `ejecutar_pase_hueco()`

Dentro de la función existente, sustituir:

```gdscript
if companero != null and companero.posicion_tactica != "PORTERO":
	_balon_referencia.receptor_destino = companero
```

por:

```gdscript
if companero != null and companero.posicion_tactica != "PORTERO":
	# Un pase al hueco se resuelve mediante carrera a p_destino,
	# no mediante el bloqueo de recepción asistida hacia el balón.
	_balon_referencia.receptor_destino = null
```

Conservar el resto del cálculo de `p_destino`, el impulso, la liberación y el registro del pasador.

Al final del bloque exitoso, sustituir:

```gdscript
companero.asignar_objetivo_carrera_hueco(p_destino, t_trayectoria + 0.70)
```

por:

```gdscript
companero.correr_al_espacio(p_destino, t_trayectoria + 0.70)
```

Esto llama al sistema que ya existe y activa `_corriendo_al_espacio`, `sprint_activo` y `_objetivo_carrera_espacio`. No llamar además a `asignar_objetivo_carrera_hueco()` en este mismo flujo: esa función solo actualiza `_objetivo_carrera_hueco` y `_t_carrera_hueco`, no activa el controlador de sprint.

El bloque final debe quedar así:

```gdscript
	# Activar "Pasa y Corre" en el pasador y ordenar al receptor atacar el punto filtrado.
	if era_controlado_local:
		iniciar_pasa_y_corre(dir_intencion_joystick)

	companero.correr_al_espacio(p_destino, t_trayectoria + 0.70)

	if equipo == Equipo.LOCAL and es_controlado:
		_transferir_control_a(companero)
```

### 2.3. Prioridad de ejecución en `_physics_process()`

En el `match _estado`, dentro de la rama general (`_:`), localizar el bloque que actualmente empieza con:

```gdscript
var b_actual: Balon3D = _obtener_balon_juego()
```

Sustituir únicamente la selección de comportamiento por este bloque. Mantener la llamada posterior a `_aplicar_movimiento(delta)`:

```gdscript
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
```

No sustituir el `_physics_process()` completo: contiene temporizadores, estados, gravedad, colisiones, captura y animación que no forman parte de este arreglo.

### 2.4. No modificar `correr_al_espacio()` ni `_procesar_carrera_al_espacio()`

Ambas funciones ya están implementadas y tienen tipado compatible. `correr_al_espacio(punto_suelo: Vector3, duracion: float = 2.5) -> void` establece el objetivo y activa el sprint; `_procesar_carrera_al_espacio(delta: float) -> void` ejecuta el movimiento y contempla la captura anticipada del balón.

No llamar a `iniciar_recepcion_pase_entrante(..., true, p_destino)` en este arreglo: esa función comienza llamando a `detener_carrera_espacio()`, lo que cancelaría la carrera recién activada.

---

## 3. `EntrenamientoTiroLibre.gd`: estabilizar la ventana de barrera

### 3.1. Ajuste de duración

Cambiar:

```gdscript
const VENTANA_BARRERA_VIVA: float = 0.60
```

por:

```gdscript
const VENTANA_BARRERA_VIVA: float = 1.25
```

La ventana de 0.60 s era demasiado corta para el comportamiento previo del balón y liberaba la formación antes de que el balón alcanzara/superara la barrera. Con la mejora de rodadura, 1.25 s proporciona margen para la interacción sin mantener la formación indefinidamente.

### 3.2. Sustituir `_actualizar_ventana_barrera()`

Mantener dos condiciones de liberación:
- El tiempo de protección expira.
- El balón ha recorrido una distancia superior a la distancia de barrera más un margen.

Usar el desplazamiento horizontal XZ, sin que la altura de un tiro elevado infle artificialmente la distancia recorrida.

```gdscript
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
```

No cambiar el bloque de `_iniciar_live_play()` que detecta defensores en pose de barrera y asigna `_t_ventana_barrera = VENTANA_BARRERA_VIVA`. Debe seguir comprobando `en_pose_barrera` y llamar a `_liberar_barrera_a_ia()` inmediatamente si no hay defensores en esa pose.

No modificar `_liberar_barrera_a_ia()`: ya desancla, retira la pose de barrera, descongela y reactiva la física de cada defensor válido.

---

## 4. Orden de aplicación recomendado

Antigravity debe aplicar los cambios en este orden:

1. **Balón:** cambiar valores exportados y sustituir `calcular_impulso_rodado()`.
2. **Balón:** sustituir `_controlar_rodadura_y_velocidad()`.
3. **Jugador:** quitar la asignación del receptor asistido para el pase al hueco y activar `correr_al_espacio(p_destino, ...)`.
4. **Jugador:** reordenar las prioridades del bloque de comportamiento de `_physics_process()`.
5. **Entrenamiento:** aumentar `VENTANA_BARRERA_VIVA` a `1.25`.
6. **Entrenamiento:** sustituir `_actualizar_ventana_barrera()`.
7. Guardar los tres scripts y ejecutar la comprobación de errores de Godot 4.3.

---

## 5. Pruebas de aceptación

### A. Rodadura del balón

- Ejecutar un pase raso y un pase al hueco en una pista plana.
- Comprobar que el balón no se detiene a los pocos metros.
- Comprobar que conserva una velocidad visible durante el recorrido y que sigue deteniéndose al caer por debajo de `umbral_detencion`.
- Comprobar que el límite `velocidad_maxima` sigue funcionando.
- Comprobar que el balón no adquiere velocidad vertical artificial en los pases rasos.

### B. Pase al hueco

- Ejecutar un pase al hueco con un compañero seleccionado.
- Confirmar que el receptor se desplaza hacia `p_destino`, no hacia la posición instantánea del balón.
- Confirmar que `sprint_activo` permanece activo mientras `_corriendo_al_espacio` sea verdadero y el objetivo esté fuera del umbral de llegada.
- Confirmar que el receptor no gira para perseguir el balón de espaldas al arco rival.
- Confirmar que los pases al pie siguen entrando en `_procesar_recepcion_asistida()` y conservan su control orientado.

### C. Barrera y defensa

- Ejecutar un tiro libre con los tres defensores en pose de barrera.
- Confirmar que permanecen en pose durante la ventana inicial y que pueden bloquear el balón.
- Confirmar que la barrera se libera al expirar 1.25 s o al superar el balón la distancia de liberación.
- Confirmar que, después de liberar la barrera, los defensores vuelven a su IA normal.
- Confirmar que no se liberan defensores si la barrera no estaba activa y que no se producen errores por referencias nulas.

### D. Regresión

- Probar pase raso, pase al hueco, tiro colocado, tiro elevado, rebote en poste, atajada y saque de mano.
- Verificar especialmente que los pases al pie siguen registrando `receptor_destino` desde sus rutas originales.
- Revisar el depurador por errores de tipo, acceso a instancia liberada o llamadas a métodos inexistentes.

---

## 6. Resultado esperado

- **Balón:** menor fricción y menor amortiguación acumulada; el impulso se calcula para alcanzar una velocidad de llegada razonable sin depender de una fuerza arbitraria.
- **Receptor:** el pase al hueco activa una carrera real al punto proyectado. La recepción asistida no puede robarle prioridad a esa carrera.
- **Defensa:** la barrera conserva su ventana de bloqueo y se libera por tiempo o por recorrido del balón, reduciendo la avalancha de jugadores hacia una pelota que todavía no ha atravesado la zona.

## 7. Consideración de calibración

Los valores `0.08`, `0.035`, `0.18`, `0.8` y `1.25` son el punto de partida prescrito para esta iteración. La distancia real de rodadura depende también de la escala de la escena, la masa, el `linear_damp` efectivo del proyecto y los ajustes de física global de Godot. No compensar una discrepancia cambiando simultáneamente todos los parámetros: medir primero la distancia recorrida por un pase de velocidad inicial conocida y ajustar un único parámetro por iteración.
