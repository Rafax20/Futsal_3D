# AGENTS.md — Manual de Operaciones Obligatorio del Agente

Este documento define las directivas operativas obligatorias para cualquier agente de codificación que trabaje en el proyecto **Futsal 3D** (Godot 4.x / GDScript 2.0).

> **REGLA OBLIGATORIA DE MEMORIA CONTINUA (ESTA SESIÓN Y FUTUROS CHATS):**
> Cada vez que resuelvas un bug complejo o implementes una mecánica nueva, **debes actualizar automáticamente** `.agent/memoria/aprendizajes.md` (y la sección de recetas de este `AGENTS.md` si consolida arquitectura clave) con la **"receta técnica"** correspondiente **antes de dar por cerrada la tarea**.

---

## 1. Protocolo de Lectura Previa (Obligatorio)

Antes de proponer, editar o ejecutar cualquier modificación de código, **lee siempre** en este orden:

1. `AGENTS.md` (este manual de operaciones).
2. `.agent/context/arquitectura_base.md` (constantes globales, dimensiones de pista, renderizador y física base).
3. `.agent/memoria/aprendizajes.md` (registro histórico de bugs resueltos, regresiones evitadas y decisiones del usuario).
4. La skill relevante dentro de `.agent/skills/` (por defecto `.agent/skills/godot4-futsal/SKILL.md` y cualquier otra skill específica aplicable a la tarea).
5. Si existe una especificación técnica asociada en `.agent/specs/`, síguela de forma literal y quirúrgica.

---

## 2. Reglas Estrictas de Intervención y Consulta

1. **Cero suposiciones ante ambigüedad:**
   - Si falta un dato de diseño, una coordenada espacial, un umbral físico o una regla de negocio/reglamentaria (FIFA/IFAB Futsal), **pregunta al usuario antes de inventar o asumir valores**.

2. **Edición quirúrgica y alcance acotado:**
   - **Prohibido** modificar sistemas no solicitados, alterar mecánicas colaterales que ya funcionan o reescribir scripts completos desde cero cuando solo se pidió un ajuste puntual.
   - Respeta todos los nombres públicos, señales (`signal`), enumeraciones (`enum`), grupos de escena y contratos existentes entre nodos.
   - Mantén **tipado estático estricto** en GDScript 2.0 en todas las variables locales, propiedades, parámetros y valores de retorno (`var velocidad: float = 8.0`, `func calcular(...) -> Vector3:`).

3. **Validación post-edición:**
   - Verifica siempre que no queden errores de sintaxis ni advertencias de tipado estático tras aplicar los cambios.

---

## 3. Gestión de Memoria Continua (`.agent/memoria/aprendizajes.md`)

- Cada vez que resuelvas un **bug complejo**, identifiques una interacción sutil entre sistemas o recibas una corrección explícita del usuario (ej. *"aplica esto siempre"*, *"no vuelvas a tocar X"*), **registra automáticamente la lección** al final de `.agent/memoria/aprendizajes.md`.
- Formato obligatorio de cada entrada:
  - **Fecha:** `YYYY-MM-DD`
  - **Archivo(s) afectado(s):** Ruta relativa (ej. `scripts/Balon3D.gd`)
  - **Causa raíz / Contexto:** Qué fallaba o qué restricción se descubrió.
  - **Regla permanente:** Qué hacer y qué evitar en futuras intervenciones.

---

## 4. Creación y Evolución de Skills (`.agent/skills/`)

- Cuando se consolide un **flujo repetitivo nuevo** en el proyecto (por ejemplo: animación procedural de esqueleto `Skeleton3D`, controles e interfaz táctil móvil, shaders en GLES3/Compatibility, jugadas a balón parado o IA táctica), crea una nueva subcarpeta en:
  `.agent/skills/<nombre-skill>/SKILL.md`
- Cada `SKILL.md` debe incluir:
  - Frontmatter YAML con `name` y `description`.
  - Reglas arquitectónicas y restricciones técnicas del subsistema.
  - Procedimiento exacto paso a paso y convenciones de código para reproducir el flujo sin regresiones.
