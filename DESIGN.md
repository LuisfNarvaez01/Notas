# Hilva Design System

## Direction
Editorial técnico refinado: superficies limpias con contraste nítido, jerarquía tipográfica clara con `Manrope`, acento índigo/cobalto evolucionado, bordes `1px` en lugar de sombras pesadas, sin emojis y sin etiquetas sobre encabezados. Temas claro y oscuro diseñados como esquemas de primera clase.

## Color Palette

### Light (`Brightness.light`)
| Token | Hex | Role |
|---|---|---|
| `canvas` | `#F6F7FB` | Fondo principal |
| `card` | `#FFFFFF` | Tarjetas de notas, editor y controles elevados |
| `sidebar` | `#EFF2F8` | Navegación lateral (escritorio) |
| `surfaceAlt` | `#E6EBF4` | Fondos secundarios, pills y botones tonales |
| `primary` | `#3B55D9` | Acción primaria, foco y acento de marca |
| `primaryContainer` | `#E3E8FF` | Selección activa y chips seleccionados |
| `onSurface` | `#111827` | Texto principal |
| `onSurfaceVariant` | `#4B5568` | Texto secundario y metadatos |
| `border` | `#DCE2EE` | Bordes `1px` y divisores |

### Dark (`Brightness.dark`)
| Token | Hex | Role |
|---|---|---|
| `canvas` | `#0E131D` | Fondo principal |
| `card` | `#151C2A` | Tarjetas de notas, editor y controles elevados |
| `sidebar` | `#121825` | Navegación lateral (escritorio) |
| `surfaceAlt` | `#1C2537` | Fondos secundarios, pills y botones tonales |
| `primary` | `#7C96FF` | Acción primaria, foco y acento de marca |
| `primaryContainer` | `#212E59` | Selección activa y chips seleccionados |
| `onSurface` | `#F1F5F9` | Texto principal |
| `onSurfaceVariant` | `#94A3B8` | Texto secundario y metadatos |
| `border` | `#263147` | Bordes `1px` y divisores |

## Semantic Status Tokens
- `Capturada`: azul/índigo neutro (reciente en bandeja).
- `Por aclarar`: ámbar cálido legible en ambos modos.
- `Lista`: verde esmeralda contenido (lista para trabajar o copiar prompt).
- `En desarrollo`: cian/azul técnico.
- `Resuelta`: verde suave atenuado (fuera de bandeja activa).
- `Archivada`: gris pizarra neutro (fuera de bandeja activa).

## Typography (`Manrope`)
- Títulos de sección (`headlineSmall`): `22sp`, `FontWeight.w800`, `letterSpacing: -0.6`.
- Títulos de tarjeta (`titleMedium`): `15sp`, `FontWeight.w700`, `height: 1.35`.
- Cuerpo (`bodyMedium`): `14sp`, `height: 1.5`.
- Metadatos y subtítulos (`bodySmall` / `labelSmall`): `12sp` / `11sp` usando `onSurfaceVariant` (nunca gris genérico sin contraste).

## Radii, Spacing & Borders
- Tarjetas y compositor expandido: `16px` radio, borde `1px` `border`, sin elevación artificial.
- Controles de entrada y botones principales: `12px` radio.
- Pills y chips de estado/filtro: `999px` (pill) o `10px`.
- Áreas táctiles mínimas: `44x44dp` en controles interactivos.
- Separación de secciones mayor arriba que abajo.

## Hierarchy & Button Placement
- Una única acción primaria `FilledButton` por vista o flujo (`Guardar`, `Copiar prompt`, `Integrar respuestas con IA`).
- Acciones secundarias con `OutlinedButton` o `FilledButton.tonal` / chips limpios.
- Acciones destructivas o de cierre atenuadas (`TextButton` con color semántico de error solo tras confirmación).
- El compositor permanece colapsado (`~52px`) hasta que el usuario interactúa, reservando `>75%` del alto visible para las notas.

## Motion
- Respetar siempre `MediaQuery.disableAnimationsOf(context)`.
- Animación de entrada única al abrir la app: trazado del hilo de `HilvaMark` (`360ms`, `Curves.easeOutCubic`) seguido de fade (`220ms`).
- Transiciones locales rápidas y discretas (`160ms–200ms` para expansión del compositor, hover/selección y cambio de pestañas).
