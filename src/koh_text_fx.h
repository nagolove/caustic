// vim: fdm=marker
#pragma once

// Однострочный SDF-текст и необязательная подсказка на физической плашке.
// Плашка летает в собственном мире Box2D без гравитации, отскакивает от
// стен вокруг видимой области и улетает после dismiss или таймаута.
//
// Каждый экземпляр владеет настройками, текстом, атласом и миром. Общего
// изменяемого состояния между экземплярами нет. Рисование выполняется в
// текущей камере вызывающей сцены.

#include "koh_sdf_text.h"
#include "raylib.h"
#include <stdbool.h>

typedef struct TextFx TextFx;

typedef struct TextFxSettings {
	bool     auto_fit;       // подгонять ширину плашки под видимую область
	float    margin;         // отступ стен за край видимой области, px
	float    font_px;        // размер текста или предел при auto_fit, px
	float    font_min_px;    // нижний предел автоподгона, px
	float    plate_width_pct; // доля ширины видимой области при auto_fit
	Vector2  padding;        // поля плашки вокруг текста, px
	float    text_spacing;   // дополнительный интервал между глифами, px
	float    roundness;      // скругление углов плашки, 0..1
	float    speed;          // скорость полёта, px/с
	float    spin;           // предел угловой скорости, рад/с
	float    show_time;      // таймаут, с; 0 — только text_fx_dismiss
	float    input_delay;    // задержка закрытия и начала fade подсказки, с
	float    leave_speed;    // скорость улёта при закрытии, px/с
	float    hint_k;         // размер подсказки, доля font_px
	float    hint_gap;       // расстояние между основным текстом и подсказкой
	float    hint_fade;      // длительность проявления подсказки, с
	float    hint_alpha;     // предел непрозрачности подсказки, 0..1
	Color    plate_color;
	Color    text_color;
	SdfStyle sdf_style;      // собственные обводка и spread экземпляра
} TextFxSettings;

typedef enum TextFxState {
	TEXT_FX_HIDDEN,
	TEXT_FX_SHOWN,
	TEXT_FX_LEAVING,
} TextFxState;

TextFxSettings text_fx_settings_default(void);

// Настройки копируются; NULL выбирает дефолты. font_path тоже копируется.
// NULL возвращается при ошибке выделения памяти или нулевом font_path.
TextFx *text_fx_new(const char *font_path, const TextFxSettings *settings);
void text_fx_free(TextFx *fx);

// Указатель живёт до text_fx_free; NULL допускается и возвращает NULL.
TextFxSettings *text_fx_settings(TextFx *fx);

// Показать основной текст и необязательную подсказку (NULL или "").
// Строки копируются. Переводы строк и пустой основной текст отклоняются.
// false — ошибка аргументов, памяти или построения SDF-атласа; прежний
// показ в этом случае сохраняется.
bool text_fx_show(
	TextFx *fx, const char *text, const char *hint, Rectangle view
);

// Немедленно удалить плашку и стены. Повторный вызов допустим.
void text_fx_hide(TextFx *fx);
// Начать улёт; false — нет активной плашки или ещё идёт input_delay.
bool text_fx_dismiss(TextFx *fx);

TextFxState text_fx_state(const TextFx *fx);
bool text_fx_is_active(const TextFx *fx);
bool text_fx_is_visible(const TextFx *fx);
// true после полного улёта или hide и до следующего успешного show.
bool text_fx_is_expired(const TextFx *fx);

// dt == 0 полностью останавливает физику, таймаут и fade подсказки.
void text_fx_update(TextFx *fx, float dt, Rectangle view);
void text_fx_draw(TextFx *fx);

// Виджеты допускают несколько экземпляров: label должен быть уникальным.
void text_fx_settings_gui(TextFxSettings *settings, const char *label);
void text_fx_gui(TextFx *fx, const char *label);