- Mantén intactas las skills existentes salvo que el usuario solicite explícitamente actualizarlas.

---

## 5. Estructura del Sistema Agéntico en el Repositorio

```text
/
├── AGENTS.md                                      # Manual de operaciones obligatorio
└── .agent/
    ├── context/
    │   └── arquitectura_base.md                   # Constantes de cancha, motor, física y tipado
    ├── memoria/
    │   └── aprendizajes.md                        # Lecciones aprendidas y prevención de regresiones
    ├── skills/
    │   └── godot4-futsal/
    │       └── SKILL.md                           # Reglas base de escenas 3D, GLES3 y GDScript 2.0
    └── specs/
        └── spec_*.md                              # Especificaciones técnicas quirúrgicas por tarea
```

---

## 6. Recetas Técnicas Consolidadas (Resumen Rápido)

1. **Gamepad y Nintendo Switch Pro Controller (`scripts/ui/TouchControls.gd`, `scripts/Jugador3D.gd`, `scripts/ui/HUDPartido.gd`):**
   - Detección automática vía `Input.get_joy_name(dev)` en `_actualizar_tipo_mando_conectado()` (`modo_mando_nintendo = true` para Switch/Nintendo/Pro Controller/Joy-Con, asignando letras físicas: `JOY_BUTTON_B`=Pase, `JOY_BUTTON_A`=Tiro, `JOY_BUTTON_Y`=Corto/Elevado, `JOY_BUTTON_X`=Hueco).
   - Botones procesados por eventos en `_input()` (`_procesar_evento_boton_gamepad`), sticks/D-Pad/triggers en `_procesar_input_gamepad(delta)` y respaldo directo en `Jugador3D._obtener_input_direccion_usuario()` / `_procesar_input_jugador()`.
   - Retroalimentación visual en pantalla mediante `_animar_boton_presionado()` (`scale = Vector2(0.88, 0.88)` + `modulate`), no con `set_pressed_no_signal()`.
2. **Física del Balón sobre Parqué (`scripts/Balon3D.gd`):**
   - `RigidBody3D` (`masa_balon = 0.43`, `radio_balon = 0.143`, `friccion_suelo = 0.08`, `amortiguacion_lineal = 0.035`, `desaceleracion_rodadura = 0.18`, `velocidad_maxima = 42.0`).
   - `calcular_impulso_rodado()` devuelve el impulso ya multiplicado por `masa_balon`; en `liberar_pase_raso()` y `liberar_al_hueco()` mantener `linear_damp = 0.08` y `angular_damp = 0.8` después de `liberar()`.
3. **Poses del Arquero e Inercia (`scripts/Jugador3D.gd`):**
   - `PoseArquero` incluye `GUARDIA_BAJA`, `ESTIRADA_ALTA`, `LA_CRUZ`, `DESPLIEGUE_L`, `CAIDA_LATERAL` e `INCORPORACION_SUELO` como fase intermedia antes de reincorporarse a `GUARDIA_BAJA`.
   - Prioridad 1 de `_corriendo_al_espacio` sobre `receptor_destino` en pases al hueco (`ejecutar_pase_hueco()` deja `receptor_destino = null`).
4. **Faltas, Árbitro y Reloj Acelerado (`scripts/core/GestorPartido.gd`, `scripts/core/GameManager.gd`):**
   - Postergar `_procesar_expulsion()` hasta `_finalizar_cinematica_y_pasar_a_pre_pitazo()` para no perder al infractor en cámara durante la cinemática arbitral.
   - Reloj acelerado configurable desde `GameManager.duracion_partido_minutos_reales` (`@export_range(2.0, 12.0, 1.0)`).
