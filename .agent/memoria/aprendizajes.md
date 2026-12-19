# Registro de Aprendizajes y Prevención de Regresiones

Este archivo almacena las lecciones técnicas críticas aprendidas durante el desarrollo de **Futsal 3D**. Debe consultarse antes de modificar cualquier script y actualizarse tras resolver bugs complejos o recibir correcciones del usuario.

---

## [2026-11-11] Física de rodadura en parqué y cálculo de impulso sin doble fricción
- **Archivo afectado:** `scripts/Balon3D.gd`
- **Causa raíz / Contexto:**
  El balón perdía velocidad prematuramente a los pocos metros porque se acumulaban tres frenos simultáneos con valores altos: la fricción de contacto del material (`friccion_suelo = 0.45`), la amortiguación exponencial del motor (`amortiguacion_lineal = 0.12`) y la desaceleración por script en `_controlar_rodadura_y_velocidad()` (`desaceleracion_rodadura = 0.85`). Además, `calcular_impulso_rodado()` usaba una aproximación lineal simple que subestimaba la pérdida real en distancias medias/largas.
- **Regla permanente:**
  1. Mantener los parámetros de parqué rápido (`friccion_suelo = 0.08`, `amortiguacion_lineal = 0.035`, `desaceleracion_rodadura = 0.18`, `amortiguacion_giro = 0.8`) sin compensar comportamientos subiendo globalmente todos los amortiguadores a la vez.
  2. `calcular_impulso_rodado()` debe resolver iterativamente la ecuación diferencial $\frac{dv}{dt} = -d\,v - a$ hacia atrás ($v_0 = (v_f + a/d)e^{d\,t} - a/d$) y devolver el módulo del impulso en $\text{N}\cdot\text{s}$ (ya multiplicado por `masa_balon`, nunca volver a multiplicar por la masa en el punto de llamada).
  3. No alterar el orden de `liberar()` y la asignación posterior de `linear_damp = 0.08` y `angular_damp = 0.8` en `liberar_al_hueco()` y `liberar_pase_raso()`.

---

## [2026-11-11] Prioridad de `_corriendo_al_espacio` sobre `receptor_destino` en el pase al hueco
- **Archivo afectado:** `scripts/Jugador3D.gd`
- **Causa raíz / Contexto:**
  En `ejecutar_pase_hueco()` se asignaba `_balon_referencia.receptor_destino = companero` y solo se llamaba a `asignar_objetivo_carrera_hueco()`, mientras que en `_physics_process()` la condición `es_mi_recepcion` (`b_actual.receptor_destino == self`) se evaluaba antes que `_corriendo_al_espacio`. Como consecuencia, el receptor entraba en `_procesar_recepcion_asistida()` y corría hacia la posición actual del balón en vez de esprintar hacia el punto proyectado `p_destino`.
- **Regla permanente:**
  1. Un pase al hueco (`ejecutar_pase_hueco()`) **nunca** debe asignar `receptor_destino = companero` (debe dejar `_balon_referencia.receptor_destino = null`) y debe activar el sprint del receptor llamando a `companero.correr_al_espacio(p_destino, t_trayectoria + 0.70)`.
  2. En el `match _estado` de `_physics_process()`, la rama `if _corriendo_al_espacio:` **siempre** tiene prioridad 1 sobre `elif es_mi_recepcion:`, impidiendo que la recepción asistida sobrescriba la carrera al espacio.
  3. No invocar `iniciar_recepcion_pase_entrante()` en pases al hueco, ya que su inicio ejecuta `detener_carrera_espacio()` y cancela la carrera. Mantener `receptor_destino` exclusivamente para los pases al pie (`ejecutar_pase()`).

---

## [2026-11-11] Estabilización de la ventana de bloqueo de la barrera defensiva (1.25 s y distancia XZ)
- **Archivo afectado:** `scripts/EntrenamientoTiroLibre.gd`
- **Causa raíz / Contexto:**
  La constante `VENTANA_BARRERA_VIVA = 0.60` era demasiado corta y liberaba a los defensores de la barrera a la IA antes de que el balón llegara o superara la línea de bloqueo, provocando que tanto defensores como atacantes rompieran filas prematuramente y convergieran en avalancha sobre el balón.
- **Regla permanente:**
  1. Mantener `VENTANA_BARRERA_VIVA: float = 1.25` segundos para garantizar que la formación de barrera conserve su postura y hitboxes activas durante el trayecto hacia los `5.0 m`.
  2. En `_actualizar_ventana_barrera(delta, pos_b)`, evaluar la superación de la barrera únicamente con el desplazamiento horizontal en el plano XZ (`Vector2(pos_b.x - _pos_origen_golpeo.x, pos_b.z - _pos_origen_golpeo.z).length() > maxf(0.0, distancia_barrera) + 1.2`), evitando que la altura `Y` de un tiro elevado infle artificialmente la distancia recorrida.

---

## [2026-11-27] Soporte nativo de Gamepad / Nintendo Switch Pro Controller y animación visual de botones
- **Archivos afectados:** `scripts/ui/TouchControls.gd`, `scripts/Jugador3D.gd`, `scripts/ui/HUDPartido.gd`
- **Causa raíz / Contexto:**
  1. En Godot 4, `JOY_BUTTON_A` (`0`) corresponde al botón físico inferior (Xbox `A`), mientras que en mandos Nintendo Switch el botón inferior está rotulado **B** y el derecho **A** (`JOY_BUTTON_B` = `1`), invirtiendo `A/B` y `X/Y`.
  2. El polling de botones en `_process()` podía perder pulsaciones rápidas y `Button.set_pressed_no_signal(true)` no produce efecto visual en botones sin `toggle_mode = true`.
  3. En Windows, Steam en segundo plano puede interceptar el Switch Pro Controller en modo escritorio si no se cierra o configura Steam Input.
- **Regla permanente (Receta):**
  1. Detectar automáticamente mandos Nintendo en `_actualizar_tipo_mando_conectado()` (`Input.get_joy_name(dev)` contiene `"switch"`, `"nintendo"`, `"pro controller"` o `"joy-con"`) para activar `modo_mando_nintendo = true` (mapeo por letras físicas: `JOY_BUTTON_B` = Pase, `JOY_BUTTON_A` = Tiro, `JOY_BUTTON_Y` = Corto/Elevado, `JOY_BUTTON_X` = Hueco).
  2. Procesar los botones por eventos en `_input(event)` vía `_procesar_evento_boton_gamepad(InputEventJoypadButton)` y dejar en `_procesar_input_gamepad(delta)` la lectura continua de sticks (`deadzone = 0.15`), D-Pad, gatillo `RT` (`JOY_AXIS_TRIGGER_RIGHT > 0.25`) y paneo/carga en tiro libre.
  3. Animar los botones táctiles con `_animar_boton_presionado()` (`pivot_offset = boton.size * 0.5`, `scale = Vector2(0.88, 0.88)`, `modulate = Color(1.35, 1.35, 1.35, 1.0)`) en lugar de `set_pressed_no_signal()`.
  4. Mantener en `Jugador3D._obtener_input_direccion_usuario()` y `_procesar_input_jugador()` el fallback directo de stick/D-Pad/sprint, y en `HUDPartido._unhandled_input()` el control de pausa (`JOY_BUTTON_START`), cierre (`JOY_BUTTON_B`) y omitir cinemática (`btn_omitir`).

