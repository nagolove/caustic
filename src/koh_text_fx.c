// vim: fdm=marker
#include "koh_text_fx.h"

#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"

#include "box2d/box2d.h"
#include "raymath.h"
#include "rlgl.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum {
	TFX_FONT_REF = 100,
	TFX_HINT_FADE_MIN_MS = 10,
	TFX_MAX_SPEED = 100000,
	TFX_MAX_STEPS = 4,
	TFX_ROUND_SEGS = 16,
	TFX_SDF_BASE = 64,
	TFX_WALLS = 4,
};
// Сдвиг меньше EPS не пересоздаёт геометрию.
static const float TFX_EPS = 0.5f;
// После рывка не догоняем больше TFX_MAX_STEPS фиксированных шагов.
static const float TFX_STEP = 1.f / 60.f;

struct TextFx {
	TextFxSettings settings;

	b2WorldId  world;
	b2BodyId   walls;
	b2ShapeId  wall_shapes[TFX_WALLS];
	Rectangle  walls_rect;

	b2BodyId   plate;
	b2ShapeId  plate_shape;
	Vector2    plate_size;
	float      alpha;       // множитель альфы, ведёт сцена
	TextFxState st;
	float      t;
	float      acc;
	float      hint_amount;
	bool       expired;

	char       *text;
	char       *hint;
	char       *font_path;
	Rectangle  view;
	SdfFont    font;
	SdfShader  sh;
	int        *atlas_cps;
	int        atlas_cps_num;
	int        atlas_spread;
};

// {{{ Строки и атлас

static char *str_dup(const char *s) {
	const size_t len = strlen(s) + 1;
	char *copy = malloc(len);
	if (copy) memcpy(copy, s, len);
	return copy;
}

static bool line_valid(const char *s, bool allow_empty) {
	if (!s) return allow_empty;
	if (!allow_empty && !*s) return false;
	for (const char *p = s; *p; p++) {
		if (*p == '\n' || *p == '\r') return false;
	}
	return true;
}

static int int_compare(const void *a, const void *b) {
	const int ia = *(const int *)a;
	const int ib = *(const int *)b;
	return (ia > ib) - (ia < ib);
}

static bool codepoints_add(
	const char *text, int **cps, int *num, int *capacity
) {
	int count = 0;
	int *loaded = LoadCodepoints(text, &count);
	if (count > 0 && !loaded) return false;

	for (int i = 0; i < count; i++) {
		if (*num == *capacity) {
			const int new_capacity = *capacity ? *capacity * 2 : 32;
			int *grown = realloc(*cps, new_capacity * sizeof(**cps));
			if (!grown) {
				UnloadCodepoints(loaded);
				return false;
			}
			*cps = grown;
			*capacity = new_capacity;
		}
		(*cps)[(*num)++] = loaded[i];
	}
	UnloadCodepoints(loaded);
	return true;
}

// Атлас один на обе строки: основной размер и подсказка масштабируются
// шейдером из общего SDF. Возвращаемый массив принадлежит вызывающему.
static int *codepoints_build(
	const char *text, const char *hint, int *result_num
) {
	int *cps = NULL;
	int num = 0, capacity = 0;
	bool ok = codepoints_add(text, &cps, &num, &capacity);
	if (ok && hint && *hint)
		ok = codepoints_add(hint, &cps, &num, &capacity);
	if (!ok || num == 0) {
		free(cps);
		return NULL;
	}

	qsort(cps, num, sizeof(*cps), int_compare);
	int unique = 0;
	for (int i = 0; i < num; i++) {
		if (i == 0 || cps[i] != cps[i - 1])
			cps[unique++] = cps[i];
	}
	*result_num = unique;
	return cps;
}

static bool atlas_matches(
	const TextFx *fx, const int *cps, int cps_num, int spread
) {
	if (!fx->font.loaded || fx->atlas_cps_num != cps_num ||
		fx->atlas_spread != spread)
		return false;
	return memcmp(fx->atlas_cps, cps, cps_num * sizeof(*cps)) == 0;
}

