// vim: fdm=marker
#include "koh_sdf_text.h"

#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include "koh_ft.h"       // koh_ft_face_open: шрифт из APK на Android
#include "koh_resource.h" // koh_shader_fix_version_alloc

#include FT_MODULE_H

#include <math.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Исходник SDF-шейдера обводки живёт в libcaustic (sdf.fs.h).
extern const char *fs_code_sdf;

// Внешний край обводки не должен доходить до края SDF (d = 0.5): там
// alpha атласа = 0 и шейдер начинает «зажигать» квад глифа.
static const float SDF_OUTLINE_MAX = 0.45f;
// Верх слайдера толщины обводки, доля em
static const float SDF_OUTLINE_EM_MAX = 0.15f;
// Зазор между глифами в атласе шрифта, px
enum { FONT_ATLAS_GAP = 2 };
// Минимальная ширина атласа шрифта, px
enum { FONT_ATLAS_MIN_W = 256 };

// {{{ Стиль

SdfStyle sdf_style_default(void) {
	return (SdfStyle){
		.outline_on    = true,
		.outline_color = { 0, 0, 0, 242 },
		.outline_em    = 0.027,
		.sdf_spread    = 16,
	};
}

static unsigned style_version = 0;

SdfStyle *sdf_style_shared(void) {
	static SdfStyle style;
	static bool ready = false;
	if (!ready) {
		style = sdf_style_default();
		ready = true;
	}
	return &style;
}

unsigned sdf_style_version(void) {
	return style_version;
}

SdfStyle sdf_style_clamp(SdfStyle s) {
	if (s.sdf_spread < SDF_SPREAD_MIN) s.sdf_spread = SDF_SPREAD_MIN;
	if (s.sdf_spread > SDF_SPREAD_MAX) s.sdf_spread = SDF_SPREAD_MAX;
	if (s.outline_em < 0.f) s.outline_em = 0.f;
	return s;
}

float sdf_outline_px(const SdfStyle *s, float em_px) {
	return s->outline_on ? s->outline_em * em_px : 0.f;
}

// FreeType SDF: 0..255 ↔ дистанция -spread..+spread px, т.е. в единицах
// шейдера (alpha - 0.5) 1 px = 1 / (2 * spread).
float sdf_outline_uniform(const SdfStyle *s, float em_px, int spread) {
	if (spread <= 0) return 0.f;
	float w = sdf_outline_px(s, em_px) / (2.f * spread);
	return w > SDF_OUTLINE_MAX ? SDF_OUTLINE_MAX : w;
}

bool igColorEditColor(const char *label, Color *c) {
	float col[4] = { c->r / 255.f, c->g / 255.f, c->b / 255.f, c->a / 255.f };
	if (!igColorEdit4(label, col, 0))
		return false;
	c->r = (unsigned char)(col[0] * 255.f);
	c->g = (unsigned char)(col[1] * 255.f);
	c->b = (unsigned char)(col[2] * 255.f);
	c->a = (unsigned char)(col[3] * 255.f);
	return true;
}

SdfGuiResult sdf_style_gui(SdfStyle *s) {
	SdfGuiResult res = SDF_GUI_NONE;

	if (igCheckbox("outline_on", &s->outline_on))
		res = SDF_GUI_STYLE;
	igColorEditColor("outline_color", &s->outline_color);
	if (igIsItemDeactivatedAfterEdit())
		res = SDF_GUI_STYLE;
	igSliderFloat(
		"outline_em", &s->outline_em, 0.f, SDF_OUTLINE_EM_MAX, "%.3f", 0
	);
	if (igIsItemDeactivatedAfterEdit())
		res = SDF_GUI_STYLE;
	igSliderInt(
		"sdf_spread", &s->sdf_spread, SDF_SPREAD_MIN, SDF_SPREAD_MAX, "%d", 0
	);
	if (igIsItemDeactivatedAfterEdit())
		res = SDF_GUI_SPREAD;

	*s = sdf_style_clamp(*s);
	if (res != SDF_GUI_NONE)
		style_version++;
	return res;
}

