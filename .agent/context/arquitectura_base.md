# Arquitectura Base del Proyecto — Futsal 3D

Este documento resume las constantes espaciales, físicas, de renderizado y de código que rigen el proyecto **Futsal 3D**. Todo cambio debe respetar estas invariantes.

---

## 1. Motor, Renderizador y Plataforma Objetivo

- **Motor:** Godot 4.x (compatible con Godot 4.3+).
- **Renderizador:** `Compatibility` (OpenGL ES 3.0 / GLES3), optimizado para dispositivos móviles Android.
- **Arquitectura de Escenas (`.tscn`):**
  - La jerarquía principal de nodos (`Node3D`, `StaticBody3D`, `CharacterBody3D`, `RigidBody3D`) se define en escenas `.tscn`.
  - Prohibido construir la estructura principal de la escena dinámicamente por código si puede declararse limpiamente en `.tscn`.
  - Batching de materiales: los jugadores del mismo equipo/rol comparten instancias de `ShaderMaterial` mediante `instance_shader_parameters` para minimizar Draw Calls en móvil.

---

## 2. Estándares de GDScript 2.0

- **Tipado estático estricto obligatorio:**
  - Todas las variables miembro, variables locales, constantes, parámetros de función y tipos de retorno deben tener tipo explícito:
    ```gdscript
    var distancia_segura: float = maxf(0.0, distancia)
    func calcular_impulso_rodado(distancia: float, vel_llegada: float = 4.5) -> float:
    ```
- **Anotaciones:**
  - `@export` / `@export_range` / `@export_group` para parámetros físicos, tácticos y de calibración.
  - `@onready` con cast explícito (`as TipoNodo`) para referencias a nodos hijos.

---

## 3. Dimensiones y Coordenadas de la Cancha 3D (Reglamento FIFA Futsal)

- **Dimensiones oficiales de la pista:** `40.0 m × 20.0 m` centrada en el origen `(0.0, 0.0, 0.0)`.
  - **Eje X (Longitud / Línea de banda):** de `-20.0 m` (arco local, izquierda) a `+20.0 m` (arco visitante, derecha).
  - **Eje Y (Altura):** nivel del parqué en `Y = 0.0 m`.
  - **Eje Z (Anchura / Línea de meta):** de `-10.0 m` (banda superior) a `+10.0 m` (banda inferior).
- **Porterías:**
  - Situadas en `X = -20.0 m` (Local) y `X = +20.0 m` (Visitante).
  - Marco interior reglamentario FIFA Futsal: anchura exacta `3.00 m` (`|Z| <= 1.50 m`, tolerancia `<= 1.52 m`) y altura `2.00 m` (`Y <= 2.00 m`, tolerancia `<= 2.02 m`), con postes cuadrados `8×8 cm`.
- **Áreas y distancias reglamentarias:**
  - Área penal a `6.0 m` de cada línea de meta (`|X| >= 14.0 m`).
  - Distancia reglamentaria de barrera en tiros libres: `5.0 m` (`distancia_barrera = 5.0`).
  - Sexta falta acumulada (`faltas_acumuladas >= 6`): tiro libre directo sin barrera (doble penalti a `10.0 m`).

---

## 4. Física del Balón Reglamentario Talla 4 (`scripts/Balon3D.gd`)

El balón es un `RigidBody3D` con colisión continua (`continuous_cd = true`) calibrado para simular el comportamiento pesado y de rápida rodadura sobre parqué de fútbol sala:

| Parámetro | Valor Base | Descripción |
|---|---:|---|
| `masa_balon` | `0.43 kg` | Masa reglamentaria FIFA Futsal Tamaño 4 (430 g). |
| `radio_balon` | `0.143 m` | Radio escalado anatómicamente al calzado para contacto en `Y = 0`. |
| `rebote_amortiguado` | `0.28` | Bajo rebote característico del balón de futsal con espuma interna. |
| `friccion_suelo` | `0.08` | Fricción del `PhysicsMaterial` para permitir deslizamiento fluido sobre parqué. |
| `amortiguacion_lineal` | `0.035` | `linear_damp` bajo para conservar velocidad en pases largos y al hueco. |
| `desaceleracion_rodadura` | `0.18 m/s²` | Desaceleración horizontal suave en XZ cuando rueda a ras de suelo (`Y < 0.36`). |
| `amortiguacion_giro` | `0.8` | `angular_damp` moderado para conservar el giro visual del balón. |
| `velocidad_maxima` | `42.0 m/s` | Tope físico (~150 km/h) contra efecto túnel. |
| `umbral_detencion` | `0.15 m/s` | Velocidad por debajo de la cual el balón se detiene por completo. |

### Reglas Físicas y Reglamentarias Clave en `Balon3D`
- **Pases rasos y al hueco:** Al liberar en pase raso o pase al hueco (`liberar_pase_raso`, `liberar_al_hueco`), se aplica `linear_damp = 0.08` y `angular_damp = 0.8`. El cálculo de impulso (`calcular_impulso_rodado`) invierte iterativamente la ecuación diferencial $\frac{dv}{dt} = -d\,v - a$.
- **Efecto Magnus y Cucharita:** Los tiros colocados y de trazo táctil (`liberar_con_efecto_magnus`, `liberar_tiro_libre_swipe`) aplican fuerza lateral con decaimiento exponencial $F_{\text{magnus}} \cdot e^{-\lambda t}$ sin invertir jamás el avance hacia portería; la "cucharita" (`liberar_cucharita`) aplica backspin regresivo sobre el eje local X de la cámara.
- **Reglas FIFA/IFAB:** Control de doble toque del sacador (`sacador_autorizado`, `ultimo_ejecutor_saque`, `toques_en_jugada`), prohibición de manos del portero en cesión intencional con el pie de un compañero (`es_cesion_pie_companero`), y validación de tiros libres indirectos (`es_tiro_indirecto`).