// При успехе забирает cps; при повторном атласе освобождает его. При ошибке
// старый атлас остаётся живым, а cps продолжает принадлежать вызывающему.
static bool atlas_install(TextFx *fx, int *cps, int cps_num) {
	const int spread = fx->settings.sdf_style.sdf_spread;
	if (atlas_matches(fx, cps, cps_num, spread)) {
		free(cps);
		return true;
	}

	SdfFont font = sdf_font_load(
		fx->font_path, TFX_SDF_BASE, cps, cps_num, spread
	);
	if (!font.loaded) return false;

	sdf_font_unload(&fx->font);
	fx->font = font;
	free(fx->atlas_cps);
	fx->atlas_cps = cps;
	fx->atlas_cps_num = cps_num;
	fx->atlas_spread = spread;
	return true;
}

static bool atlas_rebuild(TextFx *fx) {
	if (!fx->font.loaded || fx->atlas_cps_num <= 0) return true;
	const int spread = fx->settings.sdf_style.sdf_spread;
	if (spread == fx->atlas_spread) return true;

	SdfFont font = sdf_font_load(
		fx->font_path, TFX_SDF_BASE,
		fx->atlas_cps, fx->atlas_cps_num, spread
	);
	if (!font.loaded) return false;
	sdf_font_unload(&fx->font);
	fx->font = font;
	fx->atlas_spread = spread;
	return true;
}

// }}}

// {{{ Геометрия

static Rectangle rect_expand(Rectangle r, float d) {
	return (Rectangle){
		r.x - d, r.y - d, r.width + 2.f * d, r.height + 2.f * d
	};
}

static Vector2 rect_center(Rectangle r) {
	return (Vector2){ r.x + r.width / 2.f, r.y + r.height / 2.f };
}

static bool rect_same(Rectangle a, Rectangle b) {
	return fabsf(a.x - b.x) < TFX_EPS && fabsf(a.y - b.y) < TFX_EPS &&
		fabsf(a.width - b.width) < TFX_EPS &&
		fabsf(a.height - b.height) < TFX_EPS;
}

static b2Vec2 rand_dir(void) {
	const float a = (float)GetRandomValue(0, 359) * DEG2RAD;
	return (b2Vec2){ cosf(a), sinf(a) };
}

static bool has_hint(const TextFx *fx) {
	return fx->hint && *fx->hint && fx->settings.hint_k > 0.f;
}

static Vector2 text_measure_raw(
	const TextFx *fx, const char *text, float font_px
) {
	if (!text || !*text || font_px <= 0.f) return (Vector2){};
	if (fx->font.loaded) {
		return MeasureTextEx(
			fx->font.font, text, font_px, fx->settings.text_spacing
		);
	}
	// Без атласа — грубая оценка моноширинного шрифта.
	enum { MONO_K_PCT = 60, };
	const float k = MONO_K_PCT / 100.f;
	return (Vector2){ strlen(text) * font_px * k, font_px };
}

// При автоподгоне font_px служит верхним пределом. Учитываются обе строки.
static float font_px_current(const TextFx *fx) {
	const TextFxSettings *s = &fx->settings;
	if (!s->auto_fit || fx->view.width <= 0.f) return s->font_px;

	const float available = fx->view.width * s->plate_width_pct -
		2.f * s->padding.x;
	float fit_px = s->font_px;
	const Vector2 main_ref = text_measure_raw(fx, fx->text, TFX_FONT_REF);
	if (main_ref.x > 0.f)
		fit_px = fminf(fit_px, available * TFX_FONT_REF / main_ref.x);

	if (has_hint(fx)) {
		const Vector2 hint_ref = text_measure_raw(fx, fx->hint, TFX_FONT_REF);
		if (hint_ref.x > 0.f) {
			const float hint_fit = available * TFX_FONT_REF /
				(hint_ref.x * s->hint_k);
			fit_px = fminf(fit_px, hint_fit);
		}
	}
	return fmaxf(s->font_min_px, fminf(s->font_px, fit_px));
}

static float text_measure(
	const TextFx *fx, Vector2 *main_size, Vector2 *hint_size
) {
	const float font_px = font_px_current(fx);
	*main_size = text_measure_raw(fx, fx->text, font_px);
	*hint_size = has_hint(fx)
		? text_measure_raw(fx, fx->hint, font_px * fx->settings.hint_k)
		: (Vector2){};
	return font_px;
}