---

## [2026-11-27] Poses multi-fase del arquero (`INCORPORACION_SUELO`) y flujo fail-safe de faltas/expulsión
- **Archivos afectados:** `scripts/Jugador3D.gd`, `scripts/core/GestorPartido.gd`, `scripts/core/GameManager.gd`
- **Causa raíz / Contexto:**
  1. Los arqueros cambiaban bruscamente desde poses caídas en el suelo a `GUARDIA_BAJA` sin transición intermedia.
  2. Llamar a `_procesar_expulsion()` inmediatamente en `registrar_falta()` ocultaba y movía al infractor fuera de la cancha antes de la cinemática arbitral, rompiendo el seguimiento de cámara y dejando jugadores congelados.
- **Regla permanente (Receta):**
  1. Usar `PoseArquero.INCORPORACION_SUELO` como fase intermedia mientras `_t_bloqueo_recuperacion_suelo > 0.0` y `_t_anim_atajada <= 0.20` antes de restaurar `PoseArquero.GUARDIA_BAJA`.
  2. Postergar `_procesar_expulsion()` hasta `_finalizar_cinematica_y_pasar_a_pre_pitazo()` en `GestorPartido.gd`, manteniendo la cinemática protegida con transición fade y desbloqueo fail-safe hacia `TIRO_LIBRE`.
  3. Mantener el reloj acelerado de partido en `GameManager.gd` escalado desde `duracion_partido_minutos_reales` (`@export_range(2.0, 12.0, 1.0)`).

---

## [2026-11-27] Bloqueo de botones en Vista Cenital de Entrenamiento (`MOUSE_FILTER_IGNORE` y orden Z de `TouchControls`)
- **Archivos afectados:** `scripts/EntrenamientoTiroLibre.gd`, `scripts/ui/TouchControls.gd`, `scenes/EntrenamientoTiroLibre.tscn`
- **Causa raíz / Contexto:** En vista cenital de `EntrenamientoTiroLibre`, activar `TouchControls` (`anchors_preset = 15` a pantalla completa y situado encima de `PanelEjecucionTiroLibre`/`BarraSuperior` en `UIEntrenamiento`) con `mouse_filter = Control.MOUSE_FILTER_PASS` bloqueaba todos los clics GUI hacia controles hermanos (en Godot 4 `MOUSE_FILTER_PASS` solo propaga hacia `get_parent_control()`, que bajo `CanvasLayer` es `null`). Además, `_es_clic_sobre_ui_interactiva()` invocaba `touch_controls.botones_accion`, propiedad que no estaba declarada en `TouchControls.gd`.
- **Regla permanente:** Mantener siempre la raíz de `TouchControls` en `Control.MOUSE_FILTER_IGNORE` (ya que sus gestos se leen por `_input(event)`), conservar declarada `@onready var botones_accion: Control` con tipado estático estricto en `TouchControls.gd`, y situar `TouchControls` por debajo en orden Z respecto a las barras/paneles de botones auxiliares en cualquier `CanvasLayer`.

---

## [2026-11-27] Calibración de Tiro Libre estilo eFootball (Cámara OTS, Folha Seca, Biomecánica y HUD)
- **Archivos afectados:** `scripts/CamaraTransmision.gd`, `scripts/Balon3D.gd`, `scripts/Jugador3D.gd`, `scripts/EntrenamientoTiroLibre.gd`, `scenes/Jugador3D.tscn`, `shaders/jugador_midpoly.gdshader`, `scenes/EntrenamientoTiroLibre.tscn`
- **Causa raíz / Contexto:**
  1. **Bloque 1 (Cámara OTS y retención en vuelo):** Con `distancia_detras_tl = 3.8` y `offset_lateral_tl = 0.90`, el lanzador recto ocluía el campo y la cámara abandonaba OTS apenas a los `5.0 m` (`_distancia_barrera_tl`), cortando la lectura de la curva y caída del balón.
  2. **Bloque 2 (Física Folha Seca y paneo):** El disparo ignoraba `camara.obtener_direccion_apuntado_tl()`, no compensaba analíticamente la deflexión lateral Magnus y carecía de aceleración descendente por *topspin* en el segundo tramo de vuelo.
  3. **Bloque 3 (Carrera, inclinación, follow-through y barrera):** La carrera previa duraba solo `0.35 s` (y `0.0 s` en vista táctica/tap), el lanzador quedaba anclado en estatua tras el impacto, los defensores en `en_pose_barrera` no ejecutaban `_aplicar_pose_esqueleto_actual()` ni saltaban, y no había inclinación lateral biomecánica en el golpeo.
  4. **Bloque 4 (Detalles visuales y HUD):** `LabelDorsal` tenía rotación `PI` en Y (mostrando `"01"` espejado sobre un `"7"` oscuro de la textura difusa de `Ch38_Shirt`), las etiquetas `LabelNombre` rivales se apilaban sobre el travesaño en OTS, `LabelGuiaSwipe` pisaba `BotonModoRegla` y `ContenedorBotonesAux` estaba abajo al centro.
- **Regla permanente (Receta consolidada en 4 bloques):**
  1. **Cámara OTS (`CamaraTransmision.gd`):** Mantener el balón centrado (`offset_lateral_tl = 0.0`, `distancia_detras_tl = 5.55`, `altura_tl = 1.85`, `altura_punto_mira_tl = 0.42`, `fov_tiro_libre = 46.0`, `duracion_transicion_tl = 0.24`), aplicar *dolly-in* sutil vía `actualizar_dolly_carrera_tl()` y retener la vista OTS con elevación de grúa (`+0.42 m`) hasta `1.18 s` (o detención) antes de cortar en `0.26 s` a `BROADCAST`. Soportar corte inmediato cuando `duracion <= 0.01` en `regresar_a_broadcast()`.
  2. **Física Folha Seca (`Balon3D.gd`, `EntrenamientoTiroLibre.gd`):** Mantener `aceleracion_folha_seca = 9.2` progresiva tras el primer tramo ascendente en `_aplicar_curva_tiro_colocado()`, resetear `_folha_seca_activa` en colisiones/detención/liberación, alinear `_calcular_y_disparar_swipe()` con `camara.obtener_direccion_apuntado_tl()` y compensar analíticamente la deflexión Magnus. Conservar los parámetros opcionales por defecto al final de `liberar_tiro_libre_swipe()` para compatibilidad con `TouchControls.gd`.
  3. **Biomecánica y Barrera (`Jugador3D.gd`, `EntrenamientoTiroLibre.gd`):** Posicionar al lanzador perfilado en diagonal (`-1.62 m` atrás, `-1.12 m` lateral a `~35°`), ejecutar pausa pre-carrera (`0.22 s` OTS / `0.08 s` táctica) + carrera cuadrática (`0.72 s` OTS / `0.62 s` táctica vía `solicitar_accion_tactica_con_carrera`), aplicar `inclinacion_golpeo_tl` (`26°` en tiros, `16°` en pases) con apertura horizontal de brazos, desacelerar el *follow-through* durante `0.45 s` (`COOLDOWN_GOLPEO_LANZADOR`) sin bloquear en estatua, y activar `_aplicar_pose_esqueleto_actual()` + salto reactivo (`iniciar_salto_barrera()` con `0.42 m` de pico) en los defensores de la barrera.
  4. **Visuales y HUD (`Jugador3D.tscn`, `jugador_midpoly.gdshader`, `EntrenamientoTiroLibre.tscn`, `EntrenamientoTiroLibre.gd`):** Orientar `LabelDorsal` hacia `+Z` (`double_sided = false`), elevar el piso de luminancia en `jugador_midpoly.gdshader` cuando `id_zona_malla == 3 && zona == 3`, ocultar `LabelNombre` rivales en OTS mediante `configurar_visibilidad_etiqueta_ots()`, ubicar `ContenedorBotonesAux` arriba a la derecha (`VBoxContainer` auto-ocultable al patear) y dibujar la columna cian + barra horizontal bajo el balón + cinta cian en `_on_capa_trazo_swipe_draw()`.