5. **Tiro Libre Cinemático estilo eFootball (`scripts/CamaraTransmision.gd`, `scripts/Balon3D.gd`, `scripts/Jugador3D.gd`, `scripts/EntrenamientoTiroLibre.gd`, `scripts/ui/TouchControls.gd`, `scenes/EntrenamientoTiroLibre.tscn`, `scenes/Jugador3D.tscn`, `shaders/jugador_midpoly.gdshader`):**
   - Cámara OTS centrada en balón (`offset_lateral_tl = 0.0`, `distancia_detras_tl = 5.55`, `altura_tl = 1.85`, `fov_tiro_libre = 46.0`) con lanzador diagonal (`-1.62 m` atrás, `-1.12 m` lateral), control vertical/pitch en zona izquierda (`ajustar_altura_tiro_libre()` / `obtener_factor_altura_tl()`), *dolly-in* en carrera (`actualizar_dolly_carrera_tl()`) y retención OTS durante todo el vuelo (`1.18 s`) antes de cortar (`0.26 s`) a `BROADCAST`.
   - Física *Folha Seca* (`aceleracion_folha_seca = 9.2`) + alineación con `camara.obtener_direccion_apuntado_tl()`, compensación analítica de curva Magnus y `Swipe & Hold` reversible en zona derecha unificado en `_evaluar_balistica_swipe_tl()` / `_evaluar_balistica_swipe_tl_partido()` con cinta balística 3D cian proyectada desde el balón.
   - Pausa (`0.22 s`) + carrera diagonal cuadrática (`0.72 s` OTS / `0.62 s` táctica), `inclinacion_golpeo_tl` (`26°`) + *follow-through* desacelerado (`0.45 s`), salto reactivo de barrera (`iniciar_salto_barrera()`), `LabelDorsal` en `+Z`, filtro en `jugador_midpoly.gdshader` (`id_zona_malla == 3 && zona == 3`), `TouchControls` con `MOUSE_FILTER_IGNORE` debajo en orden Z y `ContenedorBotonesAux` arriba a la derecha con columna vertical cian variable y barra de potencia bajo el balón.
6. **Pases, Primer Toque, Guías 2D en Cancha y Entrenamiento Ofensivo/Práctica (`scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`, `scripts/Balon3D.gd`, `scripts/Cancha3D.gd`, `scripts/core/GameManager.gd`, `scripts/core/GestorPartido.gd`, `scripts/ui/HUDPartido.gd`, `scripts/ui/MenuEntrenamiento.gd`):**
   - `esta_recibiendo_pase_propio()` + buffer `_buffer_accion_primer_toque` consumido en `tomar_posesion(balon)` para pre-cargar pases, huecos y tiros de primera sin cambiar de jugador ni barrer al aire; conducción adaptativa (`0.58 m` trote, `0.90 m` sprint abierto, `0.55 m` borde).
   - Anillo esbelto `IndicadorControl` únicamente en el jugador controlado en tono gris plata traslúcido (`Color(0.86, 0.89, 0.90, 0.68)`, violeta en *Match-up* / wind-up *Impresionante*), `CuerpoFlecha` oculto (`visible = false`) y `PuntaFlecha` compacta girando 360° libremente según joystick sin enganche a compañeros; asistencia de pase en cono frontal (`similitud_angulo >= 0.40`, `null` en `es_controlado` fuera de cono) sin devolver `fallback_campo` trasero.
   - En `TouchControls._draw()`, barra `76×6 px` durante la carga (sin líneas enganchadas) y trazos esbeltos gris plata traslúcido `#dae2e4` (`Color(0.855, 0.886, 0.894, 0.38)`) solo tras soltar: 1 riel fino en `PASE` (`2.4 px`) y `TIRO` (`2.6 px`), doble riel paralelo fino en `HUECO` (`1.9 px` c/u), sin puntas de flecha; `Balon3D.soltar_posesion()`, detección redundante de banda en `Cancha3D` + `GestorPartido` y clamp Z simétrico `[-11.2, 11.2]` para evitar bloqueos en `ENTRENAMIENTO_OFENSIVO`.
   - Modos reutilizando `Cancha3D.tscn` mediante `GameManager.ModoJuego` (`ENTRENAMIENTO_OFENSIVO` 5 vs Arquero con reinicio automático y `PARTIDO_PRACTICA` 5v5 libre).