static Vector2 plate_size_calc(const TextFx *fx) {
	const TextFxSettings *s = &fx->settings;
	Vector2 main_size, hint_size;
	text_measure(fx, &main_size, &hint_size);
	const float w = fmaxf(main_size.x, hint_size.x) + 2.f * s->padding.x;
	float h = main_size.y + 2.f * s->padding.y;
	if (has_hint(fx)) h += s->hint_gap + hint_size.y;
	// b2MakeBox не принимает нулевой размер.
	return (Vector2){ fmaxf(w, 1.f), fmaxf(h, 1.f) };
}

// }}}

// {{{ Тела

static b2ShapeDef shape_def(void) {
	b2ShapeDef sd = b2DefaultShapeDef();
	sd.material.friction = 0.f;
	sd.material.restitution = 1.f;
	return sd;
}

static void walls_segments(Rectangle r, b2Segment seg[TFX_WALLS]) {
	b2Vec2 lt = { r.x, r.y };
	b2Vec2 rt = { r.x + r.width, r.y };
	b2Vec2 rb = { r.x + r.width, r.y + r.height };
	b2Vec2 lb = { r.x, r.y + r.height };
	seg[0] = (b2Segment){ lt, rt };
	seg[1] = (b2Segment){ rt, rb };
	seg[2] = (b2Segment){ rb, lb };
	seg[3] = (b2Segment){ lb, lt };
}

static void walls_create(TextFx *fx, Rectangle r) {
	b2BodyDef bd = b2DefaultBodyDef();
	bd.type = b2_staticBody;
	fx->walls = b2CreateBody(fx->world, &bd);
	b2ShapeDef sd = shape_def();
	b2Segment seg[TFX_WALLS];
	walls_segments(r, seg);
	for (int i = 0; i < TFX_WALLS; i++)
		fx->wall_shapes[i] = b2CreateSegmentShape(fx->walls, &sd, &seg[i]);
	fx->walls_rect = r;
}

static void walls_destroy(TextFx *fx) {
	if (b2Body_IsValid(fx->walls)) b2DestroyBody(fx->walls);
	fx->walls = b2_nullBodyId;
}

static void walls_sync(TextFx *fx, Rectangle view) {
	if (!b2Body_IsValid(fx->walls)) return;
	Rectangle r = rect_expand(view, fx->settings.margin);
	if (rect_same(r, fx->walls_rect)) return;
	b2Segment seg[TFX_WALLS];
	walls_segments(r, seg);
	for (int i = 0; i < TFX_WALLS; i++)
		b2Shape_SetSegment(fx->wall_shapes[i], &seg[i]);
	fx->walls_rect = r;
}

static void plate_destroy(TextFx *fx) {
	if (b2Body_IsValid(fx->plate)) b2DestroyBody(fx->plate);
	fx->plate = b2_nullBodyId;
}

static void plate_create(TextFx *fx, Vector2 pos) {
	const TextFxSettings *s = &fx->settings;
	b2BodyDef bd = b2DefaultBodyDef();
	bd.type = b2_dynamicBody;
	bd.position = (b2Vec2){ pos.x, pos.y };
	bd.linearVelocity = b2MulSV(s->speed, rand_dir());
	const float w = (float)GetRandomValue(-100, 100) / 100.f;
	bd.angularVelocity = w * s->spin;
	fx->plate = b2CreateBody(fx->world, &bd);

	fx->plate_size = plate_size_calc(fx);
	b2Polygon box = b2MakeBox(fx->plate_size.x / 2.f, fx->plate_size.y / 2.f);
	b2ShapeDef sd = shape_def();
	fx->plate_shape = b2CreatePolygonShape(fx->plate, &sd, &box);
}

static void plate_sync(TextFx *fx) {
	const Vector2 sz = plate_size_calc(fx);
	const bool same = fabsf(sz.x - fx->plate_size.x) < TFX_EPS &&
		fabsf(sz.y - fx->plate_size.y) < TFX_EPS;
	if (same) return;
	b2Polygon box = b2MakeBox(sz.x / 2.f, sz.y / 2.f);
	// Скорость задаётся явно, стены статичны: пересчёт массы не нужен.
	b2Shape_SetPolygon(fx->plate_shape, &box);
	fx->plate_size = sz;
}