---

## [2026-11-28] Tiro Libre 2: Control de ángulo/altura en zona izquierda y arco 3D interactivo `Swipe & Hold`
- **Archivos afectados:** `scripts/CamaraTransmision.gd`, `scripts/EntrenamientoTiroLibre.gd`, `scripts/ui/TouchControls.gd`
- **Causa raíz / Contexto:**
  1. En la zona izquierda (`< 45%`), el paneo solo leía `delta_x` horizontal e ignoraba `delta_y`, impidiendo bajar o subir el ángulo de salida base (y la altura de la columna vertical cian y pitch OTS).
  2. En la zona derecha (`>= 45%`), al deslizar y mantener el dedo presionado (`Swipe & Hold`), la fórmula `longitud_acum / duracion` se degradaba con el tiempo retenido o inflaba al corregir, y el dibujo mostraba una línea 2D sobre el trazo del dedo en vez de la cinta balística 3D proyectada desde el balón.
- **Regla permanente (Receta):**
  1. En `CamaraTransmision.gd`, exponer `ajustar_altura_tiro_libre()` y `obtener_factor_altura_tl()` sobre `_factor_altura_apuntado_tl` (ajustando altura/pitch de cámara OTS y partiendo desde esa altura base en `_procesar_seguimiento_tiro_libre()`).
  2. En zona izquierda (`< 45%`), alimentar `delta_y` negativo hacia arriba para ajustar `_factor_altura_base_tl` y escalar la altura de la columna vertical cian (`0.78 m` a `3.05 m`) antes del disparo.
  3. En zona derecha (`>= 45%`), anclar la tangente inicial de salida (`_dir_salida_swipe`) y calcular potencia y comba desde `_swipe_pos_actual - p0` con transición hacia ajuste posicional en retención (`Swipe & Hold`), permitiendo corregir altura, dirección y efecto en tiempo real antes de soltar y unificando el cálculo en `_evaluar_balistica_swipe_tl()` tanto para la cinta cian 3D proyectada como para el disparo real. Si regresa a `< 32 px` tras mantener `>= 0.38 s`, cancelar limpiamente sin lanzar pase accidental.

---

## [2026-11-28] Bloque 2: Líneas de pase/hueco proyectadas, buffer de primer toque, anillos de sprint y modos de entrenamiento de cancha
- **Archivos afectados:** `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`, `scripts/core/GameManager.gd`, `scripts/core/GestorPartido.gd`, `scripts/Cancha3D.gd`, `scripts/ui/HUDPartido.gd`, `scripts/ui/MenuEntrenamiento.gd`, `scenes/ui/MenuEntrenamiento.tscn`
- **Causa raíz / Contexto:**
  1. Al soltar un pase hacia un compañero `> 2.5 m`, el control pasaba de inmediato al receptor mientras `tiene_posesion == false`, de modo que pre-cargar `Pase`, `Hueco` o `Tiro` antes de recibir disparaba `cambiar_a_mas_cercano_al_balon()`, `ordenar_presion_equipo()` o `ejecutar_barrida()`.
  2. `IndicadorControl` compartía un único recurso `StandardMaterial3D_indicador` en `scenes/Jugador3D.tscn`, impidiendo diferenciar visualmente trote vs sprint vs compañero de apoyo sin multiplicar Draw Calls.
  3. Las tarjetas **Entrenamiento Ofensivo** y **Partido de Práctica** estaban en estado `"PRÓXIMAMENTE"`, sin flujo en `Cancha3D` para jugar 5 vs Arquero (retirando visitantes de campo y reiniciando jugada tras gol, atajada o balón fuera) ni 5v5 libre sin expiración de reloj.
- **Regla permanente (Receta):**
  1. Mantener `esta_recibiendo_pase_propio()` y el buffer de primer toque (`_buffer_accion_primer_toque`, `_t_expiracion_buffer_toque = 1.35`) en `Jugador3D.gd`, consumiéndolo al final de `tomar_posesion(balon)` hacia la dirección activa del joystick, y limpiándolo ante pérdida de control, rival con balón o congelamiento.
  2. Asignar en `Jugador3D._actualizar_indicador_control_visual()` uno de los tres materiales estáticos compartidos (`_mat_anillo_trote` blanco, `_mat_anillo_sprint` cian neón, `_mat_anillo_opcion` verde menta) sin clonar `_pool_materiales_atlas` en mallas `Ch38_*`.
  3. Dibujar en `TouchControls._draw()` las líneas proyectadas en parqué (blanca en `PASE`, verde menta `#3CEB9B` en `HUECO`, cono esmeralda en `TIRO`), los cursores huecos `▽` y la barra horizontal compacta (`76×6 px`) bajo los pies del jugador activo consumiendo los métodos puros `calcular_previsualizacion_*()` de `Jugador3D.gd` (0 Draw Calls 3D en GLES3).
  4. Preservar el modo de entrenamiento (`GameManager.ModoJuego`) al reiniciar (`reiniciar_partido()`) y volver a `MenuEntrenamiento.tscn` en `salir_de_sesion_actual()`, retirando a los 4 jugadores de campo visitantes con `expulsar_jugador()` en `ENTRENAMIENTO_OFENSIVO`.

---

## [2026-11-28] Bloque 3: Mecánicas táctiles eFootball (Impresionantes, Finta, Apretar/Match-up, Toque certero y Parada rápida)
- **Archivos afectados:** `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`
- **Causa raíz / Contexto:**
  1. `btn_hueco` y `btn_sprint` usaban `_conectar_botones_respaldo()` (`button_down`/`button_up`) además de `InputEventScreenTouch` en `_input()`, impidiendo detectar gestos swipe/doble toque unificados en táctil + mouse y duplicando disparadores si se procesaban ambas vías.
  2. Faltaban variantes avanzadas de golpeo (`IMPRESIONANTE` con barra violeta y wind-up cancelable), `Finta de tiro`, `Toque certero`, `Parada rápida`, y un set defensivo granular (`CAMBIAR` direccional, `APRETAR` con anillo violeta y postura *Jockey* ágil, `ENTRADA` limpia de pie vs `▼ BARRIDA`, y `▲ 2° DEF` / `▼ CANCELAR` en sprint defensivo).