7. **Mecánicas táctiles eFootball en juego abierto (`scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`):**
   - `btn_tiro`, `btn_pase`, `btn_hueco` y `btn_sprint` procesados unificados vía `TouchControls._input()` (`_conectar_botones_respaldo()` vacío) con flick horizontal `◀/▶` para variantes `IMPRESIONANTE` (barra y guías violeta + wind-up cancelable en `TIRO` vía `PASE` o corte brusco `< 0.18` dot hacia `ejecutar_finta_tiro()`) y `▲` en `HUECO` para `TipoHueco.FILTRADO_ELEVADO`.
   - Defensa (`ModoHUD.DEFENSA`): `CAMBIAR` direccional por swipe, `APRETAR` (*Match-up* con anillo `_mat_anillo_apretar` violeta y postura *Jockey* ágil), `ENTRADA` limpia de pie (`ejecutar_entrada_pie()`) vs `▼ BARRIDA` (`ejecutar_barrida()`), y `▲`/`▼` en `Botón Sprint` para pedir/cancelar `2° DEF`; más `ejecutar_toque_certero()` y `ejecutar_parada_rapida()`.
8. **Tiros de esquina simétricos, jugadas de pizarra y entrenamiento (`scripts/CamaraTransmision.gd`, `scripts/ui/TouchControls.gd`, `scripts/Jugador3D.gd`, `scripts/core/GestorPartido.gd`, `scripts/EntrenamientoCorner.gd`, `scenes/EntrenamientoCorner.tscn`, `scripts/core/GameManager.gd`):**
   - `CamaraTransmision` incorpora `ModoCamara.TRANSICION_CORNER` / `CORNER` simétrico con corte a `BROADCAST` (`0.22 s` tras `0.14 s` del golpeo) y toggle con vista táctica vía `_vista_tactica_corner` y `_asegurar_botones_aux_corner()` (`ModoHUD.CORNER = 5`, protegido por `_es_posicion_en_ui_corner()`).
   - `TouchControls.evaluar_balistica_swipe_corner()` calcula trayectoria desde `u_frente` (`obtener_direccion_apuntado_tl()`) y `u_lat_cam` (`camara.global_transform.basis.x` en XZ) para ambos banderines (`(±19.55, 0.143, ±9.55)`), proyectando cinta cian y diana `><` (`_dibujar_diana_caida_corner_2d()`).
   - `Jugador3D` amplía `_en_posicion_saque` a `[-21.3, 21.3] × [-11.9, 11.5]` y permite volea/cabeza de primera hasta `y <= 1.82` vía `_puede_rematar_aereo_primer_toque()`; `GestorPartido` gestiona `RutinaCorner` (`SEGUNDO_PALO`, `VOLEA_EXTERIOR`, `BLOQUEO_PRIMER_PALO`) y `alternar_corner_corto()`; `EntrenamientoCorner.tscn`/`.gd` ofrece práctica izquierda/derecha desde `MenuEntrenamiento` (`TarjetaCorner`).
9. **Penales (Pateador y Arquero) y Doble Penalti (`scripts/CamaraTransmision.gd`, `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`, `scripts/core/GestorPartido.gd`, `scripts/EntrenamientoPenales.gd`, `scenes/EntrenamientoPenales.tscn`, `scripts/core/GameManager.gd`):**
   - `CamaraTransmision` incorpora `ModoCamara.TRANSICION_PENAL` / `PENAL` centrado detrás del punto (`distancia_detras_penal = 4.85`, `altura_penal = 1.68`, `fov_penal = 44.0`) y `notificar_impacto_penal()` tanto en pateador como en arquero.
   - `Jugador3D` agrega `en_duelo_penal_arquero`, `configurar_guardia_penal_arquero()`, `ejecutar_estirada_penal()` (proyección anatómica sobre `-global_transform.basis.x`), transición de `ESTIRADA_ALTA` hacia `INCORPORACION_SUELO` y clamp frontal `±14.85 m` para Doble Penalti.
   - `TouchControls` exporta `evaluar_balistica_swipe_penal()`, `dibujar_haz_penal_2d()` (`#20E8C8`) y `evaluar_swipe_arquero_penal()` compartidas por `ModoHUD.PENAL_LANZADOR = 6` / `PENAL_PORTERO = 7` (`GestorPartido.EstadoPartido.TIRO_PENAL`) y `EntrenamientoPenales.tscn`/`.gd` (`6 m` y `10 m`), enlazado en `TarjetaPenales`.