static void plate_keep_motion(TextFx *fx) {
	const TextFxSettings *s = &fx->settings;
	b2Vec2 v = b2Body_GetLinearVelocity(fx->plate);
	const float len = b2Length(v);
	b2Vec2 dir = len > TFX_EPS ? b2MulSV(1.f / len, v) : rand_dir();
	b2Body_SetLinearVelocity(fx->plate, b2MulSV(s->speed, dir));

	float w = b2Body_GetAngularVelocity(fx->plate);
	if (w > s->spin) w = s->spin;
	if (w < -s->spin) w = -s->spin;
	b2Body_SetAngularVelocity(fx->plate, w);
}

static void plate_keep_inside(TextFx *fx, Rectangle view) {
	b2Vec2 p = b2Body_GetPosition(fx->plate);
	if (CheckCollisionPointRec((Vector2){ p.x, p.y }, fx->walls_rect))
		return;
	const Vector2 c = rect_center(view);
	b2Body_SetTransform(fx->plate, (b2Vec2){ c.x, c.y }, b2Rot_identity);
}

static bool plate_gone(const TextFx *fx, Rectangle view) {
	b2Vec2 p = b2Body_GetPosition(fx->plate);
	const float r = Vector2Length(fx->plate_size) / 2.f;
	return !CheckCollisionPointRec(
		(Vector2){ p.x, p.y }, rect_expand(view, r)
	);
}

// }}}

// {{{ Жизненный цикл

TextFxSettings text_fx_settings_default(void) {
	TextFxSettings s = {
		.auto_fit = true,
		.margin = 60.f,
		.font_px = 500.f,
		.font_min_px = 20.f,
		.plate_width_pct = 0.60f,
		.padding = { 40.f, 40.f },
		.text_spacing = 0.f,
		.roundness = 0.3f,
		.speed = 116.f,
		.spin = 0.1f,
		.show_time = 8.f,
		.input_delay = 0.16f,
		.leave_speed = 1540.f,
		.hint_k = 0.22f,
		.hint_gap = 0.f,
		.hint_fade = 0.57f,
		.hint_alpha = 0.70f,
		.plate_color = { 30, 30, 40, 220 },
		.text_color = { 255, 203, 0, 255 },
	};
	s.sdf_style = sdf_style_default();
	return s;
}

TextFx *text_fx_new(const char *font_path, const TextFxSettings *settings) {
	if (!font_path || !*font_path) return NULL;
	TextFx *fx = calloc(1, sizeof(*fx));
	if (!fx) return NULL;

	fx->settings = settings ? *settings : text_fx_settings_default();
	if (!settings || settings->sdf_style.sdf_spread == 0)
		fx->settings.sdf_style = sdf_style_default();
	fx->font_path = str_dup(font_path);
	if (!fx->font_path) {
		free(fx);
		return NULL;
	}

	b2WorldDef wd = b2DefaultWorldDef();
	wd.gravity = (b2Vec2){ 0.f, 0.f };
	wd.maximumLinearSpeed = TFX_MAX_SPEED;
	fx->world = b2CreateWorld(&wd);
	fx->walls = b2_nullBodyId;
	fx->plate = b2_nullBodyId;
	fx->alpha = 1.f;  // calloc даёт 0 — без анимации плашка видима
	fx->st = TEXT_FX_HIDDEN;
	fx->expired = true;
	fx->sh = sdf_shader_load();
	return fx;
}

void text_fx_free(TextFx *fx) {
	if (!fx) return;
	b2DestroyWorld(fx->world);
	sdf_font_unload(&fx->font);
	sdf_shader_unload(&fx->sh);
	free(fx->text);
	free(fx->hint);
	free(fx->font_path);
	free(fx->atlas_cps);
	free(fx);
}

TextFxSettings *text_fx_settings(TextFx *fx) {
	return fx ? &fx->settings : NULL;
}

