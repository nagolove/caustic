// vim: fdm=marker
#pragma once

// Общий SDF-текст с обводкой: генерация атласа FreeType, шейдер и стиль.
// Толщина обводки задаётся долей em, чтобы не зависеть от spread атласа.

#include "raylib.h"
#include <stdbool.h>

#include <ft2build.h>
#include FT_FREETYPE_H

// Допустимый диапазон spread для FreeType SDF (ограничение модуля sdf)
enum { SDF_SPREAD_MIN = 2, SDF_SPREAD_MAX = 32 };

typedef struct SdfStyle {
	bool  outline_on;    // обводка включена
	Color outline_color; // цвет обводки
	float outline_em;    // толщина обводки, доля em
	int   sdf_spread;    // запас SDF вокруг контура, px атласа
} SdfStyle;

// Шейдер sdf.fs с локациями юниформов обводки.
typedef struct SdfShader {
	Shader sh;
	int    loc_outline_color, loc_outline_width;
} SdfShader;

// Растровый SDF-шрифт raylib плюс параметры, с которыми он запечён.
typedef struct SdfFont {
	Font  font;
	float em_px;  // размер em в px атласа
	int   spread; // spread, с которым генерировался атлас
	bool  loaded;
} SdfFont;

// FreeType с настроенным spread и открытым шрифтом.
typedef struct SdfFace {
	FT_Library     lib;
	FT_Face        face;
	// байты ttf, на которые ссылается face (см. koh_ft_face_open)
	unsigned char *data;
} SdfFace;

// {{{ Стиль

SdfStyle sdf_style_default(void);
// Единый стиль SDF-текста программы. TextFx хранит собственную копию.
SdfStyle *sdf_style_shared(void);
// Растёт при каждом изменении стиля через sdf_style_gui.
unsigned  sdf_style_version(void);
SdfStyle sdf_style_clamp(SdfStyle s);
// Толщина обводки в px атласа с em = em_px.
float    sdf_outline_px(const SdfStyle *s, float em_px);
// Значение uniform outlineWidth для атласа (em_px, spread).
float    sdf_outline_uniform(const SdfStyle *s, float em_px, int spread);
// Что поменял виджет. Изменения фиксируются по отпусканию контрола.
typedef enum SdfGuiResult {
	SDF_GUI_NONE,
	SDF_GUI_STYLE,
	SDF_GUI_SPREAD,
} SdfGuiResult;

// Виджет imgui; метки = имена полей.
SdfGuiResult sdf_style_gui(SdfStyle *s);
// igColorEdit4 поверх Color.
bool     igColorEditColor(const char *label, Color *c);

// }}}

// {{{ Шейдер

SdfShader sdf_shader_load(void);
void      sdf_shader_unload(SdfShader *sh);
// BeginShaderMode + юниформы обводки для атласа (em_px, spread).
void      sdf_shader_begin(
	const SdfShader *sh, const SdfStyle *s, float em_px, int spread
);

// }}}

// {{{ FreeType-генерация

// Открыть шрифт с заданным spread; размер выставляет вызывающий.
// false — ошибка (лог внутри).
bool  sdf_face_open(SdfFace *f, const char *ttf, int spread);
void  sdf_face_close(SdfFace *f);
// SDF текущего глифа слота (после FT_Load_Char) → RGBA, alpha = дистанция.
// false — глиф пустой или рендер не удался.
bool  sdf_slot_render(FT_GlyphSlot slot, Image *out);
// Шрифт raylib из кодпоинтов с упаковкой в общий атлас. Высота строки
// (ascender - descender) = px_height, как у raylib LoadFontData.
SdfFont sdf_font_load(
	const char *ttf, int px_height, const int *cps, int cps_num, int spread
);
void    sdf_font_unload(SdfFont *f);

// }}}
