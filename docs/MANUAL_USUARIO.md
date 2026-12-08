# Manual de uso del Panel de Inventario

El panel muestra en tiempo real cómo va el inventario: qué falta por contar, dónde están las diferencias importantes y a qué pasillos conviene mandar a los equipos.

**Cómo abrirlo:** en cualquier navegador de la red, entra en la dirección que te haya dado Sistemas (por ejemplo `http://servidor:5000`). No hay que instalar nada.

Los datos se **actualizan solos cada 30 segundos**. En la barra lateral ves la hora de la última actualización y la cuenta atrás. El botón **Refrescar ahora** fuerza una actualización inmediata.

En la barra lateral hay dos vistas: **Resumen** y **Mapa del almacén**. El número naranja junto a "Mapa del almacén" son las ubicaciones que quedan por contar.

---

## Vista Resumen

### Indicadores

- **Avance del inventario**: porcentaje de ubicaciones previstas que ya tienen algo contado.
- **Ubicaciones pendientes**: ubicaciones previstas en las que todavía no se ha contado nada.
- **Líneas con gran diferencia**: líneas contadas cuya cantidad se aleja del stock original más de lo que marca el umbral. La tarjeta se pone roja si hay alguna.

### Grandes diferencias

Tabla con las líneas que hay que revisar. Por defecto salen primero las más desviadas.

| Columna | Significado |
|---|---|
| Stock orig. | Lo que decía el sistema antes de contar |
| Inventario | Lo que se ha contado |
| Dif. | Contado − stock (negativo = falta, positivo = sobra) |
| Desv. % | La diferencia en porcentaje sobre el stock. **∞** si no había stock previo |
| Tipo | **Falta**, **Sobra** o **Sin stock previo** (aparece mercancía donde el sistema no tenía nada) |

**Controles:**

- **Umbral ±%**: a partir de qué porcentaje una diferencia se considera grande (por defecto 20 %).
- **Mín. uds.**: diferencia mínima en unidades para que salga en la tabla. Evita que, por ejemplo, 1 unidad de menos sobre un stock de 2 (un 50 %) aparezca como alarma. Súbelo si salen demasiadas líneas pequeñas.
- **Buscador**: filtra por ubicación o artículo.
- **Ubicaciones**: abre un panel para elegir qué ubicaciones ver y cuáles quitar de la tabla:
  - **Pasillos**: cada pulsación cambia el estado del pasillo:
    - 1.ª pulsación: **ver solo ese pasillo** (fondo oscuro). Se pueden marcar varios.
    - 2.ª pulsación: **quitarlo** (tachado en rojo).
    - 3.ª pulsación: vuelve a como estaba.

    *Sin pasillo* agrupa las ubicaciones que no están en el mapa (líneas, zonas especiales, bloqueadas).
  - **Ver solo estas ubicaciones**: códigos separados por comas o saltos de línea.
  - **Quitar estas ubicaciones**: lo mismo, pero para ocultarlas (por ejemplo `BLISTER, LINEA*`).
  - En los dos campos se puede escribir un código exacto, `01*` (todas las que empiezan por 01) o un rango `050010100-050200500` (desde-hasta).
  - **× junto a cada ubicación** de la tabla: la quita con un clic. Se añade sola a *Quitar estas ubicaciones*, y desde ahí se puede borrar para que vuelva a aparecer.
  - Todos los filtros se aplican a la vez. El botón muestra el resumen (por ejemplo *Ubicaciones · 1 pasillo + quita 3*), y **Quitar filtro** lo deja todo como al principio.
  - El filtro se recuerda en tu navegador y se aplica también al **Exportar CSV**. El indicador *Líneas con gran diferencia* de arriba sigue contando todas.
- **Exportar CSV**: descarga la tabla tal y como la ves (con filtros) para abrirla en Excel.
- Pulsa el título de cualquier columna para ordenar por ella. Una segunda pulsación invierte el orden.

El umbral y el mínimo de unidades se guardan en tu navegador y afectan también al mapa.

### No inventariadas

Lista de ubicaciones pendientes, agrupadas por pasillo. Las que no tienen posición en el mapa (ubicaciones bloqueadas o sin pasillo asignado) salen al final. Usa el buscador para localizar una ubicación concreta y **Exportar CSV** para imprimir la lista o repartirla entre los equipos. El CSV incluye pasillo, profundidad y altura.

---

## Vista Mapa del almacén

### Indicadores

- **Pasillos terminados**: pasillos sin ninguna ubicación pendiente, del total de pasillos con ubicaciones a inventariar.
- **Pasillo con más pendientes**: el que más trabajo acumula.
- **Ubicaciones pendientes**: las que quedan por contar en el plano.
- **Posiciones con gran diferencia**: celdas del plano con al menos una ubicación por encima del umbral.

### Planta por pasillos

Cada fila es un pasillo y cada celda una **profundidad** (una columna de estanterías, con todas sus alturas). A la derecha se ven las ubicaciones pendientes y el total del pasillo.

| Color | Significado |
|---|---|
| Verde | Todas sus ubicaciones están contadas sin diferencias importantes |
| Naranja | A medias: parte contada, parte pendiente |
| Rojo con punto blanco | Al menos una ubicación con gran diferencia: **revisar o recontar** |
| Gris | Pendiente: no se ha contado nada |
| Gris muy claro con borde | Fuera del inventario: ubicaciones que no entran en este recuento |

Pasa el ratón por una celda para ver el detalle. Con los botones de arriba a la derecha puedes resaltar **Solo pendientes** o **Solo diferencias**.

Las ubicaciones bloqueadas no aparecen en el plano.

### Dónde mandar equipos

Los pasillos ordenados de más a menos pendientes, con la barra de avance (verde contado, rojo con diferencias) y su estado: *Sin empezar*, *En curso* o *Terminado*. Pulsa un pasillo para verlo en el plano.

### Alzado

Al pulsar una celda del plano (o un pasillo), se ve esa columna de estanterías por alturas, con cada ubicación y su estado. En las contadas aparece cada artículo con *stock → contado (diferencia)*, y en rojo los que superan el umbral.

### Ubicaciones sin posición en el plano

Ubicaciones del inventario que no se pueden situar en el plano porque no tienen pasillo o profundidad en el maestro (líneas, zonas especiales…). Igualmente se cuentan y se ven con su color de estado.

---

## Preguntas frecuentes

**¿Cada cuánto se actualiza?** Cada 30 segundos, sin hacer nada. Lo que se cuenta en el terminal aparece en el siguiente refresco.

**Sale un aviso rojo "Error al cargar datos".** El panel no ha podido consultar la base de datos. Lo reintenta solo. Si se repite durante varios minutos, avisa a Sistemas.

**El mapa sale todo en gris claro.** Todavía no se han cargado las ubicaciones del inventario en el sistema. Avisa al responsable del inventario.

**¿Puedo cambiar algo desde el panel?** No. El panel solo muestra datos y no modifica nada en el sistema.