static void show_common(TextFx *fx, Rectangle view) {
	plate_destroy(fx);
	walls_destroy(fx);
	fx->view = view;
	walls_create(fx, rect_expand(view, fx->settings.margin));
	plate_create(fx, rect_center(view));
	// Новый показ — альфа полная; fade-in сцена включает сама,
	// сразу после show переведя её в 0
	fx->alpha = 1.f;
	fx->st = TEXT_FX_SHOWN;
	fx->t = 0.f;
	fx->acc = 0.f;
	fx->hint_amount = 0.f;
	fx->expired = false;
}

bool text_fx_show(
	TextFx *fx, const char *text, const char *hint, Rectangle view
) {
	if (!fx || !line_valid(text, false) || !line_valid(hint, true))
		return false;

	char *new_text = str_dup(text);
	char *new_hint = str_dup(hint ? hint : "");
	int cps_num = 0;
	int *cps = new_text && new_hint
		? codepoints_build(text, hint, &cps_num)
		: NULL;
	if (!new_text || !new_hint || !cps) {
		free(new_text);
		free(new_hint);
		free(cps);
		return false;
	}

	fx->settings.sdf_style = sdf_style_clamp(fx->settings.sdf_style);
	if (!atlas_install(fx, cps, cps_num)) {
		free(new_text);
		free(new_hint);
		free(cps);
		return false;
	}
	free(fx->text);
	free(fx->hint);
	fx->text = new_text;
	fx->hint = new_hint;
	show_common(fx, view);
	return true;
}

void text_fx_hide(TextFx *fx) {
	if (!fx) return;
	plate_destroy(fx);
	walls_destroy(fx);
	fx->st = TEXT_FX_HIDDEN;
	fx->acc = 0.f;
	fx->expired = true;
}

static void leave(TextFx *fx) {
	walls_destroy(fx);
	b2Vec2 p = b2Body_GetPosition(fx->plate);
	const Vector2 c = rect_center(fx->view);
	b2Vec2 d = { p.x - c.x, p.y - c.y };
	const float len = b2Length(d);
	d = len > TFX_EPS ? b2MulSV(1.f / len, d) : rand_dir();
	b2Body_SetLinearVelocity(
		fx->plate, b2MulSV(fx->settings.leave_speed, d)
	);
	fx->st = TEXT_FX_LEAVING;
}

bool text_fx_dismiss(TextFx *fx) {
	if (!fx || fx->st != TEXT_FX_SHOWN) return false;
	if (fx->t < fx->settings.input_delay) return false;
	leave(fx);
	return true;
}

TextFxState text_fx_state(const TextFx *fx) {
	return fx ? fx->st : TEXT_FX_HIDDEN;
}

bool text_fx_is_active(const TextFx *fx) {
	return fx && fx->st == TEXT_FX_SHOWN;
}

bool text_fx_is_visible(const TextFx *fx) {
	return fx && fx->st != TEXT_FX_HIDDEN;
}

bool text_fx_is_expired(const TextFx *fx) {
	return !fx || fx->expired;
}

static void hint_update(TextFx *fx) {
	if (!has_hint(fx) || fx->t <= fx->settings.input_delay) {
		fx->hint_amount = 0.f;
		return;
	}
	const float fade = fmaxf(
		fx->settings.hint_fade, TFX_HINT_FADE_MIN_MS / 1000.f
	);
	const float amount = (fx->t - fx->settings.input_delay) / fade;
	fx->hint_amount = fminf(1.f, amount);
}

void text_fx_update_before(TextFx *fx, float dt, Rectangle view) {
	if (!fx) return;
	fx->view = view;
	if (fx->st == TEXT_FX_HIDDEN) return;

	fx->settings.sdf_style = sdf_style_clamp(fx->settings.sdf_style);
	atlas_rebuild(fx);
	fx->t += dt;
	hint_update(fx);
	const TextFxSettings *s = &fx->settings;
	if (fx->st == TEXT_FX_SHOWN) {
		walls_sync(fx, view);
		plate_sync(fx);
		plate_keep_inside(fx, view);
		if (s->show_time > 0.f && fx->t >= s->show_time)
			leave(fx);
	}
}

