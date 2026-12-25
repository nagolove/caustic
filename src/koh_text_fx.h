// vim: fdm=marker
#pragma once

// Однострочный SDF-текст и необязательная подсказка на физической плашке.
// Плашка летает в собственном мире Box2D без гравитации, отскакивает от
// стен вокруг видимой области и улетает после dismiss или таймаута.
//
// Каждый экземпляр владеет настройками, текстом, атласом и миром. Общего
// изменяемого состояния между экземплярами нет. Рисование выполняется в
// текущей камере вызывающей сцены.

#include "box2d/box2d.h"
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
// Оркестратор: before + шаги + нормировка скорости + after в одном
// вызове — режим «летающей» плашки со speed и spin.
void text_fx_update(TextFx *fx, float dt, Rectangle view);

// Фазовый режим: сцена ведёт физику плашки сама (джоинты, силы).
// Порядок в кадре: update_before -> свои воздействия -> step ->
// update_after. В отличие от оркестратора скорость и вращение
// плашки не нормируются — движение полностью отдано сцене.
// Таймаут show_time и страховка возврата в зону (телепорт в центр
// view со сбросом поворота) работают как обычно, внутри before.
void text_fx_update_before(TextFx *fx, float dt, Rectangle view);

// Шаг мира с аккумулятором; true — выполнен хотя бы один шаг.
bool text_fx_step(TextFx *fx, float dt);

// Завершение кадра: плашка в TEXT_FX_LEAVING считается улетевшей
// и уничтожается.
void text_fx_update_after(TextFx *fx, Rectangle view);

// Доступ к внутреннему миру и телу плашки — для навешивания
// джоинтов и применения сил из сцены. Мир живёт от new до free;
// id плашки — от show до hide или улёта: show пересоздаёт тело,
// сцене нужно перевесить свои джоинты по факту каждого show.
// Разрушение тела плашки или стен убивает присоединённые к ним
// джоинты автоматически; собственные тела сцены в этом мире
// она разрушает сама. free уничтожает мир целиком.
b2WorldId text_fx_world(const TextFx *fx);
b2BodyId  text_fx_plate(const TextFx *fx);

// Текущий размер плашки, px — для расчёта якорей и лимитов.
Vector2 text_fx_plate_size(const TextFx *fx);

// Альфа экземпляра 0..1: умножается в draw на альфу плашки, текста
// и подсказки (настройки не мутируются). Кривую ведёт сцена
// (immediate mode): появление и исчезание — по своим таймерам.
// show сбрасывает в 1; без вызовов set поведение прежнее.
void text_fx_alpha_set(TextFx *fx, float alpha);
float text_fx_alpha(const TextFx *fx);

// Фиксированный шаг мира TextFx, с.
float text_fx_step_dt(void);
void text_fx_draw(TextFx *fx);

// Виджеты допускают несколько экземпляров: label должен быть уникальным.
void text_fx_settings_gui(TextFxSettings *settings, const char *label);
void text_fx_gui(TextFx *fx, const char *label);