10. **Portería Oficial FIFA Futsal y Shaders GLES3 (`scenes/Porteria3D.tscn`, `scripts/Porteria3D.gd`, `shaders/porteria_franjas.gdshader`, `shaders/red_futsal.gdshader`, `scripts/Balon3D.gd`, `scripts/Cancha3D.gd`, `scripts/Jugador3D.gd`):**
   - Arco interior oficial `3.00 × 2.00 m` con validación única vía `Porteria3D.esta_dentro_marco_gol(pos_y, pos_z)`; `MarcoPostes` solo con 3 colisionadores frontales (`Z = ±1.54`, `Y = 2.04`) y `RedColision` detrás (`bounce = 0.04`).
   - En `.gdshader` usar GLSL puro sin anotaciones `: float`/`: vec`; postes bicolor en franjas `20 cm` vía `instance uniform int eje_franja`, soportes en `"D"` (`0.80 m` sup / `1.00 m` suelo) visuales sin colisión y red `10×10 cm` traslúcida.
11. **Penales en 6 Zonas Lineales, Fatiga Real y Achique en *La Cruz* (`scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`, `scripts/EntrenamientoPenales.gd`, `scenes/EntrenamientoPenales.tscn`, `scripts/core/GestorPartido.gd`):**
   - `evaluar_balistica_swipe_penal(..., aplicar_dispersion_real)` en línea recta sin comba mapeada a 6 zonas con cinta plana `#16E0AF` desvanecida a la punta; dispersión basada en `finalizacion`, `balon_parado`, `resistencia` y `estamina_actual` al soltar + `BotonEstadoFisico` de prueba.
   - Guía blanca `◄──►` (`dibujar_guia_arquero_penal_2d()`) bajo el arquero y `ejecutar_estirada_penal(..., y_tiro_real)` con avance frontal de achique (`<= 1.08 m` desde `_x_guardia_penal_base`) en `DESPLIEGUE_L` / `LA_CRUZ` / `ESTIRADA_ALTA`.
12. **Córners estilo Volta FC 26 e IA Táctica 5v5 (`scripts/CamaraTransmision.gd`, `scripts/ui/TouchControls.gd`, `scripts/EntrenamientoCorner.gd`, `scenes/EntrenamientoCorner.tscn`, `scripts/core/GestorPartido.gd`, `scripts/Jugador3D.gd`):**
   - `SAQUE_ESQUINA` y `EntrenamientoCorner` permanecen en cámara `BROADCAST` con diana amarilla móvil en piso (`_dibujar_diana_volta_piso_2d()`), pase raso en `PASE` y bombeado parabólico con `PASE ▲` / `HUECO ▲` hacia la retícula, junto a jugadas `VOLEA_EXTERIOR`, `BLOQUEO_PRIMER_PALO` y `SEGUNDO_PALO`.
   - IA 5v5 en `Jugador3D` con bloque compacto (`7.5–9.0 m`) y cierre de lado débil, `Sombra de Pase` (`52%`), jockey interior y permuta automática ante jugador superado (`+3.2`), apoyos ante presión del portador y apertura fuera de sombras defensivas.