bool text_fx_step(TextFx *fx, float dt) {
	if (!fx || fx->st == TEXT_FX_HIDDEN) return false;
	fx->acc += dt;
	int steps = 0;
	while (fx->acc >= TFX_STEP && steps < TFX_MAX_STEPS) {
		b2World_Step(fx->world, TFX_STEP, 4);
		fx->acc -= TFX_STEP;
		steps++;
	}
	if (steps == TFX_MAX_STEPS) fx->acc = 0.f;
	return steps > 0;
}

void text_fx_update_after(TextFx *fx, Rectangle view) {
	if (!fx || fx->st == TEXT_FX_HIDDEN) return;
	if (fx->st == TEXT_FX_LEAVING && plate_gone(fx, view)) {
		plate_destroy(fx);
		fx->st = TEXT_FX_HIDDEN;
		fx->expired = true;
	}
}

void text_fx_update(TextFx *fx, float dt, Rectangle view) {
	if (!fx) return;
	text_fx_update_before(fx, dt, view);
	if (fx->st == TEXT_FX_HIDDEN) return;
	text_fx_step(fx, dt);
	// Нормировка скорости и вращения — только в оркестраторе:
	// фазовый режим оставляет движение плашки сцене
	if (fx->st == TEXT_FX_SHOWN)
		plate_keep_motion(fx);
	text_fx_update_after(fx, view);
}

b2WorldId text_fx_world(const TextFx *fx) {
	return fx ? fx->world : b2_nullWorldId;
}

b2BodyId text_fx_plate(const TextFx *fx) {
	return fx ? fx->plate : b2_nullBodyId;
}

Vector2 text_fx_plate_size(const TextFx *fx) {
	return fx ? fx->plate_size : (Vector2){};
}

float text_fx_step_dt(void) {
	return TFX_STEP;
}

void text_fx_alpha_set(TextFx *fx, float alpha) {
	if (!fx) return;
	fx->alpha = fminf(1.f, fmaxf(0.f, alpha));
}

float text_fx_alpha(const TextFx *fx) {
	return fx ? fx->alpha : 1.f;
}

void text_fx_draw(TextFx *fx) {
	if (!fx || fx->st == TEXT_FX_HIDDEN) return;
	const TextFxSettings *s = &fx->settings;

	Vector2 main_size, hint_size;
	const float font_px = text_measure(fx, &main_size, &hint_size);
	const Vector2 sz = fx->plate_size;
	b2Vec2 p = b2Body_GetPosition(fx->plate);
	const float angle = b2Rot_GetAngle(b2Body_GetRotation(fx->plate));

	// Альфа экземпляра — в локальные копии цветов: настройки
	// остаются нетронутыми (GUI и экспорт видят исходные значения)
	Color plate_color = s->plate_color;
	Color text_color = s->text_color;
	plate_color.a = (unsigned char)(plate_color.a * fx->alpha);
	text_color.a = (unsigned char)(text_color.a * fx->alpha);

	rlPushMatrix();
	rlTranslatef(p.x, p.y, 0.f);
	rlRotatef(angle * RAD2DEG, 0.f, 0.f, 1.f);

	Rectangle plate = { -sz.x / 2.f, -sz.y / 2.f, sz.x, sz.y };
	DrawRectangleRounded(plate, s->roundness, TFX_ROUND_SEGS, plate_color);

	if (fx->font.loaded) {
		const SdfFont *f = &fx->font;
		// Обводка гасится вместе с текстом: локальная копия стиля
		// с умноженной альфой, настройки не мутируются. Иначе кайма
		// (outline_color.a) остаётся непрозрачной и текст висит
		// в воздухе при alpha = 0
		SdfStyle style = s->sdf_style;
		style.outline_color.a =
			(unsigned char)(style.outline_color.a * fx->alpha);
		sdf_shader_begin(&fx->sh, &style, f->em_px, f->spread);
		const float y = plate.y + s->padding.y;
		Vector2 main_pos = { -main_size.x / 2.f, y };
		DrawTextEx(
			f->font, fx->text, main_pos, font_px,
			s->text_spacing, text_color
		);

		if (has_hint(fx) && fx->hint_amount > 0.f) {
			Color hc = text_color;
			hc.a = (unsigned char)(hc.a * fx->hint_amount * s->hint_alpha);
			Vector2 hint_pos = {
				-hint_size.x / 2.f, y + main_size.y + s->hint_gap
			};
			DrawTextEx(
				f->font, fx->hint, hint_pos, font_px * s->hint_k,
				s->text_spacing, hc
			);
		}
		EndShaderMode();
	}
	rlPopMatrix();
}