- **Regla permanente (Receta):**
  1. Unificar los 4 botones de acción (`btn_tiro`, `btn_pase`, `btn_hueco`, `btn_sprint`) exclusivamente en `TouchControls._input()` para táctil y mouse (`_conectar_botones_respaldo()` queda vacío), limpiando IDs y escala al cambiar `ModoHUD` o perder visibilidad.
  2. Agregar `TipoTiro.IMPRESIONANTE`, `TipoPase.IMPRESIONANTE`, y `enum TipoHueco { FILTRADO_RASO, FILTRADO_ELEVADO, IMPRESIONANTE }` preservando los índices existentes y el valor por defecto `FILTRADO_RASO`; activar wind-up en `Jugador3D._procesar_windup_accion(delta)` (`0.26 s`/`0.22 s` en Impresionantes, `0.10 s` en tiros normales, `sin_windup = true` en consumos de primer toque), cancelable en `TIRO` mediante `PASE` o corte brusco de joystick (`dot < 0.18`) hacia `ejecutar_finta_tiro()`.
  3. En defensa (`ModoHUD.DEFENSA`), activar `establecer_apretar_defensivo(true)` mientras se mantiene `APRETAR` (`LT` en gamepad) usando `_mat_anillo_apretar` violeta compartido y mayor radio de intercepción; separar `ejecutar_entrada_pie()` (tap) de `ejecutar_barrida()` (`▼` / `LB`); implementar `cambiar_jugador_direccional()` (swipe en `CAMBIAR`), `ordenar_presion_equipo()`/`cancelar_presion_equipo()` (`▲`/`▼` en `PRESIÓN`), `ejecutar_toque_certero()` (flick rápido `<0.42 -> >=0.88` o doble tap en `ESPRINTAR`) y `ejecutar_parada_rapida()` (doble tap izquierda `<45%` con joystick neutro).

## [2026-11-28] Bloque 4: Tiros de esquina simétricos, jugadas de pizarra, diana de caída y Entrenamiento de Córner
- **Archivos afectados:** `scripts/CamaraTransmision.gd`, `scripts/Jugador3D.gd`, `scripts/Cancha3D.gd`, `scripts/core/GestorPartido.gd`, `scripts/core/GameManager.gd`, `scripts/ui/TouchControls.gd`, `scripts/ui/MenuEntrenamiento.gd`, `scenes/ui/MenuEntrenamiento.tscn`, `scripts/EntrenamientoCorner.gd`, `scenes/EntrenamientoCorner.tscn`
- **Causa raíz / Contexto:**
  1. Un córner puede ejecutarse desde ambos lados de la pista, por lo que calcular la trayectoria en el espacio de mundo asumiendo avance fijo en `+X` (como en tiros libres) rompe la simetría en uno de los banderines; además, el lanzador en `(±19.55, ±9.55)` y su carrera previa necesitaban margen en el clamp de `_en_posicion_saque`.
  2. Para replicar la lectura del área observada en la referencia y adaptarla al 5v5 FIFA Futsal (`5.0 m` distancia reglamentaria de defensores, pizarra de jugadas y alternativa de córner en corto), hacían falta una cámara simétrica que corte temprano a `BROADCAST`, marcador `><` de caída en césped, soporte de remate aéreo de primera y una escena de entrenamiento dedicada habilitada desde `MenuEntrenamiento`.
- **Regla permanente (Receta):**
  1. Usar la función estática compartida `TouchControls.evaluar_balistica_swipe_corner()` tanto en partido (`SAQUE_ESQUINA` vía `ModoHUD.CORNER`) como en `EntrenamientoCorner.gd`, derivando la base horizontal directamente desde `u_frente = camara.obtener_direccion_apuntado_tl()` y `u_lat_cam = camara.global_transform.basis.x` en plano XZ para garantizar simetría exacta entre `LadoCorner.IZQUIERDA_NORTE` y `DERECHA_SUR`, junto con `_dibujar_diana_caida_corner_2d()` (`><`) y `activar_marcador_caida_corner()`.
  2. Configurar `CamaraTransmision` con `ModoCamara.TRANSICION_CORNER` / `CORNER` (`distancia_detras_corner = 4.15`, `altura_corner = 2.08`, `altura_punto_mira_corner = 0.72`, `fov_corner = 48.0`, `LIMITE_YAW_CORNER_RAD = deg_to_rad(38.0)`), cortando a `BROADCAST` en `0.22 s` a los `0.14 s` tras el golpeo (con fallback de `0.24 s` en `GestorPartido._finalizar_reanudacion()`) y alternancia limpia con `_vista_tactica_corner` usando `_asegurar_botones_aux_corner()` / `_es_posicion_en_ui_corner()`.
  3. En `Jugador3D.gd`, ampliar el clamp de `_en_posicion_saque` en `_physics_process()` a `[-21.3, 21.3] × [-11.9, 11.5]` y añadir `_puede_rematar_aereo_primer_toque(balon)` con captura aérea hasta `y <= 1.82` en `_chequear_proximidad_balon()` y `tomar_posesion()` para remates pre-cargados de volea/cabeza; en `GestorPartido.gd` gestionar `RutinaCorner` (`SEGUNDO_PALO`, `VOLEA_EXTERIOR`, `BLOQUEO_PRIMER_PALO`), `alternar_corner_corto()` y defensa a `5.0 m`, enlazando `GameManager.cargar_entrenamiento_corner()` y `TarjetaCorner` en `MenuEntrenamiento`.

## [2026-11-28] Bloque 5: Penales (Pateador y Arquero), Regla FIFA 6m/10m y Entrenamiento de Penales
- **Archivos afectados:** `scripts/CamaraTransmision.gd`, `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`, `scripts/core/GestorPartido.gd`, `scripts/core/GameManager.gd`, `scripts/ui/MenuEntrenamiento.gd`, `scenes/ui/MenuEntrenamiento.tscn`, `scripts/EntrenamientoPenales.gd`, `scenes/EntrenamientoPenales.tscn`
- **Causa raíz / Contexto:**
  1. Para reproducir el sistema de penales observado en la referencia (Pateador y Arquero compartiendo exactamente el mismo encuadre simétrico centrado detrás del punto penal, sin barra de potencia ni diana en pateador y sin botones/joystick en arquero) adaptado a FIFA Futsal (`6.0 m` y Doble Penalti `10.0 m`), faltaban el estado de cámara/partido específico, el haz 3D cian directo al arco y la estirada direccional WYSIWYG del portero disparada al plantarse el pie de apoyo.
  2. Además, el hard-clamp horizontal de `Jugador3D` en `PORTERO` (`±16.50 m`) impedía que el guardameta adelantara hasta `5.0 m` (`X = ±15.0 m`) en Doble Penalti de `10 m`, y la cámara lateral del modelo (`ModeloJugador` rotado `180°`) requería derivar el signo anatómico (`_lado_pose_arquero`) mediante proyección sobre `-global_transform.basis.x`.
