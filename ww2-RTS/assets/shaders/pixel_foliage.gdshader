shader_type spatial;
// Feiner Pixel-Look für Laub, Nadeln, Büsche und Gräser: beidseitig sichtbar,
// schwingt im Wind und franst am Rand in einzelne Pixel aus.
// Alles Weitere steht in pixel_surface.gdshaderinc.
render_mode cull_disabled;

#define FOLIAGE
#include "res://assets/shaders/pixel_surface.gdshaderinc"