// }}}

// {{{ GUI

static const char *float_lit(char *buf, size_t sz, float v) {
	snprintf(buf, sz, "%g", v);
	if (!strpbrk(buf, ".eEn")) strncat(buf, ".", sz - strlen(buf) - 1);
	strncat(buf, "f", sz - strlen(buf) - 1);
	return buf;
}

static void settings_print(const TextFxSettings *s) {
	enum { LIT_LEN = 32, LIT_NUM = 18 };
	char b[LIT_NUM][LIT_LEN];
	const Color pc = s->plate_color;
	const Color tc = s->text_color;
	const Color oc = s->sdf_style.outline_color;
	printf(
		"TextFxSettings settings = {\n"
		"    .auto_fit = %s,\n"
		"    .margin = %s,\n"
		"    .font_px = %s,\n"
		"    .font_min_px = %s,\n"
		"    .plate_width_pct = %s,\n"
		"    .padding = { %s, %s },\n"
		"    .text_spacing = %s,\n"
		"    .roundness = %s,\n"
		"    .speed = %s,\n"
		"    .spin = %s,\n"
		"    .show_time = %s,\n"
		"    .input_delay = %s,\n"
		"    .leave_speed = %s,\n"
		"    .hint_k = %s,\n"
		"    .hint_gap = %s,\n"
		"    .hint_fade = %s,\n"
		"    .hint_alpha = %s,\n"
		"    .plate_color = { %d, %d, %d, %d },\n"
		"    .text_color = { %d, %d, %d, %d },\n"
		"    .sdf_style = {\n"
		"        .outline_on = %s,\n"
		"        .outline_color = { %d, %d, %d, %d },\n"
		"        .outline_em = %s,\n"
		"        .sdf_spread = %d,\n"
		"    },\n"
		"};\n",
		s->auto_fit ? "true" : "false",
		float_lit(b[0], LIT_LEN, s->margin),
		float_lit(b[1], LIT_LEN, s->font_px),
		float_lit(b[2], LIT_LEN, s->font_min_px),
		float_lit(b[3], LIT_LEN, s->plate_width_pct),
		float_lit(b[4], LIT_LEN, s->padding.x),
		float_lit(b[5], LIT_LEN, s->padding.y),
		float_lit(b[6], LIT_LEN, s->text_spacing),
		float_lit(b[7], LIT_LEN, s->roundness),
		float_lit(b[8], LIT_LEN, s->speed),
		float_lit(b[9], LIT_LEN, s->spin),
		float_lit(b[10], LIT_LEN, s->show_time),
		float_lit(b[11], LIT_LEN, s->input_delay),
		float_lit(b[12], LIT_LEN, s->leave_speed),
		float_lit(b[13], LIT_LEN, s->hint_k),
		float_lit(b[14], LIT_LEN, s->hint_gap),
		float_lit(b[15], LIT_LEN, s->hint_fade),
		float_lit(b[16], LIT_LEN, s->hint_alpha),
		pc.r, pc.g, pc.b, pc.a, tc.r, tc.g, tc.b, tc.a,
		s->sdf_style.outline_on ? "true" : "false",
		oc.r, oc.g, oc.b, oc.a,
		float_lit(b[17], LIT_LEN, s->sdf_style.outline_em),
		s->sdf_style.sdf_spread
	);
}

static const char *state2str(TextFxState st) {
	switch (st) {
		case TEXT_FX_HIDDEN: return "hidden";
		case TEXT_FX_SHOWN: return "shown";
		case TEXT_FX_LEAVING: return "leaving";
	}
	return "?";
}