- **Regla permanente (Receta):**
  1. En `CamaraTransmision.gd` agregar `ModoCamara.TRANSICION_PENAL` y `PENAL` al final del `enum`, manteniendo el plano detrás del punto (`distancia_detras_penal = 4.85`, `altura_penal = 1.68`, `altura_punto_mira_penal = 0.88`, `fov_penal = 44.0`) tanto cuando patea Local como cuando ataja Local, y conservar la toma después del golpeo con `notificar_impacto_penal()`.
  2. En `Jugador3D.gd` incorporar `en_duelo_penal_arquero`, `configurar_guardia_penal_arquero()` (split-step en guardia sobre la línea) y `ejecutar_estirada_penal()` con proyección anatómica sobre `-global_transform.basis.x`, incluir `PoseArquero.ESTIRADA_ALTA` en la transición hacia `INCORPORACION_SUELO`, bloquear `_reaccionar_a_disparo_inmediato()` durante un duelo penal y ampliar el clamp del portero a `[-19.88, -14.85]` / `[14.85, 19.88]`.
  3. En `TouchControls.gd` compartir las funciones estáticas `evaluar_balistica_swipe_penal()`, `dibujar_haz_penal_2d()` (`#20E8C8`) y `evaluar_swipe_arquero_penal()` para `ModoHUD.PENAL_LANZADOR = 6` / `PENAL_PORTERO = 7` y `EntrenamientoPenales.gd`; en `GestorPartido.gd` añadir `EstadoPartido.TIRO_PENAL` al final del `enum` (`iniciar_tiro_penal()`, `_mantener_despeje_penal()`, `_procesar_penal_ia()` para penales en contra) y habilitar `TarjetaPenales` desde `MenuEntrenamiento`.

---

## [2026-11-28] Pases estilo eFootball (triángulo libre, líneas grisáceas esbeltas, cono sin bloqueo) y fix de banda en Entrenamiento Ofensivo
- **Archivos afectados:** `scenes/Jugador3D.tscn`, `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`, `scripts/Balon3D.gd`, `scripts/Cancha3D.gd`, `scripts/core/GestorPartido.gd`
- **Causa raíz / Contexto:**
  1. `FlechaGuiaPase` tenía un vástago largo (`CuerpoFlecha` de `0.72 m`) y `PuntaFlecha` grande que en `Jugador3D._actualizar_flecha_guia_pase()` hacía *snap* rígido y verde hacia `receptor_viable`, mientras `es_opcion_de_pase = true` encendía anillos verdes bajo todos los compañeros IA. Además, `_buscar_mejor_receptor()` permitía seleccionar a un compañero detrás del joystick (`fallback_campo` sin filtrar ángulo en jugadores controlados) y `TouchControls._dibujar_guias_juego_abierto()` dibujaba cintas anchas/conos verdes enganchados mientras se cargaba el botón.
  2. En `Entrenamiento Ofensivo`, al cruzar cualquier lateral (`|Z| > 10.05`), `GestorPartido.reiniciar_jugada_entrenamiento_ofensivo()` invocaba `_balon.soltar_posesion()`, método inexistente en `Balon3D.gd`, abortando la corrutina con `_reiniciando_jugada_ofensiva = true` y `esta_fuera_de_juego = true` mientras el jugador quedaba detenido contra el clamp asimétrico `z = 10.5`. Adicionalmente `Balon3D` activaba `esta_fuera_de_juego = true` antes de que `Cancha3D`/`GestorPartido` procesaran la salida.
- **Regla permanente (Receta):**
  1. Mantener `CuerpoFlecha` oculto (`visible = false`, conservando el nodo para compatibilidad con `@onready var cuerpo_flecha_mesh`), usar solo `PuntaFlecha` compacta (`Vector3(0.3, 0.22, 0.012)` a `z = -0.74`) girando libremente 360° en `_actualizar_flecha_guia_pase()` con color gris plata traslúcido `Color(0.86, 0.89, 0.90, 0.72)` y anillo `IndicadorControl` únicamente en el jugador controlado (`es_opcion_de_pase = false` en juego abierto por defecto).
  2. En `_buscar_mejor_receptor()`, usar cono frontal (`similitud_angulo >= 0.40`, o `0.25` solo en corredor activo con `_t_desmarque_ofensivo > 0.0`) ponderando distancia ideal por potencia, y retornar `null` cuando `es_controlado` es `true` para permitir pases libres al espacio sin enganche trasero.
  3. En `TouchControls._dibujar_guias_juego_abierto()`, mostrar únicamente la barra bajo los pies durante la carga y dibujar líneas finas gris plata `#dae2e4` (`Color(0.855, 0.886, 0.894, 0.38)` / `0.42`) únicamente al ejecutar (`_t_linea_ejecutada > 0.0` con desvanecimiento en el último 35%): 1 línea fina en `PASE` (`2.4 px`) y `TIRO` (`2.6 px`), y doble riel paralelo fino (`1.9 px` c/u) en `HUECO`, sin puntas de flecha.
  4. Conservar `Balon3D.soltar_posesion()`, delegar la asignación final de `esta_fuera_de_juego = true` a `Cancha3D`/`GestorPartido` (conectando `linea_fondo_cruzada_fuera`), validar banda en ambos scripts (`|Z| > 10.05` sin zona muerta en `|X|`) y mantener clamp Z simétrico `[-11.2, 11.2]`.

---

## [2026-11-28] Bloque 1 (Post-revisión): Portería oficial FIFA Futsal `3.00 × 2.00 m`, eliminación de palo fantasma y reglas GLSL en `.gdshader`
- **Archivos afectados:** `scenes/Porteria3D.tscn`, `scripts/Porteria3D.gd`, `shaders/porteria_franjas.gdshader`, `shaders/red_futsal.gdshader`, `scripts/Balon3D.gd`, `scripts/Cancha3D.gd`, `scripts/core/GestorPartido.gd`, `scripts/EntrenamientoTiroLibre.gd`, `scripts/EntrenamientoCorner.gd`, `scripts/EntrenamientoPenales.gd`, `scripts/Jugador3D.gd`, `.agent/context/arquitectura_base.md`
- **Causa raíz / Contexto:**
  1. Existía una discrepancia física de `~31 cm` ("palo fantasma"): `Porteria3D.tscn` colocaba postes en `±1.85 m` y larguero a `2.20 m`, mientras los scripts validaban gol contra `±1.52..1.54 m` e `Y <= 2.02..2.04 m`. Además, `MarcoPostes` (`bounce = 0.80`) incluía colisionadores traseros delante de `RedColision` (`ColRedFondo`), rebotando tiros válidos hacia afuera.
  2. En archivos `.gdshader` (Godot Shading Language / GLSL ES 3.0) NO debe escribirse sintaxis de tipado de GDScript (`float x: float = ...`); en su lugar debe usarse sintaxis GLSL estándar (`float x = ...`).
- **Regla permanente (Receta):**
  1. `Porteria3D.gd` centraliza dimensiones oficiales FIFA Futsal (`ANCHO_INTERIOR_ARCO = 3.00`, `ALTO_INTERIOR_ARCO = 2.00`, `GROSOR_POSTE = 0.08`, `TOLERANCIA_Z_GOL = 1.52`, `TOLERANCIA_Y_GOL = 2.02`) y expone `static func esta_dentro_marco_gol(pos_y: float, pos_z: float) -> bool` usada de forma uniforme por `Balon3D`, `Cancha3D`, `GestorPartido`, `EntrenamientoTiroLibre`, `EntrenamientoCorner` y `EntrenamientoPenales`.
  2. `Porteria3D.tscn` usa únicamente 3 colisionadores delanteros en `MarcoPostes` (`ColPosteIzq/Der` en `Z = ±1.54` y `ColTravesano` en `Y = 2.04`), red absorbente (`bounce = 0.04`, `friction = 0.90`) detrás de los postes, `GoalTrigger` `0.80 × 1.98 × 2.98`, postes cuadrados bicolor rojo/blanco en franjas de `20 cm` (`shaders/porteria_franjas.gdshader` con `instance uniform int eje_franja`), soportes traseros tipo `"D"` (`0.80 m` arriba / `1.00 m` suelo) meramente visuales sin colisión y red trenzada `10×10 cm` (`shaders/red_futsal.gdshader`).
  3. Calibrar objetivos de tiro y clamps Z de `Jugador3D.gd` al arco oficial (`±1.30`, `±1.22`, `±0.88`, `±1.43`, guardameta `±1.58`, dive `±1.32`, `±1.42`, `±1.48`, manos `±1.75`).