13. **Fix de Tiro Libre en vivo, Red Dinámica GLES3 e Interfaz eFootball (`scripts/EntrenamientoTiroLibre.gd`, `scenes/Porteria3D.tscn`, `shaders/red_futsal.gdshader`, `scripts/Porteria3D.gd`, `scenes/ui/TouchControls.tscn`, `scenes/ui/HUDPartido.tscn`, `scripts/ui/TouchControls.gd`, `scenes/EntrenamientoTiroLibre.tscn`):**
    - `EntrenamientoTiroLibre` conecta `PorteriaIzquierda/GoalTrigger`, detecta contraataques/despejes (`pos_b.x <= -19.95` o `< -2.5`), limita `TIEMPO_MAX_LIVE_PLAY_S = 9.0` y oculta carteles a los `2.2 s`; `Porteria3D` + `red_futsal.gdshader` animan bolsa y onda de red en impactos.
    - `TouchControls.tscn` y `HUDPartido.tscn` alineados en arco eFootball (`Disparo`, `Pase pr.`, `Pase`, `Esprintar`), tarjetas blancas de Tiro Libre (`Elegir lanzador`, `Cambio de posición`, `Cambiar vista`, botón `Confirmar   >`) sincronizadas en entrenamiento y partido.
14. **Reglamento FIFA Futsal de Tiros Libres y Portero (`scripts/Balon3D.gd`, `scripts/visual/FiguraArbitro3D.gd`, `scripts/Portero.gd`, `scripts/core/GestorPartido.gd`, `scripts/Jugador3D.gd`):**
    - Señal `infraccion_doble_toque_saque`, detección de 5 faltas de portero (`4 s` en campo propio, cesión manos, saque de banda manos, doble contacto manual, 2° toque en campo propio sin rival) y obstrucción al saque sin sumar faltas acumulables (`registrar_falta_indirecta()`).
    - Colocación radial al arco de 6m (`esta_dentro_area_6m()`, `calcular_punto_arco_6m_mas_cercano()`), brazo erguido arbitral (`aparecer_senal_tiro_indirecto()`), córner por autogol directo de saque, y en `DOBLE_PENALTI` prohibición de pase más amarilla/repetición si el portero achica `< 4.92 m`.
15. **Mecánicas de Futsal Vivo — Pase y Corre, Quiebre y Pisadas (`scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`):**
    - Flick pre/post-pase (`0.32 s`) o `LB + Pase` dispara *Pared* recta o *Pase y carrera (Quiebre)* curvo a espalda ciega manteniendo cursor `▽`; en regate/recepción soporta *Toque certero*, *La Croqueta*, *Pisada y recorte*, *Pisada de control* (con pose procedural `_t_pose_pisada_suela` y pre-carga), *Drible en una baldosa* (`0.38 m` / `1.38×` giro) y *Amago de dejar correr*.
16. **Pase al Hueco estilo eFootball (`scripts/Balon3D.gd`, `scripts/Jugador3D.gd`, `scripts/ui/TouchControls.gd`):**
    - `Balon3D.liberar_al_hueco()` + `_controlar_rodadura_y_velocidad()` aplican perfil bietápico (salida tensa en el primer `46%` del recorrido y desaceleración analítica hacia `_vel_asentamiento_hueco` `2.4..5.4 m/s`, por debajo del sprint receptor, cancelándose en impactos).
    - `Jugador3D._buscar_mejor_receptor_hueco()` + `_calcular_mejor_punto_hueco_conos()` proyectan el espacio por rayo desde `origen` en pista `40×20 m`, unifican `p_destino_real` entre previsualización, corredor y HUD, mantienen zancada/sprint al recibir en `tomar_posesion()`, habilitan espacio manual si `companero == null` y preservan `DOBLE_PENALTI` y `registrar_liberacion_manos_portero()`.
    - `TouchControls._finalizar_toque_hueco()` abre ventana pre/post-pase de *Pase y corre / Quiebre* y restablece `_resaltar_indicadores_swipe_hueco(TipoHueco.FILTRADO_RASO)`.