static void settings_controls(TextFxSettings *s) {
	const int log_sc = ImGuiSliderFlags_Logarithmic;
	igCheckbox("auto_fit", &s->auto_fit);
	igSliderFloat(
		"plate_width_pct", &s->plate_width_pct, 0.2f, 0.9f, "%.2f", 0
	);
	if (igButton("40%", (ImVec2){ 0 })) {
		s->auto_fit = true;
		s->plate_width_pct = 0.40f;
	}
	igSameLine(0.f, -1.f);
	if (igButton("60%", (ImVec2){ 0 })) {
		s->auto_fit = true;
		s->plate_width_pct = 0.60f;
	}
	igSameLine(0.f, -1.f);
	if (igButton("80%", (ImVec2){ 0 })) {
		s->auto_fit = true;
		s->plate_width_pct = 0.80f;
	}
	igSameLine(0.f, -1.f);
	if (igButton("по умолчанию", (ImVec2){ 0 }))
		*s = text_fx_settings_default();
	igSeparator();

	igSliderFloat("margin", &s->margin, 0.f, 500.f, "%.0f", 0);
	igSliderFloat("font_px", &s->font_px, 20.f, 500.f, "%.0f", 0);
	igSliderFloat("font_min_px", &s->font_min_px, 1.f, 200.f, "%.0f", 0);
	igSliderFloat("padding.x", &s->padding.x, 0.f, 200.f, "%.0f", 0);
	igSliderFloat("padding.y", &s->padding.y, 0.f, 200.f, "%.0f", 0);
	igSliderFloat("text_spacing", &s->text_spacing, 0.f, 40.f, "%.1f", 0);
	igSliderFloat("roundness", &s->roundness, 0.f, 1.f, "%.2f", 0);
	igSliderFloat("speed", &s->speed, 10.f, 5000.f, "%.0f", log_sc);
	igSliderFloat("spin", &s->spin, 0.f, 20.f, "%.2f", 0);
	igSliderFloat("show_time", &s->show_time, 0.f, 60.f, "%.1f", log_sc);
	igSliderFloat("input_delay", &s->input_delay, 0.f, 5.f, "%.2f", 0);
	igSliderFloat("leave_speed", &s->leave_speed, 100.f, 20000.f, "%.0f", log_sc);
	igSliderFloat("hint_k", &s->hint_k, 0.05f, 1.f, "%.2f", 0);
	igSliderFloat("hint_gap", &s->hint_gap, 0.f, 100.f, "%.0f", 0);
	igSliderFloat("hint_fade", &s->hint_fade, 0.f, 2.f, "%.2f", 0);
	igSliderFloat("hint_alpha", &s->hint_alpha, 0.f, 1.f, "%.2f", 0);
	igColorEditColor("plate_color", &s->plate_color);
	igColorEditColor("text_color", &s->text_color);
	if (igCollapsingHeader_TreeNodeFlags("sdf_style", 0))
		sdf_style_gui(&s->sdf_style);
	if (igButton("print C", (ImVec2){ 0 })) settings_print(s);
}

void text_fx_settings_gui(TextFxSettings *settings, const char *label) {
	if (!settings) return;
	igPushID_Ptr(settings);
	if (igCollapsingHeader_TreeNodeFlags(label ? label : "text_fx", 0))
		settings_controls(settings);
	igPopID();
}

void text_fx_gui(TextFx *fx, const char *label) {
	if (!fx) return;
	igPushID_Ptr(fx);
	if (igCollapsingHeader_TreeNodeFlags(label ? label : "text_fx", 0)) {
		settings_controls(&fx->settings);
		igSeparator();
		igText(
			"state %s, t %.2f, expired %s", state2str(fx->st), fx->t,
			fx->expired ? "true" : "false"
		);
		if (igButton("show text + hint", (ImVec2){ 0 }))
			text_fx_show(fx, "2048!", "move to continue", fx->view);
		igSameLine(0.f, -1.f);
		if (igButton("show text", (ImVec2){ 0 }))
			text_fx_show(fx, "Проиграл", NULL, fx->view);
		if (igButton("dismiss", (ImVec2){ 0 })) text_fx_dismiss(fx);
		igSameLine(0.f, -1.f);
		if (igButton("hide", (ImVec2){ 0 })) text_fx_hide(fx);
	}
	igPopID();
}

// }}}