## [2026-11-28] Bloque 2: Penales en 6 zonas lineales, dispersión por fatiga real (`estamina_actual`) y achique frontal de futsal en *La Cruz*
- **Archivos afectados:** `scripts/Jugador3D.gd`, `scripts/core/GestorPartido.gd`, `scripts/ui/TouchControls.gd`, `scripts/EntrenamientoPenales.gd`, `scenes/EntrenamientoPenales.tscn`
- **Causa raíz / Contexto:**
  1. El swipe anterior en penales mezclaba comba Magnus y dispersión continua en lugar del comportamiento lineal directo en 6 zonas con cinta plana degradada y error real derivado de cansancio y atributos del lanzador.
  2. El arquero de futsal en penales no salía al achique hacia adelante (`~0.9–1.08 m`) ni usaba *La Cruz* / *Despliegue en L* según altura al pie de apoyo, y faltaba la guía visual blanca bajo el portero al elegir lado.
- **Regla permanente (Receta):**
  1. Incorporar `estamina_actual` (`establecer_estamina()`, `obtener_factor_fatiga()`) en `Jugador3D` con desgaste dinámico en partido cuando `reloj_neto_activo == true` (sprint/trote modulados por `resistencia`), penalización de sprint bajo `50%`, mayor dispersión en `ejecutar_tiro()`, y recuperación en `GestorPartido._restaurar_estamina_jugadores()` (inicio y descanso `+22.0`).
  2. En `TouchControls.evaluar_balistica_swipe_penal(..., aplicar_dispersion_real: bool = false)`, forzar trayectoria recta sin comba (`comba_ajustada = 0.0`) mapeada a **6 zonas** (`IZQUIERDA/CENTRO/DERECHA × ABAJO/ARRIBA`), renderizada con cinta plana `#16E0AF` estrechándose y desvaneciéndose hasta `0` en la punta (`dibujar_haz_penal_2d()`); aplicar dispersión por `finalizacion`, `balon_parado`, `resistencia` y `obtener_factor_fatiga()` únicamente al soltar (`aplicar_dispersion_real = true`), borrando la cinta en el impacto. En `EntrenamientoPenales`, incluir `BotonEstadoFisico` (`FRESCO 100% / CANSADO 52% / AGOTADO 18%`).
  3. Dibujar guía horizontal blanca traslúcida `◄──────►` bajo el arquero (`TouchControls.dibujar_guia_arquero_penal_2d()`) antes del impacto; en `Jugador3D.ejecutar_estirada_penal(..., y_tiro_real)` conservar `_x_guardia_penal_base` y proyectar velocidad frontal de achique (`~2.55–3.25 m/s`, clamp `<= 1.08 m` en `_aplicar_movimiento()`) combinada con `DESPLIEGUE_L` (bajo), `LA_CRUZ` (medio/centro) o `ESTIRADA_ALTA` (escuadra) según `y_tiro_real` transmitido en el pie de apoyo.

## [2026-11-28] Bloque 3: Córners estilo Volta FC 26 (cámara cenital + diana en piso) e IA táctica 5v5
- **Archivos afectados:** `scripts/CamaraTransmision.gd`, `scripts/ui/TouchControls.gd`, `scripts/EntrenamientoCorner.gd`, `scenes/EntrenamientoCorner.tscn`, `scripts/core/GestorPartido.gd`, `scripts/Jugador3D.gd`
- **Causa raíz / Contexto:**
  1. La cámara OTS baja de córner dificultaba leer toda la pizarra y bloqueos de futsal 5v5 frente al enfoque cenital/broadcast visto en Volta FC 26 con retícula móvil en piso y opción directa de pase raso corto o centro bombeado.
  2. En juego abierto la CPU requería contención paciente perfilada hacia banda, permuta automática cuando un compañero quedaba superado tras el balón, sombreado de carril de pase (`Sombra de Pase`), bloque compacto en lado débil y desmarques ofensivos con apoyo ante presión y reciclaje de cortes al segundo palo.
- **Regla permanente (Receta):**
  1. `CamaraTransmision` mantiene `BROADCAST` en `SAQUE_ESQUINA` (`regresar_a_broadcast(0.45)`) sin afectar `TIRO_LIBRE` / `TIRO_PENAL`. Tanto `ModoHUD.CORNER` en `TouchControls` como `EntrenamientoCorner` permanecen en cámara de transmisión con joystick moviendo la diana amarilla en piso (`_dibujar_diana_volta_piso_2d()`), ejecutando pase raso en `PASE` o bombeado parabólico hacia la retícula (`_ejecutar_lob_volta_corner()`) con `PASE ▲` / `HUECO ▲`. `GestorPartido._configurar_posicionamiento_corner()` y `EntrenamientoCorner` aplican coreografías reales de `VOLEA_EXTERIOR`, `BLOQUEO_PRIMER_PALO` y `SEGUNDO_PALO`.
  2. En `Jugador3D`, la IA defensiva (`_obtener_ancla_zonal_rol()`, `_calcular_posicion_marcaje_defensivo()`, `_comportamiento_defensa_rival()` y `_comportamiento_defensa_local()`) aplica bloque compacto (`7.5–9.0 m`) con cierre de ala opuesta en lado débil, `Sombra de Pase` (`52%`), jockey con sesgo interior (`-signf(P.z) * 0.45`) y robo paciente (`dist < 1.08`), y permuta automática (`+3.2` de penalización si el defensor fue superado tras el balón con repliegue al embudo central).
  3. La IA ofensiva (`_calcular_posicion_desmarque_ofensivo()`, `_obtener_ancla_zonal_rol()`) acerca apoyos en triángulo (`4.6–6.5 m`) si el portador sufre presión (`> 0.45`), evita quedar oculta detrás de rivales desplazándose perpendicularmente (`1.25 m` de pasillo) y cicla cortes al segundo palo con reciclaje a `11.2 m`.

---

## [2026-12-06] Bloque 1: Fix de reinicio de Tiro Libre tras contraataque/despeje y red dinámica GLES3 estilo eFootball
- **Fecha:** `2026-12-06`
- **Archivos afectados:** `scripts/EntrenamientoTiroLibre.gd`, `scenes/Porteria3D.tscn`, `shaders/red_futsal.gdshader`, `scripts/Porteria3D.gd`, `scripts/Balon3D.gd`
- **Causa raíz / Contexto:**
  1. En `EntrenamientoTiroLibre.gd`, durante `LIVE_PLAY` tras un disparo bloqueado o contraataque rival, el arco izquierdo (`PorteriaIzquierda/GoalTrigger`) no estaba conectado ni se reiniciaba al cruzar `pos_b.x <= -19.95` o despejar más allá de `pos_b.x < -2.5`; además cada pase entre rivales reiniciaba el temporizador de posesión defensiva y dejaba visibles `banner_resultado` y `label_guia_swipe`.
  2. La malla trasera/superior/lateral de `Porteria3D.tscn` usaba `QuadMesh` de baja subdivisión sin desplazamiento de vértices al impacto.