// }}}

// {{{ Шейдер

SdfShader sdf_shader_load(void) {
	SdfShader sh = {};
	char *fixed = koh_shader_fix_version_alloc(fs_code_sdf);
	sh.sh = LoadShaderFromMemory(NULL, fixed);
	free(fixed);
	sh.loc_outline_color = GetShaderLocation(sh.sh, "outlineColor");
	sh.loc_outline_width = GetShaderLocation(sh.sh, "outlineWidth");
	return sh;
}

void sdf_shader_unload(SdfShader *sh) {
	if (!sh || sh->sh.id == 0) return;
	UnloadShader(sh->sh);
	*sh = (SdfShader){};
}

void sdf_shader_begin(
	const SdfShader *sh, const SdfStyle *s, float em_px, int spread
) {
	const Color c = s->outline_color;
	float oc[4] = { c.r / 255.f, c.g / 255.f, c.b / 255.f, c.a / 255.f };
	float w = sdf_outline_uniform(s, em_px, spread);

	BeginShaderMode(sh->sh);
	SetShaderValue(sh->sh, sh->loc_outline_color, oc, SHADER_UNIFORM_VEC4);
	SetShaderValue(sh->sh, sh->loc_outline_width, &w, SHADER_UNIFORM_FLOAT);
}

// }}}

// {{{ FreeType-генерация

bool sdf_face_open(SdfFace *f, const char *ttf, int spread) {
	*f = (SdfFace){};
	if (FT_Init_FreeType(&f->lib)) {
		printf("sdf_face_open: FT_Init_FreeType failed\n");
		return false;
	}
	if (koh_ft_face_open(f->lib, ttf, &f->face, &f->data)) {
		printf("sdf_face_open: cannot open font '%s'\n", ttf);
		FT_Done_FreeType(f->lib);
		*f = (SdfFace){};
		return false;
	}
	FT_Int sp = spread;
	FT_Property_Set(f->lib, "sdf", "spread", &sp);
	return true;
}

void sdf_face_close(SdfFace *f) {
	koh_ft_face_close(f->face, f->data);
	if (f->lib) FT_Done_FreeType(f->lib);
	*f = (SdfFace){};
}

bool sdf_slot_render(FT_GlyphSlot slot, Image *out) {
	if (slot->outline.n_contours <= 0) return false;
	if (FT_Render_Glyph(slot, FT_RENDER_MODE_SDF)) return false;

	const FT_Bitmap *bm = &slot->bitmap;
	int w = (int)bm->width, h = (int)bm->rows;
	if (w <= 0 || h <= 0) return false;

	Color *px = malloc((size_t)w * h * sizeof(*px));
	for (int y = 0; y < h; y++) {
		const unsigned char *row = bm->buffer + (ptrdiff_t)y * bm->pitch;
		for (int x = 0; x < w; x++)
			px[y * w + x] = (Color){ 255, 255, 255, row[x] };
	}
	*out = (Image){
		.data = px, .width = w, .height = h, .mipmaps = 1,
		.format = PIXELFORMAT_UNCOMPRESSED_R8G8B8A8,
	};
	return true;
}

// Скопировать src в атлас (RGBA) в точку (x, y).
static void blit(Color *dst, int dst_w, const Image *src, int x, int y) {
	const Color *s = src->data;
	for (int row = 0; row < src->height; row++) {
		Color *d = dst + (ptrdiff_t)(y + row) * dst_w + x;
		memcpy(d, s + (ptrdiff_t)row * src->width, src->width * sizeof(*d));
	}
}

static int next_pow2(int v) {
	int p = 1;
	while (p < v) p <<= 1;
	return p;
}