- **Regla permanente (Receta):**
  1. Conectar `$PorteriaIzquierda/GoalTrigger` a `_on_area_gol_izquierda_body_entered()`, manejar `not es_arco_derecho` en `_on_balon_gol_detectado()`, detectar cruce a portería izquierda (`pos_b.x <= -19.95`) y despeje rival a campo local (`pos_b.x < -2.5`), aplicar tope duro `TIEMPO_MAX_LIVE_PLAY_S = 9.0` con decaimiento gradual de `_tiempo_posesion_defensiva` en balón suelto, y auto-ocultar carteles tras `_tiempo_banner_vivo = 2.2`.
  2. Subdividir mallas de red en `Porteria3D.tscn` (`18×12`, `16×8`, `10×12`) y calcular en `shaders/red_futsal.gdshader` (GLSL puro, sin tipos GDScript) bolsa y onda amortiguada anclada al marco (`pin_frente * pin_suelo`) disparada desde `Porteria3D.registrar_impacto_red()` y `Balon3D._notificar_impacto_visual_red()`.

---

## [2026-12-06] Bloque 2: UI táctica en arco y tarjetas de Tiro Libre estilo eFootball Mobile
- **Fecha:** `2026-12-06`
- **Archivos afectados:** `scenes/ui/TouchControls.tscn`, `scenes/ui/HUDPartido.tscn`, `scripts/ui/TouchControls.gd`, `scenes/EntrenamientoTiroLibre.tscn`, `scripts/EntrenamientoTiroLibre.gd`, `scripts/core/GestorPartido.gd`
- **Causa raíz / Contexto:**
  1. `HUDPartido.tscn` duplica los controles táctiles bajo `MargenControles` en lugar de instanciar `TouchControls.tscn`, por lo que cambios de tamaño/posición debían sincronizarse en ambas escenas y en estilos programáticos de `TouchControls.gd`.
  2. Los botones auxiliares de Tiro Libre usaban fondos oscuros en lugar del esquema blanco sólido `#FFFFFF` / texto `#0A6EBD` / botón azul-cian `Confirmar   >` de eFootball Mobile.
- **Regla permanente (Receta):**
  1. Mantener siempre sincronizadas `scenes/ui/TouchControls.tscn` y `scenes/ui/HUDPartido.tscn` con botones circulares verde oscuro en arco (`Disparo` 112×112, `Pase pr.` 110×110, `Pase` 112×112, `Esprintar` 122×122), etiquetas de Defensa (`Cambiar`, `Apretar`, `Entrada`, `Esprintar\nY Presión`) y biseles/arcos `draw_arc` en `TouchControls._dibujar_aros_y_muescas_efootball()`.
  2. Aplicar tarjetas blancas redondeadas (`Elegir lanzador`, `Cambio de posición`, `Cambiar vista`, botón `Confirmar   >`) tanto en `EntrenamientoTiroLibre` como en `ContenedorAuxTiroLibre` de partido (`TouchControls.gd` + `GestorPartido.cambiar_lanzador_tiro_libre()`), restaurando los estilos de Ataque al pulsar `Confirmar` o conmutar vista.

---

## [2026-12-06] Bloque 3: Reglamento oficial FIFA Futsal (Tiro Indirecto, Arco 6m Radial, 5 Infracciones del Portero y Doble Penalti)
- **Fecha:** `2026-12-06`
- **Archivos afectados:** `scripts/Balon3D.gd`, `scripts/visual/FiguraArbitro3D.gd`, `scripts/Portero.gd`, `scripts/core/GestorPartido.gd`, `scripts/Jugador3D.gd`
- **Causa raíz / Contexto:**
  1. `Balon3D._evaluar_cruce_plano_meta()` y `es_gol_valido_posicional()` filtraban temprano goles indirectos (`not es_gol_valido_reglamentario()`), impidiendo que `GestorPartido.validar_y_procesar_gol()` concediera Saque de Meta en tiros indirectos o Saque de Esquina ante autogoles directos de saque; además `puede_ser_capturado_por()` bloqueaba en silencio el segundo toque del sacador sin pitar falta técnica y `soltar_posesion()` limpiaba `tiene_balon_en_manos`/`portador_actual` antes de `liberar_*()`.
- **Regla permanente (Receta):**
  1. `Balon3D` emite `infraccion_doble_toque_saque` vía `_procesar_interaccion_jugador()` cuando `en_saque_reglamentario and toques_en_jugada == 1 and tiempo_desde_saque > 0.36`, rastrea `portero_ya_jugo_sin_rival[0..1]`, `porteros_soltaron_manos_sin_toque[0..1]` y `proviene_de_saque_banda_equipo` (recibiendo `pasador = self` y llamando a `registrar_liberacion_manos_portero()` desde `Jugador3D`), y delega siempre la anulación reglamentaria del cruce de meta a `GestorPartido.validar_y_procesar_gol()`.
  2. `GestorPartido.registrar_falta_indirecta()` NO suma falta acumulable, traslada radialmente infracciones dentro del área al borde exacto de 6m (`esta_dentro_area_6m()` / `calcular_punto_arco_6m_mas_cercano()`), muestra a `FiguraArbitro3D.aparecer_senal_tiro_indirecto()` con brazo derecho vertical sin tarjeta hasta el 2° toque, vigila los `4.0 s` del portero en mitad propia (`_actualizar_regla_4s_portero_en_juego()`, solo en partido oficial), concede córner en autogoles directos de saque y aplica en `DOBLE_PENALTI` prohibición de pase (`_es_doble_penalti_en_ejecucion()`) + amarilla y repetición si el portero achica `< 4.92 m`.
  3. `Portero` valida manos prohibidas (`cesión pie`, `saque de banda compañero`, `doble contacto manual`) y 2° toque en mitad propia sin contacto rival; `Jugador3D` sanciona con Tiro Libre Indirecto la obstrucción al saque manual del portero.

---

## [2026-12-06] Bloque 4: Mecánicas de futsal vivo (Pase y corre, Quiebre y Pisadas de balón)
- **Fecha:** `2026-12-06`
- **Archivos afectados:** `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`
- **Causa raíz / Contexto:**
  1. `ejecutar_pase()` activaba el desmarque automáticamente sin distinguir entre *Pared* recta y *Pase y carrera (Quiebre)* diagonal por detrás del marcador, faltaba pre-carga de *Pisada de control* y *Amago de dejar correr* durante la recepción, y se requería diferenciar regate en espacio reducido (*Drible en una baldosa*) de cortes explosivos frente a rival (*La Croqueta* / *Pisada y recorte* / *Toque certero*).