SdfFont sdf_font_load(
	const char *ttf, int px_height, const int *cps, int cps_num, int spread
) {
	SdfFont res = {};
	SdfFace f;
	if (cps_num <= 0 || !sdf_face_open(&f, ttf, spread))
		return res;

	// Высота строки = ascender - descender, как stbtt_ScaleForPixelHeight
	FT_Size_RequestRec req = {
		.type   = FT_SIZE_REQUEST_TYPE_REAL_DIM,
		.height = (FT_Long)px_height * 64,
	};
	FT_Request_Size(f.face, &req);
	const FT_Size_Metrics *m = &f.face->size->metrics;
	float asc_px = m->ascender / 64.f;
	res.em_px = f.face->units_per_EM * (m->y_scale / 65536.f) / 64.f;
	res.spread = spread;

	GlyphInfo *glyphs = calloc(cps_num, sizeof(*glyphs));
	Rectangle *recs = calloc(cps_num, sizeof(*recs));
	Image *imgs = calloc(cps_num, sizeof(*imgs));

	// Проход 1: SDF каждого глифа и метрики в терминах raylib
	long area = 0;
	for (int i = 0; i < cps_num; i++) {
		glyphs[i].value = cps[i];
		if (FT_Load_Char(f.face, cps[i], FT_LOAD_NO_BITMAP)) continue;
		FT_GlyphSlot slot = f.face->glyph;
		glyphs[i].advanceX = (int)lroundf(slot->advance.x / 64.f);
		if (!sdf_slot_render(slot, &imgs[i])) continue;
		glyphs[i].offsetX = slot->bitmap_left;
		glyphs[i].offsetY = (int)lroundf(asc_px) - slot->bitmap_top;
		area += (long)(imgs[i].width + FONT_ATLAS_GAP) *
			(imgs[i].height + FONT_ATLAS_GAP);
	}
	sdf_face_close(&f);

	// Проход 2: полочная упаковка в атлас ширины ~ sqrt(площади)
	int aw = next_pow2((int)ceilf(sqrtf((float)area) * 1.1f));
	if (aw < FONT_ATLAS_MIN_W) aw = FONT_ATLAS_MIN_W;
	int x = FONT_ATLAS_GAP, y = FONT_ATLAS_GAP, shelf_h = 0;
	for (int i = 0; i < cps_num; i++) {
		if (!imgs[i].data) continue;
		if (x + imgs[i].width + FONT_ATLAS_GAP > aw) {
			x = FONT_ATLAS_GAP;
			y += shelf_h + FONT_ATLAS_GAP;
			shelf_h = 0;
		}
		recs[i] = (Rectangle){ x, y, imgs[i].width, imgs[i].height };
		x += imgs[i].width + FONT_ATLAS_GAP;
		if (imgs[i].height > shelf_h) shelf_h = imgs[i].height;
	}
	int ah = next_pow2(y + shelf_h + FONT_ATLAS_GAP);

	// Проход 3: сборка атласа; прозрачный белый вне глифов (alpha = 0
	// = «далеко снаружи» для шейдера)
	Color *px = calloc((size_t)aw * ah, sizeof(*px));
	for (int i = 0; i < cps_num; i++) {
		if (!imgs[i].data) continue;
		blit(px, aw, &imgs[i], (int)recs[i].x, (int)recs[i].y);
		UnloadImage(imgs[i]);
	}
	free(imgs);

	Image atlas = {
		.data = px, .width = aw, .height = ah, .mipmaps = 1,
		.format = PIXELFORMAT_UNCOMPRESSED_R8G8B8A8,
	};
	res.font = (Font){
		.baseSize     = px_height,
		.glyphCount   = cps_num,
		.glyphPadding = 0, // запас уже внутри битмапа (spread)
		.texture      = LoadTextureFromImage(atlas),
		.recs         = recs,
		.glyphs       = glyphs,
	};
	UnloadImage(atlas);
	SetTextureFilter(res.font.texture, TEXTURE_FILTER_BILINEAR);
	res.loaded = res.font.texture.id != 0;

	printf(
		"sdf_font_load: '%s' %d glyphs, em %.1f px, atlas %dx%d\n",
		ttf, cps_num, res.em_px, aw, ah
	);
	return res;
}

void sdf_font_unload(SdfFont *f) {
	if (!f || !f->loaded) return;
	UnloadFont(f->font);
	*f = (SdfFont){};
}

// }}}