- **Regla permanente (Receta):**
  1. `TouchControls` detecta historial de flicks del joystick izquierdo (`_joy_flick_reciente_*`, `_joy_prev_flick_*`) y ventana post-pase de `0.32 s` (`_tiempo_fin_ventana_pared_s` solo si `tenia_posesion_al_soltar`) o `LB + Pase` para disparar `Jugador3D.iniciar_pasa_y_corre(dir, es_quiebre_curvo)` (`Pared` recta vs. curva diagonal ciega con `_direccion_carrera_desmarque()`), manteniendo el cursor `▽` siempre dibujado sobre el corredor activo en `_dibujar_guias_juego_abierto()`.
  2. Doble toque en sprint o flick angular en `TouchControls` activa `Jugador3D.ejecutar_regate_quiebre()` (`La Croqueta` lateral o `Pisada y recorte` de quiebre con destello blanco en anillo `_t_destello_quiebre_anillo`), `ejecutar_toque_certero()` en pista abierta o `activar_amago_dejar_correr()` durante recepción; doble toque en zona izquierda ejecuta `ejecutar_parada_rapida()` (*Pisada de control* con pose procedural de suela `_t_pose_pisada_suela`) o pre-carga `"PISADA_CONTROL"` vía `pre_cargar_pisada_control()`, mientras el trote lento aplica *Drible en una baldosa* (`0.38 m` de balón y `1.38×` agilidad de giro).

---

## [2026-12-06] Fix eFootball de Pase al Hueco: Rodadura Bietápica, Apuntado al Espacio y Recepción en Carrera
- **Fecha:** `2026-12-06`
- **Archivos afectados:** `scripts/Balon3D.gd`, `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`
- **Causa raíz / Contexto:**
  1. **Desajuste físico entre salida y llegada (`Jugador3D.ejecutar_pase_hueco()` + `Balon3D`):** Se estimaba `t_trayectoria` con `_calcular_velocidad_pase_hueco()` (`15–28.5 m/s`), pero se golpeaba vía `calcular_impulso_rodado(dist, vel_llegada)` usando amortiguación fija de parqué (`0.035`/`0.18`), generando salidas lentas a baja carga o llegadas demasiado rápidas respecto al sprint máximo del receptor (`5.2–7.3 m/s`).
  2. **Frenazo en recepción en carrera (`Jugador3D.tomar_posesion()`):** Llamar a `detener_carrera_espacio()` borraba `velocity = Vector3.ZERO`, `sprint_activo = false` y `_sprint_tactil_mantenido = false`, clavando al receptor en 1 frame justo al alcanzar el pase filtrado.
  3. **Apuntado al espacio libre vs. pies actuales (`Jugador3D`):** `_buscar_mejor_receptor()` solo evaluaba ángulo al pie actual y devolvía `null` fuera de cono haciendo fallback a `ejecutar_pase()` raso; mientras `_calcular_mejor_punto_hueco_conos()` ignoraba `dir_busqueda` / `potencia` y proyectaba hasta `±17.8 m` sin chequear manos del portero rival ni rayo desde el pasador.
  4. **Desincronización de dispersión, `FILTRADO_ELEVADO` y *Pasa y Corre*:** `desvio_angulo` rotaba el balón sin actualizar `p_destino_real` en `correr_al_espacio()` ni en HUD; `FILTRADO_ELEVADO` vía `liberar_cucharita()` dejaba `_en_pase_hueco = false` (impidiendo `esta_recibiendo_pase_propio()` y pre-carga al primer toque); y `TouchControls._finalizar_toque_hueco()` no abría ventana de flick de *Pase y corre* ni limpiaba `_resaltar_indicadores_swipe_hueco(TipoHueco.FILTRADO_RASO)`.
- **Regla permanente (Receta):**
  1. `Balon3D._controlar_rodadura_y_velocidad()` aplica rodadura bietápica solo mientras `_en_pase_hueco` sigue activo (limpiándolo ante impactos con postes, red, jugadores, arquero o barrera): conserva velocidad tensa de salida durante el primer `46%` del eje `_pos_origen_hueco → _punto_objetivo_hueco` y desacelera analíticamente hasta `_vel_asentamiento_hueco` (clamped `2.4..5.4 m/s`, por debajo del sprint del receptor) en la segunda mitad, sin alterar los exports base de parqué ni `calcular_impulso_rodado()`.
  2. `Jugador3D._buscar_mejor_receptor_hueco()` evalúa similitud proyectada al espacio futuro (con bono normalizado de profundidad acotado a `[0.0, 0.55]` para no eclipsar la dirección del joystick) y `_calcular_mejor_punto_hueco_conos()` proyecta el rayo del joystick desde `origen` en pista `40×20 m` comparando tiempos de llegada contra defensores y arquero rival (`±16.8 × ±8.5 m`). Si `companero == null`, `ejecutar_pase_hueco()` lanza el balón al espacio manual en lugar de revertir a pase raso al pie.
  3. `Jugador3D.tomar_posesion()` preserva la zancada previa (`vel_previa_xz`) y sprint táctil (`_usuario_mantiene_sprint_activo()`) al controlar un pase al hueco; `_procesar_carrera_al_espacio()` converge al punto vivo de intercepción cuando el balón se asienta; `esta_recibiendo_pase_propio()` cubre `_en_pase_hueco` también tras `liberar_cucharita()`; y `TouchControls._finalizar_toque_hueco()` restaura indicadores visuales y abre la ventana de flick *Pase y corre*. Preservar siempre la redirección en `DOBLE_PENALTI` y `registrar_liberacion_manos_portero()`.

---

## [2026-12-19] Fix de CI GitHub Actions Android APK (`sdkmanager` fuera de `PATH`, `sudo install`, `printf` y Godot `4.8-stable`)
- **Fecha:** `2026-12-19`
- **Archivo(s) afectado(s):** `.github/workflows/build_android_apk.yml`
- **Causa raíz / Contexto:**
  1. En los runners `ubuntu-latest` (`ubuntu-24.04`), el Android SDK preinstalado en `$ANDROID_HOME/cmdline-tools/latest/bin` ya no está en el `PATH` por defecto, por lo que `sdkmanager` fallaba en el paso 3 con `command not found` (ocultado en la línea `--licenses` por `|| true`). Además, pasar `"cmdline-tools;latest"` a `sdkmanager` puede sobreescribirse a sí mismo.
  2. Había errores latentes en pasos posteriores: `mv ... /usr/local/bin/godot` sin `sudo` falla por permisos en `ubuntu-24.04`, `cat <<EOF` indentado dentro del bucle `for` rompe el heredoc de `bash`, `FALLBACK_TAG` no filtraba releases `prerelease == false`, `GODOT_ANDROID_KEYSTORE_DEBUG_PATH` estaba hardcodeado a `/home/runner/...`, y `GODOT_VERSION_DEFAULT` apuntaba a `4.7.2-stable` en lugar de `4.8-stable`.
- **Regla permanente:**
  1. Localizar explícitamente `sdkmanager` bajo `$ANDROID_SDK_DIR/cmdline-tools` (añadiendo su directorio a `$GITHUB_PATH`), invocarlo con `--sdk_root="$ANDROID_SDK_DIR"`, evitar instalar `"cmdline-tools;latest"` sobre sí mismo y verificar `apksigner`.
  2. Instalar el binario de Godot en `/usr/local/bin/godot` con `sudo install -m 0755`, generar `editor_settings-*.tres` usando `printf` (sin heredoc indentado), exportar `GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$HOME/.android/debug.keystore"` en tiempo de ejecución, filtrar `prerelease == false` en `FALLBACK_TAG` y mantener `GODOT_VERSION_DEFAULT` alineado con la versión estable del proyecto (`4.8-stable`).
